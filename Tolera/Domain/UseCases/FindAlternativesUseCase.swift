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

    private let maxResults = 5
    private let maxCategoryLevelsUp = 2

    /// Kategori ağacında üst seviyeye çıkarken bu kategorilere ASLA çıkılmaz: bunlar
    /// ürün türünden bağımsız, çok geniş "her şeyi" kapsayan kategoriler olduğundan
    /// (ör. "en:snacks" altında hem bisküvi hem cips hem çikolata vardır), buraya
    /// çıkmak alakasız ürünleri "alternatif" diye önermeye yol açardı.
    private static let excludedBroadCategories: Set<String> = [
        "en:condiments", "en:snacks", "en:sweet-snacks", "en:beverages",
        "en:plant-based-foods", "en:plant-based-foods-and-beverages",
        "en:foods", "en:groceries"
    ]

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

        let categoriesToTry = categoriesFromMostSpecific(product.categories)
        var didAnyCategorySucceed = false

        for category in categoriesToTry {
            guard alternatives.count < maxResults else { break }

            let candidates: [Product]
            do {
                candidates = try await productRepository.products(inCategory: category, excludingBarcode: product.barcode)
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
                into: &alternatives,
                seenBarcodes: &seenBarcodes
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
            if let candidates = try? await productRepository.products(matchingText: fallbackText, excludingBarcode: product.barcode) {
                appendSafeAlternatives(
                    from: candidates,
                    userAllergens: userAllergens,
                    customTerms: customTerms,
                    strictAllergens: strictAllergens,
                    into: &alternatives,
                    seenBarcodes: &seenBarcodes
                )
            }
        }

        return alternatives
    }

    /// Verilen adayları (kategori ya da isim aramasından) sırayla değerlendirir: boş/sadece
    /// boşluklu ada sahip olanlar, daha önce görülenler ve `CheckProductUseCase` sonucu
    /// `.safe` olmayanlar (unsafe/caution/unknown — belirsiz ASLA önerilmez) elenir.
    private func appendSafeAlternatives(
        from candidates: [Product],
        userAllergens: Set<Allergen>,
        customTerms: [String],
        strictAllergens: Set<Allergen>,
        into alternatives: inout [Product],
        seenBarcodes: inout Set<String>
    ) {
        for candidate in candidates {
            guard alternatives.count < maxResults else { break }
            guard !seenBarcodes.contains(candidate.barcode) else { continue }
            seenBarcodes.insert(candidate.barcode)

            guard !candidate.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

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

    /// En spesifik kategoriden (dizinin son elemanı) başlayıp en fazla 2 üst seviyeye
    /// çıkan kategori listesini döndürür (ör. ["biscuits", "biscuits-and-cakes", "snacks"]),
    /// `excludedBroadCategories`'teki aşırı geniş kategoriler bu listeden çıkarılmış olarak.
    private func categoriesFromMostSpecific(_ categories: [String]) -> [String] {
        let levelCount = min(1 + maxCategoryLevelsUp, categories.count)
        return categories.suffix(levelCount).reversed().filter { !Self.excludedBroadCategories.contains($0) }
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
}
