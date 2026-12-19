import Foundation

struct CheckProductUseCase {
    private let detector: IngredientAllergenDetector
    private let customTermDetector: CustomTermDetector

    /// OFF kategori etiketinin üstü kapalı ima ettiği alerjen ve Türkçe görünen adı. Küçük,
    /// açık bir tablo — başka kategori eşlemesi eklenmedi.
    private static let categoryAllergenImplications: [String: (allergen: Allergen, displayName: String)] = [
        "en:dairies": (.milk, "süt ürünü"),
        "en:milks": (.milk, "süt"),
        "en:yogurts": (.milk, "yoğurt"),
        "en:cheeses": (.milk, "peynir"),
        "en:dairy-desserts": (.milk, "süt tatlısı"),
        "en:breads": (.gluten, "ekmek"),
        "en:pastas": (.gluten, "makarna"),
        "en:biscuits": (.gluten, "bisküvi")
    ]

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

        // İçindekiler metni boş değil ama anlamsız/okunamıyor olabilir (ör. "900 g e 8696368
        // 27 1491!" gibi bir barkod/ağırlık damgası, ya da "beef" gibi tek, bilinmeyen bir
        // kelime): rakam oranı yüksekse, ya da anlamlı (3+ harfli) kelime sayısı 2'den azsa VE
        // o tek kelime bilinen bir terim DEĞİLSE (süt, fındık gibi gerçek tek-bileşenli ürünleri
        // yanlışlıkla yakalamamak için — bkz. ölçüm: clean_v2.parquet'te "kelime sayısı < 2"
        // tek başına 12/13 yanlış alarm üretiyordu, bilinen-terim istisnasıyla 0'a indi).
        let ingredientsTextForQualityCheck = product.ingredientsText ?? ""
        let meaningfulWords = IngredientsSectionExtractor.meaningfulWords(in: ingredientsTextForQualityCheck)
        let hasHighDigitRatio = IngredientsSectionExtractor.digitRatio(in: ingredientsTextForQualityCheck) > 0.40
        let hasTooFewMeaningfulWords: Bool
        switch meaningfulWords.count {
        case 0:
            hasTooFewMeaningfulWords = true
        case 1:
            hasTooFewMeaningfulWords = detector.detect(in: meaningfulWords[0]).isUnrecognizedLanguage
        default:
            hasTooFewMeaningfulWords = false
        }
        let unknownDueToMeaninglessText = !ingredientsTextForQualityCheck
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (hasHighDigitRatio || hasTooFewMeaningfulWords)

        // Kategori-içindekiler çelişkisi: OFF kategorisi üstü kapalı bir alerjeni ima ediyor
        // (ör. "en:yogurts" → süt ürünüdür) ama o alerjen ne içindekiler metninde ne de OFF
        // etiketlerinde bulunabildi. SADECE kullanıcının gerçekten o alerjeni seçtiği durumda
        // anlamlıdır — ilgisiz bir alerjen için gereksiz yere "emin değiliz" göstermemeli.
        let allFoundAllergens = allContains.union(allTraces)
        let categoryConflict = product.categories.compactMap { category -> (displayName: String, allergen: Allergen)? in
            guard let implication = Self.categoryAllergenImplications[category],
                  userAllergens.contains(implication.allergen),
                  !allFoundAllergens.contains(implication.allergen) else { return nil }
            return (implication.displayName, implication.allergen)
        }.first

        let status = AllergenMatchStatusResolver.resolve(
            matchedAllergens: matchedAllergens,
            matchedTraces: matchedTraces,
            matchedCustomTerms: matchedCustomTerms,
            strictAllergens: strictAllergens,
            fallback: (unknownDueToMissingOfficialData
                || unknownDueToUncheckedCustomTerms
                || unknownDueToNutritionTableOnlyText
                || unknownDueToUnconfirmedNameAllergen
                || unknownDueToMeaninglessText
                || categoryConflict != nil) ? .unknown : .safe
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
        let isMeaninglessIngredientsText = status == .unknown && unknownDueToMeaninglessText
        let categoryAllergenConflict: ProductCheckResult.CategoryAllergenConflict? = status == .unknown
            ? categoryConflict.map {
                ProductCheckResult.CategoryAllergenConflict(categoryDisplayName: $0.displayName, allergen: $0.allergen)
            }
            : nil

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
            isMeaninglessIngredientsText: isMeaninglessIngredientsText,
            categoryAllergenConflict: categoryAllergenConflict,
            allergenReasons: allergenReasons
        )
    }
}
