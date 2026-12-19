import Foundation

/// Denenen kategorilerin tamamı ağ/sunucu hatasıyla başarısız olduğunda fırlatılır.
/// "Sonuç bulunamadı" (boş dizi) ile "yüklenemedi" durumunu ayırt etmek için kullanılır.
enum FindAlternativesError: Error {
    case loadFailed
}

/// Kullanıcı için uygun olmayan (unsafe/caution) bir ürüne, aynı kategoriden güvenli
/// alternatifler önerir. İçindekiler metni olmayan (unknown) ürünler asla önerilmez;
/// sadece gerçekten "safe" sonuç verenler listelenir.
struct FindAlternativesUseCase {
    private let productRepository: ProductRepository
    private let checkProductUseCase: CheckProductUseCase
    private let ingredientAllergenDetector = IngredientAllergenDetector()

    private let maxResults = 5
    /// Kural A: en fazla 1 seviye yukarı çıkılır. Gerçek OFF verisiyle ölçüldü: 2 seviye
    /// yukarı çıkmak, OFF'un kendi hatalı kategori etiketlemesi yüzünden tamamen alakasız
    /// sonuçlara yol açabiliyordu (ör. bir süt-içecek tozu ürününün kategori kuyruğunda
    /// "en:olive-oils" gibi alakasız bir etiket de vardı, 2 seviye yukarı çıkınca 5/5 zeytinyağı
    /// "alternatif" diye önerilmişti). 1 seviyeyle sınırlamak bu riski azaltır; gerçekten aynı
    /// türden ürünler (ör. mayonez) zaten en spesifik kategoriden bulunduğu için etkilenmez.
    private let maxCategoryLevelsUp = 1

    /// Kategori ağacında üst seviyeye çıkarken bu kategorilere ASLA çıkılmaz: bunlar
    /// ürün türünden bağımsız, çok geniş "her şeyi" kapsayan kategoriler olduğundan
    /// (ör. "en:snacks" altında hem bisküvi hem cips hem çikolata vardır), buraya
    /// çıkmak alakasız ürünleri "alternatif" diye önermeye yol açardı.
    private static let excludedBroadCategories: Set<String> = [
        "en:condiments", "en:snacks", "en:sweet-snacks", "en:beverages",
        "en:plant-based-foods", "en:plant-based-foods-and-beverages",
        "en:foods", "en:groceries"
    ]

    /// Bitkisel sütler süte alternatif sayılır: SADECE "en:milks" için — "en:dairies" tek
    /// başına yetmez (ör. peynir "en:dairies" altındadır ama süt değildir, bitkisel süt ona
    /// "alternatif" sayılmamalı). Kategori aramasında orijinal "en:milks" içeriyorsa eşdeğer
    /// kategori de doğrudan denenir (`categoriesFromMostSpecific`); isim tabanlı yedek
    /// aramanın kategori-alaka filtresinde de (`appendSafeAlternatives`) bu eşleşme geçerli
    /// sayılır. Güvenlik kontrolünü ASLA yumuşatmaz — aday yine `CheckProductUseCase`'ten
    /// `.safe` geçmek zorundadır. Başka bir eşdeğerlik eklenmedi.
    private static let categoryEquivalents: [String: [String]] = [
        "en:milks": ["en:plant-milks", "en:milk-substitutes"]
    ]

    /// Bitkisel süt kategorisindeki (en:plant-milks/en:milk-substitutes) bir aday, SADECE
    /// adında (Türkçe küçük harf, kelime başı) "süt"/"milk" geçiyorsa DOĞRUDAN "süt
    /// alternatifi" sayılır. "içece"/"drink" TEK BAŞINA yetmez — "Maltana Ananas Alkolsüz
    /// Malt İçecek" gibi süt/bitkisel-süt ile ilgisi olmayan bir ürün sırf "içecek" kelimesi
    /// geçtiği için geçmesin diye, "içece"/"drink" ayrıca adında bilinen bir bitkisel-süt
    /// kaynağı (yulaf, badem, soya, pirinç, hindistan cevizi, fındık, oat, almond, soy, rice,
    /// coconut) geçiyorsa kabul edilir. "içecek" yerine "içece" kullanıldı ki Türkçe ünsüz
    /// yumuşaması nedeniyle "içeceği" gibi çekimli hallerde de kelime başı eşleşmesi çalışsın
    /// (bkz. `TurkishWordMatcher.matchesWordStart`, salt literal önek arar).
    private static let plantMilkCategories: Set<String> = ["en:plant-milks", "en:milk-substitutes"]
    private static let plantMilkDirectNameMarkers = ["süt", "milk"]
    private static let plantMilkDrinkNameMarkers = ["içece", "drink"]
    private static let plantMilkSourceWords = [
        "yulaf", "badem", "soya", "pirinç", "hindistan cevizi", "fındık",
        "oat", "almond", "soy", "rice", "coconut"
    ]

    private static func nameIndicatesMilkEquivalent(_ name: String) -> Bool {
        let normalizedName = TurkishWordMatcher.normalize(name)
        if plantMilkDirectNameMarkers.contains(where: { TurkishWordMatcher.matchesWordStart(keyword: $0, in: normalizedName) }) {
            return true
        }
        let hasDrinkMarker = plantMilkDrinkNameMarkers.contains { TurkishWordMatcher.matchesWordStart(keyword: $0, in: normalizedName) }
        guard hasDrinkMarker else { return false }
        return plantMilkSourceWords.contains { TurkishWordMatcher.matchesWordStart(keyword: $0, in: normalizedName) }
    }

    /// Ürün adında, marka kelimeleri ve "anlamsız" kelimeler (sadece sayı, ya da
    /// "g"/"kg"/"ml" gibi kısa birim kısaltmaları) sayılmaz — bir ürün adı genelde
    /// "<Marka> <Ürün türü> <ağırlık/birim>" şeklinde olduğundan, bunlar atılınca kalan
    /// SON kelime ürünün gerçek türünü temsil eder (ör. "Tat Mayonez" → "mayonez",
    /// "Eti Browni ... Kek 165 G" → "kek").
    private static let nonMeaningfulNameWords: Set<String> = ["g", "gr", "kg", "ml", "lt", "l", "cl", "adet", "paket"]

    init(
        productRepository: ProductRepository,
        checkProductUseCase: CheckProductUseCase = CheckProductUseCase()
    ) {
        self.productRepository = productRepository
        self.checkProductUseCase = checkProductUseCase
    }

    func execute(
        for product: Product,
        currentStatus: CheckStatus,
        userAllergens: Set<Allergen>,
        customTerms: [String],
        strictAllergens: Set<Allergen> = []
    ) async throws -> [Product] {
        // Sadece uygun olmayan sonuçlar için alternatif aranır; safe/unknown'da arama gereksizdir.
        guard currentStatus == .unsafe || currentStatus == .caution else { return [] }

        var alternatives: [Product] = []
        var seenBarcodes: Set<String> = [product.barcode]
        var seenNameBrandKeys: Set<String> = [Self.nameBrandKey(for: product)]

        let categoriesToTry = categoriesFromMostSpecific(product.categories)
        var didAnyCategorySucceed = false

        for category in categoriesToTry {
            guard alternatives.count < maxResults else { break }

            let candidates: [Product]
            do {
                candidates = try await productRepository.products(
                    inCategory: category,
                    excludingBarcode: product.barcode,
                    isSatisfied: { [alternatives] fetchedSoFar in
                        alternatives.count + self.safeCount(
                            in: fetchedSoFar,
                            userAllergens: userAllergens,
                            customTerms: customTerms,
                            strictAllergens: strictAllergens
                        ) >= maxResults
                    },
                    eliminatedByIngredientsText: { text in
                        self.isEliminated(byIngredientsText: text, userAllergens: userAllergens)
                    }
                )
                didAnyCategorySucceed = true
            } catch {
                // Bu kategori seviyesi başarısız oldu; bir üst kategoriyle devam edilir.
                continue
            }

            appendSafeAlternatives(
                from: candidates,
                userAllergens: userAllergens,
                customTerms: customTerms,
                strictAllergens: strictAllergens,
                requireNarrowCategoryOverlapWith: nil,
                into: &alternatives,
                seenBarcodes: &seenBarcodes,
                seenNameBrandKeys: &seenNameBrandKeys
            )
        }

        // Denenecek kategori vardı ama HİÇBİRİ başarılı olmadıysa (ör. hepsi ağ hatası
        // verdi) bu "sonuç yok" değil "yüklenemedi" demektir. Denenecek kategori hiç
        // yoksa (kategori boş ya da hepsi geniş-kategori listesiyle elendi) bu bir
        // yükleme hatası değildir; aşağıdaki isim tabanlı yedek aramaya geçilir.
        guard categoriesToTry.isEmpty || didAnyCategorySucceed else {
            throw FindAlternativesError.loadFailed
        }

        // Kategori yoksa veya kategorilerden hiç alternatif çıkmadıysa, ürün adındaki
        // (marka hariç) son anlamlı kelimeyle OFF'ta serbest metin araması denenir.
        if alternatives.isEmpty, let fallbackText = lastMeaningfulNameWord(of: product) {
            // Önceden `try?` ile sessizce yutuluyordu: 429/ağ hatasında bu arama da
            // "alternatif yok" (boş dizi) sanılıyordu. Artık hata çağırana (`execute()`
            // üzerinden) yansıtılır, UI'da "yüklenemedi" olarak ayırt edilebilsin diye.
            let candidates: [Product]
            do {
                candidates = try await productRepository.products(
                    matchingText: fallbackText,
                    excludingBarcode: product.barcode,
                    isSatisfied: { fetchedSoFar in
                        self.safeCount(
                            in: fetchedSoFar,
                            userAllergens: userAllergens,
                            customTerms: customTerms,
                            strictAllergens: strictAllergens
                        ) >= maxResults
                    },
                    eliminatedByIngredientsText: { text in
                        self.isEliminated(byIngredientsText: text, userAllergens: userAllergens)
                    }
                )
            } catch {
                throw error
            }
            appendSafeAlternatives(
                from: candidates,
                userAllergens: userAllergens,
                customTerms: customTerms,
                strictAllergens: strictAllergens,
                requireNarrowCategoryOverlapWith: product,
                into: &alternatives,
                seenBarcodes: &seenBarcodes,
                seenNameBrandKeys: &seenNameBrandKeys
            )
        }

        return alternatives
    }

    /// Verilen adayları (kategori ya da isim aramasından) sırayla değerlendirir: boş/sadece
    /// boşluklu ada sahip olanlar, daha önce görülenler (barkod ya da aynı ad+marka — OFF'ta
    /// aynı ürün farklı barkodlarla birden fazla kayıtlı olabiliyor) ve `CheckProductUseCase`
    /// sonucu `.safe` olmayanlar (unsafe/caution/unknown — belirsiz ASLA önerilmez) elenir.
    ///
    /// `requireNarrowCategoryOverlapWith`: SADECE isim tabanlı yedek arama (serbest metin)
    /// için verilir. İsim araması tek bir kelimeyle (ör. "süt") OFF'ta metin eşleşmesi yaptığı
    /// için, orijinal ürünle ALAKASIZ ama aynı kelimeyi adında taşıyan ürünler de dönebilir
    /// (ör. "Tam Yağlı Süt" için "Süt Mısır" — mısırın bir çeşidi, süt ürünü değil). Bu yüzden
    /// adayın `categories_tags`'i, orijinalin GENİŞ olmayan (`excludedBroadCategories`)
    /// kategorilerinden en az biriyle örtüşmüyorsa elenir. Orijinalin hiç dar kategorisi
    /// yoksa (kategori hiç yok ya da hepsi geniş) karşılaştıracak veri olmadığından bu kural
    /// uygulanmaz. Kategori aramasından gelen adaylar zaten kendi kategorisinden geldiği için
    /// bu parametre `nil` verilir, hiç etkilenmezler.
    private func appendSafeAlternatives(
        from candidates: [Product],
        userAllergens: Set<Allergen>,
        customTerms: [String],
        strictAllergens: Set<Allergen>,
        requireNarrowCategoryOverlapWith originalProduct: Product?,
        into alternatives: inout [Product],
        seenBarcodes: inout Set<String>,
        seenNameBrandKeys: inout Set<String>
    ) {
        let originalNarrowCategories = originalProduct.map { original -> Set<String> in
            let base = Set(original.categories).subtracting(Self.excludedBroadCategories)
            return base.union(base.flatMap { Self.categoryEquivalents[$0] ?? [] })
        }

        for candidate in candidates {
            guard alternatives.count < maxResults else { break }
            guard !seenBarcodes.contains(candidate.barcode) else { continue }
            seenBarcodes.insert(candidate.barcode)

            guard !candidate.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            let nameBrandKey = Self.nameBrandKey(for: candidate)
            guard !seenNameBrandKeys.contains(nameBrandKey) else { continue }
            seenNameBrandKeys.insert(nameBrandKey)

            if let originalNarrowCategories, !originalNarrowCategories.isEmpty {
                guard !originalNarrowCategories.isDisjoint(with: Set(candidate.categories)) else { continue }
            }

            if !Self.plantMilkCategories.isDisjoint(with: Set(candidate.categories)) {
                guard Self.nameIndicatesMilkEquivalent(candidate.name) else { continue }
            }

            let result = checkProductUseCase.execute(
                product: candidate,
                userAllergens: userAllergens,
                customTerms: customTerms,
                strictAllergens: strictAllergens
            )
            guard result.status == .safe else { continue }

            alternatives.append(candidate)
        }
    }

    /// Arama sonucundaki (detay isteğinden ÖNCEKİ) içindekiler metninde kullanıcının
    /// alerjenlerinden biri "contains" ya da "mayContain" olarak geçiyorsa `true` döner —
    /// bu durumda `CheckProductUseCase` zaten asla `.safe` döndürmeyeceği için (ne strict
    /// ne de normal alerjende "safe" eşleşmiş alerjenle birlikte mümkün değildir) repository
    /// bu aday için detay isteğini atlayabilir. Custom terms burada kontrol edilmez (sadece
    /// standart alerjenler); bu sadece bir ön eleme olduğundan eksik kalan durumlar yine
    /// tam detay + `CheckProductUseCase` ile doğru şekilde elenir, hiçbir zaman yanlışlıkla
    /// "safe" sayılmaz.
    private func isEliminated(byIngredientsText text: String, userAllergens: Set<Allergen>) -> Bool {
        let detection = ingredientAllergenDetector.detect(in: text)
        return !detection.contains.union(detection.mayContain).isDisjoint(with: userAllergens)
    }

    /// Verilen adaylardan kaçının `CheckProductUseCase` sonucuna göre `.safe` olduğunu sayar.
    /// Sadece repository'ye "yeterince güvenli aday bulundu, daha fazla detay isteği
    /// gerekmiyor" sinyalini vermek (erken çıkış) için kullanılır; nihai filtreleme hâlâ
    /// `appendSafeAlternatives`'ta yapılır, burada tekrarlanan kontrol sadece bir tahmindir.
    private func safeCount(
        in candidates: [Product],
        userAllergens: Set<Allergen>,
        customTerms: [String],
        strictAllergens: Set<Allergen>
    ) -> Int {
        candidates.filter {
            checkProductUseCase.execute(
                product: $0,
                userAllergens: userAllergens,
                customTerms: customTerms,
                strictAllergens: strictAllergens
            ).status == .safe
        }.count
    }

    /// En spesifik kategoriden (dizinin son elemanı) başlayıp en fazla 2 üst seviyeye
    /// çıkan kategori listesini döndürür (ör. ["biscuits", "biscuits-and-cakes", "snacks"]),
    /// `excludedBroadCategories`'teki aşırı geniş kategoriler bu listeden çıkarılmış olarak.
    /// Listedeki bir kategorinin `categoryEquivalents`'ta eşdeğeri varsa (ör. "en:milks" →
    /// "en:plant-milks"), o da hemen ardından (metin aramasını beklemeden) eklenir.
    private func categoriesFromMostSpecific(_ categories: [String]) -> [String] {
        let levelCount = min(1 + maxCategoryLevelsUp, categories.count)
        let base = categories.suffix(levelCount).reversed().filter { !Self.excludedBroadCategories.contains($0) }

        var result: [String] = []
        var seen: Set<String> = []
        for category in base {
            if seen.insert(category).inserted {
                result.append(category)
            }
            for equivalent in Self.categoryEquivalents[category] ?? [] where seen.insert(equivalent).inserted {
                result.append(equivalent)
            }
        }
        return result
    }

    /// Ürün adındaki, marka kelimeleri ve `nonMeaningfulNameWords`/sadece sayılardan oluşan
    /// kelimeler hariç tutulduktan sonra kalan SON kelimeyi döndürür (ör. "Tat Mayonez"
    /// (marka: "Tat") → "mayonez"). Hiçbiri kalmazsa (ör. ürün adı markayla aynıysa) nil döner.
    private func lastMeaningfulNameWord(of product: Product) -> String? {
        let brandWords = Set((product.brand ?? "").split(separator: " ").map { TurkishWordMatcher.normalize(String($0)) })

        let words = product.name.split(separator: " ").map(String.init)
        for word in words.reversed() {
            let normalized = TurkishWordMatcher.normalize(word)
            guard !brandWords.contains(normalized) else { continue }
            guard !Self.nonMeaningfulNameWords.contains(normalized) else { continue }
            guard normalized.count > 1, normalized.contains(where: \.isLetter) else { continue }
            return normalized
        }
        return nil
    }

    /// Ad+marka tekliği için anahtar: OFF'ta aynı fiziksel ürün farklı barkodlarla birden
    /// fazla kayıtlı olabiliyor (ör. "Tat Ketçap Mayonez Seti" iki farklı barkodla), bu
    /// yüzden sadece barkoda göre tekilleştirme yetmiyor.
    private static func nameBrandKey(for product: Product) -> String {
        let name = TurkishWordMatcher.normalize(product.name.trimmingCharacters(in: .whitespacesAndNewlines))
        let brand = TurkishWordMatcher.normalize((product.brand ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        return name + "|" + brand
    }
}
