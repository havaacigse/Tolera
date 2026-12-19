import Foundation
import Testing
@testable import Tolera

struct IngredientsScanRedirectPolicyTests {
    private func makeResult(
        ingredientsText: String?,
        status: CheckStatus,
        isCosmeticNotSupported: Bool = false,
        isProfileEmpty: Bool = false,
        isNutritionTableOnlyText: Bool = false,
        unconfirmedNameAllergens: Set<Allergen> = [],
        isMeaninglessIngredientsText: Bool = false,
        categoryAllergenConflict: ProductCheckResult.CategoryAllergenConflict? = nil
    ) -> ProductCheckResult {
        let product = Product(
            barcode: "123",
            name: "Test Ürün",
            brand: nil,
            imageURL: nil,
            ingredientsText: ingredientsText,
            allergens: [],
            traces: [],
            categories: [],
            type: isCosmeticNotSupported ? .cosmetic : .food
        )
        return ProductCheckResult(
            product: product,
            status: status,
            matchedAllergens: [],
            matchedTraces: [],
            detectedFromIngredients: [],
            matchedCustomTerms: [],
            isCosmeticNotSupported: isCosmeticNotSupported,
            isProfileEmpty: isProfileEmpty,
            isMissingIngredientsHeading: false,
            isNutritionTableOnlyText: isNutritionTableOnlyText,
            unconfirmedNameAllergens: unconfirmedNameAllergens,
            isMeaninglessIngredientsText: isMeaninglessIngredientsText,
            categoryAllergenConflict: categoryAllergenConflict,
            allergenReasons: [:]
        )
    }

    @Test("Anlamsız içindekiler metni kaynaklı unknown yönlendirmez")
    func meaninglessTextUnknownDoesNotRedirect() {
        let result = makeResult(ingredientsText: "900 g e 8696368 27 1491!", status: .unknown, isMeaninglessIngredientsText: true)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false, result: result, isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("Kategori-içindekiler çelişkisi kaynaklı unknown yönlendirmez")
    func categoryAllergenConflictUnknownDoesNotRedirect() {
        let conflict = ProductCheckResult.CategoryAllergenConflict(categoryDisplayName: "yoğurt", allergen: .milk)
        let result = makeResult(ingredientsText: "su, şeker, nişasta", status: .unknown, categoryAllergenConflict: conflict)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false, result: result, isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("Ürün OFF'ta hiç bulunamadıysa yönlendirilir")
    func productNotFoundRedirects() {
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: true,
            result: nil,
            isProfileEmpty: false
        )
        #expect(shouldRedirect)
    }

    @Test("Ürün bulunamadı ama profil de boşsa yönlendirilmez (önce profil uyarısı)")
    func productNotFoundWithEmptyProfileDoesNotRedirect() {
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: true,
            result: nil,
            isProfileEmpty: true
        )
        #expect(!shouldRedirect)
    }

    @Test("Ürün bulundu ama içindekiler metni boşsa yönlendirilir")
    func missingIngredientsTextRedirects() {
        let result = makeResult(ingredientsText: nil, status: .unknown)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(shouldRedirect)
    }

    @Test("Metin var ama dil anlaşılamadığı için unknown dönerse yönlendirilir")
    func unrecognizedLanguageUnknownRedirects() {
        let result = makeResult(ingredientsText: "Weizenmehl, Zucker", status: .unknown)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(shouldRedirect)
    }

    @Test("Kozmetik ürünse, metin olmasa da yönlendirilmez")
    func cosmeticProductDoesNotRedirect() {
        let result = makeResult(ingredientsText: nil, status: .unknown, isCosmeticNotSupported: true)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("Profil boşsa, metin olmasa da yönlendirilmez")
    func emptyProfileDoesNotRedirect() {
        let result = makeResult(ingredientsText: nil, status: .unknown, isProfileEmpty: true)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: true
        )
        #expect(!shouldRedirect)
    }

    @Test("Besin değerleri tablosu kaynaklı unknown'da yönlendirilmez (fotoğraf çözüm değil)")
    func nutritionTableOnlyTextUnknownDoesNotRedirect() {
        let result = makeResult(ingredientsText: "Enerji, karbonhidrat, protein", status: .unknown, isNutritionTableOnlyText: true)
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("Ürün adı/içindekiler çelişkisi kaynaklı unknown'da yönlendirilmez")
    func unconfirmedNameAllergenUnknownDoesNotRedirect() {
        let result = makeResult(ingredientsText: "su, şeker, tuz", status: .unknown, unconfirmedNameAllergens: [.milk])
        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("Metin var, dil de anlaşıldı ve safe/unsafe/caution ise yönlendirilmez")
    func normalResultsDoNotRedirect() {
        for status: CheckStatus in [.safe, .unsafe, .caution] {
            let result = makeResult(ingredientsText: "su, şeker", status: status)
            let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
                isProductNotFound: false,
                result: result,
                isProfileEmpty: false
            )
            #expect(!shouldRedirect)
        }
    }
}
