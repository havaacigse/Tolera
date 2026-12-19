import Foundation

enum CheckStatus {
    case unsafe
    case caution
    case safe
    case unknown
}

struct ProductCheckResult {
    let product: Product
    let status: CheckStatus
    let matchedAllergens: Set<Allergen>
    let matchedTraces: Set<Allergen>
    let detectedFromIngredients: Set<Allergen>
    let matchedCustomTerms: [String]
    let isCosmeticNotSupported: Bool
    let isProfileEmpty: Bool
    /// OCR akışına özgü: "içindekiler" başlığı metinde bulunamadı (bkz.
    /// `CheckIngredientsTextUseCase`). Bu durumda sonuç ASLA `safe` olamaz; temkinli
    /// ilke gereği `unknown`'a çevrilir. Barkod akışında her zaman false'tur.
    let isMissingIngredientsHeading: Bool
    /// Metin dolu ama gerçek içindekiler listesi değil, besin değerleri tablosu (bkz.
    /// `IngredientsSectionExtractor.nutritionTableMarkerCount`, `CheckProductUseCase`).
    /// Sonuç bu yüzden `unknown` olduğunda true olur; `IngredientsScanRedirectPolicy` bu
    /// durumda OCR'a yönlendirmez (fotoğraf çözüm değil, OFF'un metni zaten dolu).
    let isNutritionTableOnlyText: Bool
    /// Ürün adında geçen ama içindekiler metninde/OFF etiketlerinde doğrulanamayan kullanıcı
    /// alerjenleri (bkz. `CheckProductUseCase`). Boşsa bu sebep geçerli değildir.
    let unconfirmedNameAllergens: Set<Allergen>
    /// İçindekiler metni boş değil ama anlamsız/okunamıyor (barkod/ağırlık damgası, tek
    /// bilinmeyen kelime vb. — bkz. `IngredientsSectionExtractor.digitRatio`/`meaningfulWords`,
    /// `CheckProductUseCase`). `IngredientsScanRedirectPolicy` bu durumda OCR'a yönlendirmez.
    let isMeaninglessIngredientsText: Bool
    /// Ürünün OFF kategorisi üstü kapalı bir alerjeni ima ediyor (ör. "en:yogurts" → süt) ama
    /// ne içindekiler metninde ne de OFF etiketlerinde bulunamadı (bkz. `CheckProductUseCase`).
    /// nil ise bu sebep geçerli değildir.
    let categoryAllergenConflict: CategoryAllergenConflict?
    /// Eşleşen her alerjen için "neden": metindeki tetikleyen ifade, ya da OFF etiketinden
    /// geldiyse "Open Food Facts etiketi". Sadece matchedAllergens/matchedTraces'teki alerjenleri kapsar.
    let allergenReasons: [Allergen: String]

    struct CategoryAllergenConflict: Equatable {
        let categoryDisplayName: String
        let allergen: Allergen
    }

    init(
        product: Product,
        status: CheckStatus,
        matchedAllergens: Set<Allergen>,
        matchedTraces: Set<Allergen>,
        detectedFromIngredients: Set<Allergen>,
        matchedCustomTerms: [String],
        isCosmeticNotSupported: Bool,
        isProfileEmpty: Bool,
        isMissingIngredientsHeading: Bool,
        isNutritionTableOnlyText: Bool = false,
        unconfirmedNameAllergens: Set<Allergen> = [],
        isMeaninglessIngredientsText: Bool = false,
        categoryAllergenConflict: CategoryAllergenConflict? = nil,
        allergenReasons: [Allergen: String]
    ) {
        self.product = product
        self.status = status
        self.matchedAllergens = matchedAllergens
        self.matchedTraces = matchedTraces
        self.detectedFromIngredients = detectedFromIngredients
        self.matchedCustomTerms = matchedCustomTerms
        self.isCosmeticNotSupported = isCosmeticNotSupported
        self.isProfileEmpty = isProfileEmpty
        self.isMissingIngredientsHeading = isMissingIngredientsHeading
        self.isNutritionTableOnlyText = isNutritionTableOnlyText
        self.unconfirmedNameAllergens = unconfirmedNameAllergens
        self.isMeaninglessIngredientsText = isMeaninglessIngredientsText
        self.categoryAllergenConflict = categoryAllergenConflict
        self.allergenReasons = allergenReasons
    }
}
