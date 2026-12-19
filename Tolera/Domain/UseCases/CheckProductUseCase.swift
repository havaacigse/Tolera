import Foundation

struct CheckProductUseCase {
    private let detector: IngredientAllergenDetector
    private let customTermDetector: CustomTermDetector

    init(
        detector: IngredientAllergenDetector = IngredientAllergenDetector(),
        customTermDetector: CustomTermDetector = CustomTermDetector()
    ) {
        self.detector = detector
        self.customTermDetector = customTermDetector
    }

    func execute(
        product: Product,
        userAllergens: Set<Allergen>,
        customTerms: [String] = [],
        strictAllergens: Set<Allergen> = []
    ) -> ProductCheckResult {
        // Kozmetik ürünler için alerjen analizi şimdilik desteklenmiyor (INCI listeleri ayrı bir iş).
        guard product.type != .cosmetic else {
            return ProductCheckResult(
                product: product,
                status: .unknown,
                matchedAllergens: [],
                matchedTraces: [],
                detectedFromIngredients: [],
                matchedCustomTerms: [],
                isCosmeticNotSupported: true,
                isProfileEmpty: false,
                isMissingIngredientsHeading: false,
                allergenReasons: [:]
            )
        }

        // Kullanıcı hiçbir alerjen/özel terim seçmemişse analiz anlamsızdır; "safe"
        // dönmek yanıltıcı olur, bu yüzden ayrı bir bayrakla işaretlenir.
        guard !(userAllergens.isEmpty && customTerms.isEmpty) else {
            return ProductCheckResult(
                product: product,
                status: .unknown,
                matchedAllergens: [],
                matchedTraces: [],
                detectedFromIngredients: [],
                matchedCustomTerms: [],
                isCosmeticNotSupported: false,
                isProfileEmpty: true,
                isMissingIngredientsHeading: false,
                allergenReasons: [:]
            )
        }

        let detection = detector.detect(in: product.ingredientsText ?? "")

        // İçindekiler metni Türkçe/İngilizce dışında bir dildeyse analiz güvenilmez;
        // metin hiç anlaşılamadığı için durum unknown olur.
        guard !detection.isUnrecognizedLanguage else {
            return ProductCheckResult(
                product: product,
                status: .unknown,
                matchedAllergens: [],
                matchedTraces: [],
                detectedFromIngredients: [],
                matchedCustomTerms: [],
                isCosmeticNotSupported: false,
                isProfileEmpty: false,
                isMissingIngredientsHeading: false,
                allergenReasons: [:]
            )
        }

        let textMentionedAllergens = detection.contains.union(detection.mayContain)
        let detectedFromIngredients = textMentionedAllergens.subtracting(product.allergens)

        // Metinde (içerik ya da eser miktar olarak) hiç geçmeyen OFF etiketleri eklenir;
        // metinde eser miktar olarak geçen bir alerjen için metin önceliklidir.
        let offOnlyAllergens = product.allergens.subtracting(textMentionedAllergens)
        let allContains = detection.contains.union(offOnlyAllergens)
        let allTraces = product.traces.union(detection.mayContain)

        let matchedAllergens = allContains.intersection(userAllergens)
        let matchedTraces = allTraces.intersection(userAllergens)
            .subtracting(matchedAllergens)
        let matchedCustomTerms = customTermDetector.detect(customTerms: customTerms, in: product.ingredientsText ?? "")

        // İçindekiler metni yoksa/boşsa, kullanıcının alerjenleri için doğrulanabilir hiçbir
        // veri yoktur — bu noktaya kadar matchedAllergens/matchedTraces zaten boş olduğundan
        // (unsafe/caution dalları yukarıda elendi), OFF'ta kullanıcıyla İLGİSİZ bir etiket
        // (ör. sadece gluten) bulunması sonucu asla "safe" yapmamalı; her zaman "unknown" olur.
        let noIngredientsText = product.ingredientsText?.isEmpty ?? true
        let unknownDueToMissingOfficialData = noIngredientsText
        let unknownDueToUncheckedCustomTerms = !customTerms.isEmpty && noIngredientsText

        // OFF'ta `ingredients_text` alanına yanlışlıkla gerçek içindekiler yerine besin
        // değerleri tablosu girilmiş olabilir (metin dolu ama anlamsız, bkz. "Mis Süt" barkodu
        // 8682214709393): anahtar kelime taraması hiçbir şey bulamadığı için bu da yanlışlıkla
        // "safe" sayılırdı. En az iki besin değerleri işareti varsa metin güvenilmez.
        let unknownDueToNutritionTableOnlyText = IngredientsSectionExtractor.nutritionTableMarkerCount(
            in: product.ingredientsText ?? ""
        ) >= 2

        // Ürün adı da (mevcut istisnalar — "badem sütü" vb. — geçerli kalarak) taranır: adda
        // kullanıcının alerjeni geçiyor ama içindekiler bunu doğrulamıyorsa (bu noktaya kadar
        // matchedAllergens/matchedTraces boş olduğundan içindekilerde zaten yok demektir),
        // içindekiler eksik/yanlış olabilir — safe yerine unknown dönülür.
        let nameDetection = detector.detect(in: product.name)
        let nameMentionedAllergens = nameDetection.contains.union(nameDetection.mayContain)
        let unknownDueToUnconfirmedNameAllergen = !nameMentionedAllergens.intersection(userAllergens).isEmpty

        let status = AllergenMatchStatusResolver.resolve(
            matchedAllergens: matchedAllergens,
            matchedTraces: matchedTraces,
            matchedCustomTerms: matchedCustomTerms,
            strictAllergens: strictAllergens,
            fallback: (unknownDueToMissingOfficialData
                || unknownDueToUncheckedCustomTerms
                || unknownDueToNutritionTableOnlyText
                || unknownDueToUnconfirmedNameAllergen) ? .unknown : .safe
        )

        // "Neden bu sonuç?" için: metinden gelen tetikleyen ifade varsa onu kullan,
        // yoksa bu alerjen OFF etiketinden gelmiş demektir.
        var allergenReasons: [Allergen: String] = [:]
        for allergen in matchedAllergens.union(matchedTraces) {
            allergenReasons[allergen] = detection.reasons[allergen] ?? "Open Food Facts etiketi"
        }

        // Bu iki bayrak SADECE sonuç gerçekten bu sebeplerden unknown olduysa true olur
        // (ör. metinde besin tablosu işareti olsa bile ayrıca gerçek bir alerjen eşleştiyse
        // status zaten unsafe/caution'dur, bu durumda bayraklar false kalır).
        let isNutritionTableOnlyText = status == .unknown && unknownDueToNutritionTableOnlyText
        let unconfirmedNameAllergens = status == .unknown && unknownDueToUnconfirmedNameAllergen
            ? nameMentionedAllergens.intersection(userAllergens)
            : []

        return ProductCheckResult(
            product: product,
            status: status,
            matchedAllergens: matchedAllergens,
            matchedTraces: matchedTraces,
            detectedFromIngredients: detectedFromIngredients,
            matchedCustomTerms: matchedCustomTerms,
            isCosmeticNotSupported: false,
            isProfileEmpty: false,
            isMissingIngredientsHeading: false,
            isNutritionTableOnlyText: isNutritionTableOnlyText,
            unconfirmedNameAllergens: unconfirmedNameAllergens,
            allergenReasons: allergenReasons
        )
    }
}
