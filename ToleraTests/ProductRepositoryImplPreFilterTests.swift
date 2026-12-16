import Testing
import Foundation
@testable import Tolera

/// Gerçek ağ isteklerinin yerine geçen basit bir `URLProtocol` sahtesi: istenen URL'in host'una
/// göre (search-a-licious ya da ürün detayı) önceden tanımlı JSON döndürür. Sadece bu dosyadaki
/// testler için kullanılır; `URLSessionConfiguration.protocolClasses` ile devreye alınır.
final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responder: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let responder = Self.responder, let url = request.url else {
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
    private func makeStubSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    @Test("Ön elemeyi geçen (arama metninde alerjen yok) ama detayda kullanıcı alerjeni çıkan aday önerilmez")
    func survivesPreFilterButUnsafeInDetailIsNotRecommended() async throws {
        let session = makeStubSession()
        StubURLProtocol.responder = { request in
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
