import Foundation

/// `checkProductUseCase.execute` → (varsa ham metin üzerinde) `detector.detectWarningSentences`
/// → `WarningSentenceAllergenMerger.merge` adımlarını tek yerde toplar. `CheckIngredientsTextUseCase`
/// ve `RecheckScanHistoryEntryUseCase`'de birebir aynı sırayla tekrarlanıyordu.
///
/// `MissingIngredientsHeadingRule`'ın uygulanıp uygulanmayacağı/ne zaman uygulanacağı iki
/// çağıran tarafta FARKLI (`CheckIngredientsTextUseCase` her zaman uygular;
/// `RecheckScanHistoryEntryUseCase` sadece `entry.source == .ocrPhoto` için uygular) — bu
/// yüzden o adım burada DEĞİL, kendi eski yerlerinde kalır.
struct CheckAndMergeWarningsUseCase {
    private let checkProductUseCase: CheckProductUseCase
    private let detector: IngredientAllergenDetector

    init(
        checkProductUseCase: CheckProductUseCase = CheckProductUseCase(),
        detector: IngredientAllergenDetector = IngredientAllergenDetector()
    ) {
        self.checkProductUseCase = checkProductUseCase
        self.detector = detector
    }

    func execute(
        product: Product,
        userAllergens: Set<Allergen>,
        customTerms: [String],
        strictAllergens: Set<Allergen>,
        rawTextForWarnings: String?
    ) -> ProductCheckResult {
        let result = checkProductUseCase.execute(
            product: product,
            userAllergens: userAllergens,
            customTerms: customTerms,
            strictAllergens: strictAllergens
        )

        let warningDetection = rawTextForWarnings.map(detector.detectWarningSentences)
        return WarningSentenceAllergenMerger.merge(
            result: result,
            warningDetection: warningDetection,
            userAllergens: userAllergens,
            strictAllergens: strictAllergens
        )
    }
}
