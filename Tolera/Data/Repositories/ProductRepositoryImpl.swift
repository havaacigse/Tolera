import Foundation

final class ProductRepositoryImpl: ProductRepository {
    // search-a-licious allergens_tags/categories_tags gibi alanları güvenilir döndürmez;
    // bu yüzden aramadan en fazla bu kadar aday için tam ürün detayı (ayrı istek) çekilir.
    private static let maxCandidateDetailFetches = 20
    private static let searchPageSize = 20
    // 11 istek civarında 429 (Too Many Requests) alındığı gözlendiği için detay istekleri
    // aynı anda en fazla bu kadar paralel yapılır; 429 alınırsa yeni istek hiç başlatılmaz
    // (bkz. `fetchProductDetails`), elde olanla dönülür.
    private static let maxConcurrentDetailFetches = 2

    private let foodService: OpenFoodFactsService
    private let beautyService: OpenFoodFactsService
    private let searchService: OpenFoodFactsSearchService

    // Aynı kategori/metin için oturum boyunca tekrar arama yapılmasın diye bellekte önbelleklenir.
    private var categoryCache: [String: [Product]] = [:]
    private var textSearchCache: [String: [Product]] = [:]
    // Bir alternatif araması içinde aynı barkod birden fazla kategorinin aday listesinde
    // çıkabiliyor; bu durumda ikinci kez detay isteği atılmasın diye barkoda göre önbelleklenir.
    private var candidateProductCache: [String: Product] = [:]

    init(
        foodService: OpenFoodFactsService = OpenFoodFactsService(),
        beautyService: OpenFoodFactsService = OpenFoodFactsService(baseURL: "https://world.openbeautyfacts.org"),
        searchService: OpenFoodFactsSearchService = OpenFoodFactsSearchService()
    ) {
        self.foodService = foodService
        self.beautyService = beautyService
        self.searchService = searchService
    }

    func product(barcode: String) async throws -> Product {
        do {
            let dto = try await foodService.fetchProduct(barcode: barcode)
            return try domainProduct(from: dto)
        } catch OFFServiceError.productNotFound {
            do {
                let dto = try await beautyService.fetchProduct(barcode: barcode)
                return try domainProduct(from: dto)
            } catch {
                #if DEBUG
                print("[Repo][TANI] barkod=\(barcode) (beauty) -> \(debugDescription(of: error))")
                #endif
                throw map(error)
            }
        } catch {
            #if DEBUG
            print("[Repo][TANI] barkod=\(barcode) (food) -> \(debugDescription(of: error))")
            #endif
            throw map(error)
        }
    }

    #if DEBUG
    /// Sadece tanı amaçlı: yakalanan ham hatayı, hangi `ProductError` case'ine eşlendiğini
    /// ve `decoding` ise alttaki `DecodingError`'ın (hangi alan/key olduğunu gösteren) tam
    /// açıklamasını birleştirip okunabilir tek satır döndürür.
    private func debugDescription(of error: Error) -> String {
        let mapped = map(error)
        guard let offError = error as? OFFServiceError else {
            return "ProductError.\(mapped) (ham hata: \(error))"
        }
        switch offError {
        case .productNotFound:
            return "ProductError.notFound"
        case .network(let underlying):
            return "ProductError.network (ham: \(underlying))"
        case .invalidResponse:
            return "ProductError.unknown (invalidResponse)"
        case .decoding(let underlying):
            return "ProductError.unknown (decoding: \(underlying))"
        }
    }
    #endif

    func products(
        inCategory category: String,
        excludingBarcode barcode: String,
        isSatisfied: @escaping ([Product]) -> Bool,
        eliminatedByIngredientsText: @escaping (String) -> Bool
    ) async throws -> [Product] {
        let candidates = try await cachedCandidates(
            forCategory: category,
            excludingBarcode: barcode,
            isSatisfied: isSatisfied,
            eliminatedByIngredientsText: eliminatedByIngredientsText
        )
        return candidates.filter { $0.barcode != barcode }
    }

    func products(
        matchingText text: String,
        excludingBarcode barcode: String,
        isSatisfied: @escaping ([Product]) -> Bool,
        eliminatedByIngredientsText: @escaping (String) -> Bool
    ) async throws -> [Product] {
        let candidates = try await cachedCandidates(
            forText: text,
            excludingBarcode: barcode,
            isSatisfied: isSatisfied,
            eliminatedByIngredientsText: eliminatedByIngredientsText
        )
        return candidates.filter { $0.barcode != barcode }
    }

    /// Verilen kategori daha önce aranmadıysa arayıp sonucu önbelleğe alır; aranmışsa
    /// doğrudan önbellekten döner (ağ isteği yapılmaz). Detay istekleri 429/ağ hatasıyla
    /// başarısız olup HİÇBİR aday elde edilemediyse bu sessizce "alternatif yok" sayılmaz,
    /// çağırana (`FindAlternativesUseCase`) bildirilsin diye hata fırlatılır.
    private func cachedCandidates(
        forCategory category: String,
        excludingBarcode barcode: String,
        isSatisfied: @escaping ([Product]) -> Bool,
        eliminatedByIngredientsText: @escaping (String) -> Bool
    ) async throws -> [Product] {
        if let cached = categoryCache[category] {
            return cached
        }

        let searchCandidates = try await searchService.searchBarcodes(category: category, pageSize: Self.searchPageSize)
        let (candidates, hadLoadError, stoppedEarly) = await fetchCandidateDetails(
            forSearchCandidates: searchCandidates,
            excludingBarcode: barcode,
            isSatisfied: isSatisfied,
            eliminatedByIngredientsText: eliminatedByIngredientsText
        )

        guard !(candidates.isEmpty && hadLoadError) else {
            throw ProductError.network
        }

        // Erken çıkışla (yeterli aday bulunduğu için) durulduysa liste eksik kalmış olabilir;
        // ileride aynı kategori farklı bir ihtiyaçla tekrar sorulursa bu eksik listeyi
        // önbellekten vermemek için sadece taraması tam bittiyse önbelleğe alınır.
        if !stoppedEarly {
            categoryCache[category] = candidates
        }
        return candidates
    }

    /// Aynı desende, metin araması için (bkz. `cachedCandidates(forCategory:excludingBarcode:isSatisfied:eliminatedByIngredientsText:)`).
    private func cachedCandidates(
        forText text: String,
        excludingBarcode barcode: String,
        isSatisfied: @escaping ([Product]) -> Bool,
        eliminatedByIngredientsText: @escaping (String) -> Bool
    ) async throws -> [Product] {
        if let cached = textSearchCache[text] {
            return cached
        }

        let searchCandidates = try await searchService.searchBarcodes(text: text, pageSize: Self.searchPageSize)
        let (candidates, hadLoadError, stoppedEarly) = await fetchCandidateDetails(
            forSearchCandidates: searchCandidates,
            excludingBarcode: barcode,
            isSatisfied: isSatisfied,
            eliminatedByIngredientsText: eliminatedByIngredientsText
        )

        guard !(candidates.isEmpty && hadLoadError) else {
            throw ProductError.network
        }

        if !stoppedEarly {
            textSearchCache[text] = candidates
        }
        return candidates
    }

    /// Taranan ürünün KENDİ barkodunu tam detayını çekmeden ÖNCE eler (aksi halde sınırlı
    /// `maxCandidateDetailFetches` hakkının biri, sonunda zaten elenecek bu barkoda boşa
    /// harcanırdı). Kalanlar için, arama sonucundaki (doğrulanmış) `ingredients_text`/
    /// `ingredients_text_tr` ile `eliminatedByIngredientsText` ön elemesi uygulanır — bu
    /// SADECE aday çıkarabilir, hiçbir adayı eklemez; eleme geçen her aday yine tam detay
    /// isteği ve aynı `CheckProductUseCase` kontrolünden geçecek. Metin boşsa (iki alan da
    /// boş/yok) ön eleme hiç uygulanmaz, aday normal yoldan detay isteğine gider. Barkodu
    /// zaten önbellekte olan adaylar (bkz. `candidateProductCache`) ön elemeden muaf tutulur
    /// — zaten tam veri elde, tekrar sorgulanmayacak.
    private func fetchCandidateDetails(
        forSearchCandidates searchCandidates: [OFFSearchCandidate],
        excludingBarcode barcode: String,
        isSatisfied: @escaping ([Product]) -> Bool,
        eliminatedByIngredientsText: @escaping (String) -> Bool
    ) async -> (products: [Product], hadLoadError: Bool, stoppedEarly: Bool) {
        let filtered = Array(searchCandidates.filter { $0.barcode != barcode }.prefix(Self.maxCandidateDetailFetches))

        let survivingBarcodes = filtered.compactMap { candidate -> String? in
            if candidateProductCache[candidate.barcode] != nil {
                return candidate.barcode
            }

            let combinedText = [candidate.ingredientsText, candidate.ingredientsTextTr]
                .compactMap { $0 }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")

            guard !combinedText.isEmpty else { return candidate.barcode }

            guard eliminatedByIngredientsText(combinedText) else { return candidate.barcode }

            #if DEBUG
            print("[Repo][TANI] aday barkod=\(candidate.barcode) -> ÖN ELEME (arama metninde kullanıcı alerjeni bulundu, detay istenmedi)")
            #endif
            return nil
        }

        return await fetchProductDetails(forBarcodes: survivingBarcodes, isSatisfied: isSatisfied)
    }

    /// Aday barkodların tam ürün detayını en fazla `maxConcurrentDetailFetches` eşzamanlı
    /// istekle çeker. Sonuç dizisi, tamamlanma sırası değil aramadan gelen popülerlik sırası
    /// korunarak döndürülür; detayı alınamayan (ör. kaldırılmış, `ProductError.notFound`)
    /// ürünler sessizce atlanır, ama 429/ağ hatası gibi diğer hatalar `hadLoadError` ile
    /// işaretlenir (bkz. çağıran `cachedCandidates`) VE bu aramada yeni istek başlatılmasını
    /// durdurur (sırada olanlar tamamlanır, ama yenisi başlamaz). `isSatisfied`, o ana kadar
    /// (popülerlik sırasıyla) toplanan ürünlerle her yeni detay geldiğinde tekrar
    /// değerlendirilir; `true` olursa da aynı şekilde yeni istek başlatılmaz. Zaten
    /// `candidateProductCache`'te olan barkodlar için hiç ağ isteği yapılmaz.
    private func fetchProductDetails(
        forBarcodes barcodes: [String],
        isSatisfied: @escaping ([Product]) -> Bool
    ) async -> (products: [Product], hadLoadError: Bool, stoppedEarly: Bool) {
        var productsByIndex: [Int: Product] = [:]
        var hadLoadError = false
        var stoppedEarly = false

        await withTaskGroup(of: (Int, Product?, Bool).self) { group in
            var nextIndex = 0

            // Önbellekte olan barkodları (ağ isteği yapmadan) sırayla tüketir, gerçek bir
            // ağ isteği gereken ilk barkodu bulunca TEK bir görev başlatıp döner.
            func addTask() {
                while nextIndex < barcodes.count {
                    let index = nextIndex
                    let candidateBarcode = barcodes[index]
                    nextIndex += 1

                    if let cached = candidateProductCache[candidateBarcode] {
                        #if DEBUG
                        print("[Repo][TANI] aday barkod=\(candidateBarcode) -> önbellekten (ikinci istek yapılmadı)")
                        #endif
                        productsByIndex[index] = cached
                        continue
                    }

                    group.addTask {
                        do {
                            let product = try await self.product(barcode: candidateBarcode)
                            return (index, product, false)
                        } catch ProductError.notFound {
                            #if DEBUG
                            print("[Repo][TANI] aday barkod=\(candidateBarcode) -> notFound (atlanıyor)")
                            #endif
                            return (index, nil, false)
                        } catch {
                            #if DEBUG
                            print("[Repo][TANI] aday barkod=\(candidateBarcode) -> YÜK HATASI: \(error)")
                            #endif
                            return (index, nil, true)
                        }
                    }
                    return
                }
            }

            for _ in 0..<min(Self.maxConcurrentDetailFetches, barcodes.count) {
                addTask()
            }

            for await (index, product, loadError) in group {
                if let product {
                    productsByIndex[index] = product
                    candidateProductCache[barcodes[index]] = product
                }
                if loadError {
                    hadLoadError = true
                }

                let orderedSoFar = barcodes.indices.compactMap { productsByIndex[$0] }
                if hadLoadError || isSatisfied(orderedSoFar) {
                    stoppedEarly = nextIndex < barcodes.count
                } else {
                    addTask()
                }
            }
        }

        return (barcodes.indices.compactMap { productsByIndex[$0] }, hadLoadError, stoppedEarly)
    }

    private func domainProduct(from dto: OFFProductDTO) throws -> Product {
        guard let product = dto.toDomain() else {
            throw ProductError.notFound
        }
        return product
    }

    private func map(_ error: Error) -> ProductError {
        guard let offError = error as? OFFServiceError else {
            return .unknown
        }
        switch offError {
        case .productNotFound:
            return .notFound
        case .network:
            return .network
        case .invalidResponse, .decoding:
            return .unknown
        }
    }
}
