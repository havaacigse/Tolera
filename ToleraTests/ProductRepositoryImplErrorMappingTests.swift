import Testing
import Foundation
@testable import Tolera

/// `ProductRepositoryImpl.product(barcode:)`'daki hata eşleme (`map(_:)`) davranışını test eder:
/// `domainProduct(from:)`'ın attığı `ProductError` (ör. adı eksik üründe `.notFound`), kendisi
/// bir `OFFServiceError` olmadığı için yanlışlıkla `.unknown`'a dönüşmemeli; olduğu gibi
/// yeniden fırlatılmalı. Gerçek sunucu hatası (`OFFServiceError.invalidResponse`) ise eskisi
/// gibi `map(_:)`'ten geçip `.unknown` olmalı.
@Suite(.serialized)
struct ProductRepositoryImplErrorMappingTests {
    private func makeStubSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    @Test("Adı (hem genel hem tr) eksik ama içindekileri dolu OFF ürünü .notFound fırlatır, .unknown değil")
    func namelessProductWithIngredientsThrowsNotFoundNotUnknown() async throws {
        let session = makeStubSession()
        StubURLProtocol.responder = { request in
            guard let url = request.url else { return (404, Data()) }
            if url.host == "world.openfoodfacts.org" {
                let json = """
                {"status": 1, "product": {"code": "8695077001399", "ingredients_text": "un, şeker, soya lesitini"}}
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

        await #expect(throws: ProductError.notFound) {
            _ = try await repository.product(barcode: "8695077001399")
        }
    }

    @Test("Sunucu hatası (503) eskisi gibi .unknown kalır")
    func serverErrorStillMapsToUnknown() async throws {
        let session = makeStubSession()
        StubURLProtocol.responder = { request in
            guard let url = request.url else { return (404, Data()) }
            if url.host == "world.openfoodfacts.org" {
                return (503, Data())
            }
            return (404, Data("{\"status\": 0}".utf8))
        }

        let repository = ProductRepositoryImpl(
            foodService: OpenFoodFactsService(session: session),
            beautyService: OpenFoodFactsService(baseURL: "https://world.openbeautyfacts.org", session: session),
            searchService: OpenFoodFactsSearchService(session: session)
        )

        await #expect(throws: ProductError.unknown) {
            _ = try await repository.product(barcode: "8695077001399")
        }
    }
}
