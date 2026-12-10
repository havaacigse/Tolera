import Testing
@testable import Tolera

/// `ProductResultView`'ın kullandığı saf biçimlendirme fonksiyonu (`ProductResultFormatting`).
/// View'ın kendisi test edilmiyor; sadece View'ın çağırdığı bu metin üretimi testli.
struct ProductResultFormattingTests {
    private func makeProduct(ingredientsText: String?) -> Product {
        Product(
            barcode: "0000000000000",
            name: "Test Ürünü",
            brand: "Test Marka",
            imageURL: nil,
            ingredientsText: ingredientsText,
            allergens: [],
            traces: [],
            categories: [],
            type: .food
        )
    }

    /// Unsafe sonuç SADECE strict (ciddi alerji) bir alerjenin eser miktar eşleşmesinden
    /// geliyorsa (bkz. `AllergenMatchStatusResolver`) — yani `matchedAllergens` boşken
    /// `matchedTraces` dolu — metin "içeriyor" değil "bulunabilir" demeli.
    @Test func strictAlerjenSadeceEserMiktardanUnsafeIseBulunabilirDer() {
        let product = makeProduct(ingredientsText: "fındık, süt içerebilir")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk], strictAllergens: [.milk])

        #expect(result.status == .unsafe)
        #expect(result.matchedAllergens.isEmpty)
        #expect(result.matchedTraces == [.milk])
        #expect(ProductResultFormatting.unsafeReasonText(for: result) == "Süt ve Süt Ürünleri (Laktoz Dahil) bulunabilir")
    }
}
