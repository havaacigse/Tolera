import Testing
import Foundation
@testable import Tolera

/// Gerçek ağ isteklerinin yerine geçen basit bir `URLProtocol` sahtesi: istenen URL'in host'una
/// göre (search-a-licious ya da ürün detayı) önceden tanımlı JSON döndürür. Bu dosyadaki VE
/// `ProductRepositoryImplErrorMappingTests`'teki testler için kullanılır.
///
/// Responder, TEK bir paylaşılan statik değişken yerine her oturuma özel bir token altında
/// kaydedilir (`makeSession(responder:)`), çünkü Swift Testing farklı `@Suite`'leri PARALEL
/// çalıştırabiliyor — tek bir paylaşılan `responder` değişkeni olsaydı, bu iki test suite'i
/// (ikisi de bu sınıfı kullanıyor) aynı anda çalıştığında biri diğerinin responder'ını
/// ezebilir, bu da aralıklı (flaky) test başarısızlıklarına yol açardı (gözlemlendi).
final class StubURLProtocol: URLProtocol {
    private static let tokenHeaderField = "X-Stub-Token"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responders: [String: (URLRequest) -> (Int, Data)] = [:]

    /// Verilen responder'ı benzersiz bir token altında kaydeder ve bu token'ı
    /// `httpAdditionalHeaders` ile HER isteğe otomatik ekleyen bir `URLSession` döner.
    /// Böylece her test kendi responder'ını görür, başka bir testinkini asla ezmez/görmez.
    static func makeSession(responder: @escaping (URLRequest) -> (Int, Data)) -> URLSession {
        let token = UUID().uuidString
        lock.lock()
        responders[token] = responder
        lock.unlock()

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [tokenHeaderField: token]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let token = request.value(forHTTPHeaderField: Self.tokenHeaderField) else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }

        Self.lock.lock()
        let responder = Self.responders[token]
        Self.lock.unlock()

        guard let responder else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }

        let (statusCode, data) = responder(request)
        let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// `ProductRepositoryImpl` + `FindAlternativesUseCase`'i GERÇEK (ama ağ yerine sahte) bir
/// istek zinciriyle uçtan uca test eder. Amaç: arama sonucundaki ingredients_text/_tr ile
/// yapılan ön eleme, adayı HİÇBİR ZAMAN "güvenli" saymamalı — ön elemeyi geçen (arama
/// metninde alerjen görünmeyen) bir aday, tam detayda kullanıcı alerjeni çıkarsa yine de
/// `CheckProductUseCase` tarafından elenip önerilmemeli.
@Suite(.serialized)
struct ProductRepositoryImplPreFilterTests {
    @Test("Ön elemeyi geçen (arama metninde alerjen yok) ama detayda kullanıcı alerjeni çıkan aday önerilmez")
    func survivesPreFilterButUnsafeInDetailIsNotRecommended() async throws {
        let session = StubURLProtocol.makeSession { request in
            guard let url = request.url else { return (404, Data()) }

            if url.host == "search.openfoodfacts.org" {
                let json = """
                {"hits": [{"code": "cand-1", "ingredients_text": "sugar, water", "ingredients_text_tr": ""}]}
                """
                return (200, Data(json.utf8))
            }

            if url.host == "world.openfoodfacts.org", url.path.contains("cand-1") {
                // Arama metninde süt/milk geçmiyordu (ön elemeyi geçti), ama tam detayda çıkıyor.
                let json = """
                {"status": 1, "product": {"code": "cand-1", "product_name_tr": "Aday Ürün", "ingredients_text_tr": "süt, şeker"}}
                """
                return (200, Data(json.utf8))
            }

            return (404, Data("{\"status\": 0}".utf8))
        }

        let repository = ProductRepositoryImpl(
            foodService: OpenFoodFactsService(session: session),
            beautyService: OpenFoodFactsService(baseURL: "https://world.openbeautyfacts.org", session: session),
            searchService: OpenFoodFactsSearchService(session: session)
        )
        let useCase = FindAlternativesUseCase(productRepository: repository)

        // Ad=marka olduğundan lastMeaningfulNameWord nil döner, yedek metin araması hiç
        // tetiklenmez — sadece kategori aramasını (ve ön elemeyi) test eder.
        let originalProduct = Product(
            barcode: "original",
            name: "Tat",
            brand: "Tat",
            imageURL: nil,
            ingredientsText: "süt",
            allergens: [],
            traces: [],
            categories: ["en:biscuits"],
            type: .food
        )

        let result = try await useCase.execute(
            for: originalProduct,
            currentStatus: .unsafe,
            userAllergens: [.milk],
            customTerms: []
        )

        #expect(result.isEmpty)
    }
}
