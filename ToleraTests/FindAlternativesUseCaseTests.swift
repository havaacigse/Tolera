import Testing
@testable import Tolera

struct FindAlternativesUseCaseTests {
    private struct MockNetworkError: Error {}

    private final class MockProductRepository: ProductRepository, @unchecked Sendable {
        var categoryResults: [String: [Product]] = [:]
        var categoryErrors: [String: Error] = [:]
        var textResults: [String: [Product]] = [:]
        var textErrors: [String: Error] = [:]
        private(set) var requestedCategories: [String] = []
        private(set) var requestedTexts: [String] = []

        func product(barcode: String) async throws -> Product {
            throw ProductError.notFound
        }

        func products(inCategory category: String, excludingBarcode barcode: String, isSatisfied: @escaping ([Product]) -> Bool, eliminatedByIngredientsText: @escaping (String) -> Bool) async throws -> [Product] {
            requestedCategories.append(category)
            if let error = categoryErrors[category] {
                throw error
            }
            return categoryResults[category] ?? []
        }

        func products(matchingText text: String, excludingBarcode barcode: String, isSatisfied: @escaping ([Product]) -> Bool, eliminatedByIngredientsText: @escaping (String) -> Bool) async throws -> [Product] {
            requestedTexts.append(text)
            if let error = textErrors[text] {
                throw error
            }
            return textResults[text] ?? []
        }
    }

    private func makeProduct(
        barcode: String,
        name: String? = nil,
        brand: String? = "Marka",
        allergens: Set<Allergen> = [],
        traces: Set<Allergen> = [],
        ingredientsText: String? = "su, şeker",
        categories: [String] = ["en:snacks", "en:biscuits"]
    ) -> Product {
        Product(
            barcode: barcode,
            name: name ?? "Ürün \(barcode)",
            brand: brand,
            imageURL: nil,
            ingredientsText: ingredientsText,
            allergens: allergens,
            traces: traces,
            categories: categories,
            type: .food
        )
    }

    @Test func safeDurumundaAramaYapilmaz() async throws {
        let repository = MockProductRepository()
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "1")

        let result = try await useCase.execute(for: product, currentStatus: .safe, userAllergens: [.milk], customTerms: [])

        #expect(result.isEmpty)
        #expect(repository.requestedCategories.isEmpty)
    }

    @Test func unknownDurumundaAramaYapilmaz() async throws {
        let repository = MockProductRepository()
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "1")

        let result = try await useCase.execute(for: product, currentStatus: .unknown, userAllergens: [.milk], customTerms: [])

        #expect(result.isEmpty)
        #expect(repository.requestedCategories.isEmpty)
    }

    @Test func unsafeVeUnknownAdaylarElenirSadeceSafeOlanlarDoner() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su"),
            makeProduct(barcode: "unsafe-1", allergens: [.milk], ingredientsText: "süt"),
            makeProduct(barcode: "unknown-1", ingredientsText: nil)
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["safe-1"])
    }

    /// İçindekiler metni olmayan ama OFF'ta kullanıcının alerjeniyle İLGİSİZ bir etiketi
    /// (gluten) olan bir aday, "safe" sayılıp alternatif olarak önerilmemeli: bu ürünün
    /// kullanıcının GERÇEK alerjeni (süt) için hiçbir doğrulanabilir verisi yok.
    @Test func icindekilerBosVeIlgisizOffEtiketliAdayAlternatifteGösterilmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su"),
            makeProduct(barcode: "unverified-1", allergens: [.gluten], ingredientsText: nil)
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["safe-1"])
    }

    @Test func ayniBarkodHaricTutulur() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "original", ingredientsText: "şeker, su"),
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(for: product, currentStatus: .caution, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["safe-1"])
    }

    @Test func enFazlaBesSonucDonerVeFazlasiIcinAramaYapmaz() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = (1...7).map {
            makeProduct(barcode: "safe-\($0)", ingredientsText: "şeker, su")
        }
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.count == 5)
        #expect(repository.requestedCategories == ["en:biscuits"])
    }

    @Test func yeterliSonucYoksaUstKategoriyeCikar() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su")
        ]
        repository.categoryResults["en:biscuits-and-cakes"] = [
            makeProduct(barcode: "safe-2", ingredientsText: "şeker, su"),
            makeProduct(barcode: "safe-3", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", categories: ["en:biscuits-and-cakes", "en:biscuits"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(Set(result.map(\.barcode)) == ["safe-1", "safe-2", "safe-3"])
        #expect(repository.requestedCategories == ["en:biscuits", "en:biscuits-and-cakes"])
    }

    @Test func enFazlaIkiUstSeviyeyeCikar() async throws {
        let repository = MockProductRepository()
        // Hiçbir kategoride yeterli sonuç yok; en fazla 3 kategori (en spesifik + 2 üst) denenmeli.
        // "en:foods" (4. seviye) hem derinlik sınırı hem de geniş-kategori listesi yüzünden
        // hiç denenmemeli.
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(
            barcode: "original",
            categories: ["en:foods", "en:cakes", "en:biscuits-and-cakes", "en:biscuits"]
        )

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [], customTerms: [])

        #expect(result.isEmpty)
        #expect(repository.requestedCategories == ["en:biscuits", "en:biscuits-and-cakes", "en:cakes"])
    }

    @Test func tumKategorilerAgHatasiVerirseHataFirlatir() async {
        let repository = MockProductRepository()
        repository.categoryErrors["en:biscuits"] = MockNetworkError()
        repository.categoryErrors["en:snacks"] = MockNetworkError()
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", categories: ["en:snacks", "en:biscuits"])

        await #expect(throws: FindAlternativesError.loadFailed) {
            try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])
        }
    }

    @Test func birKategoriBasarisizOlsaDaDigeriBasariliysaHataFirlatmaz() async throws {
        let repository = MockProductRepository()
        repository.categoryErrors["en:biscuits"] = MockNetworkError()
        repository.categoryResults["en:biscuits-and-cakes"] = [
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", categories: ["en:biscuits-and-cakes", "en:biscuits"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["safe-1"])
    }

    // MARK: - 1) Ürün adı boş/sadece boşluklu aday dönmez

    @Test func urunAdiBosVeyaSadeceBosluklOlanAdaylarAlternatifOlarakDonmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "blank-1", name: "   ", ingredientsText: "şeker, su"),
            makeProduct(barcode: "blank-2", name: "", ingredientsText: "şeker, su"),
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["safe-1"])
    }

    // MARK: - 3) Belirli geniş kategorilere asla çıkılmaz

    @Test func belirliGenisKategorilereAslaCikilmaz() async throws {
        let repository = MockProductRepository()
        let useCase = FindAlternativesUseCase(productRepository: repository)
        // En spesifik "en:biscuits"; normalde 2 üst seviyeye çıkılırdı ("en:snacks", "en:foods")
        // ama ikisi de hariç tutulan geniş kategori listesinde.
        let product = makeProduct(
            barcode: "original",
            categories: ["en:groceries", "en:foods", "en:snacks", "en:biscuits"]
        )

        _ = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [], customTerms: [])

        #expect(repository.requestedCategories == ["en:biscuits"])
    }

    // MARK: - 6) 429/ağ hatası "bulunamadı" değil "yüklenemedi" olarak yansır

    @Test func yedekMetinAramasiAgHatasiVerirseBulunamadiDegilYuklenemediOlur() async {
        let repository = MockProductRepository()
        repository.textErrors["mayonez"] = MockNetworkError()
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tat Mayonez", brand: "Tat", categories: [])

        await #expect(throws: (any Error).self) {
            _ = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])
        }
    }

    // MARK: - 5) Kategori yoksa/sonuç çıkmadıysa isim tabanlı yedek arama

    @Test func kategoriYoksaIsimdekiSonAnlamliKelimeyleYedekAramaYapilir() async throws {
        let repository = MockProductRepository()
        repository.textResults["mayonez"] = [
            makeProduct(barcode: "text-safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tat Mayonez", brand: "Tat", categories: [])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(repository.requestedTexts == ["mayonez"])
        #expect(result.map(\.barcode) == ["text-safe-1"])
    }

    @Test func kategorilerdenHicAlternatifCikmazsaIsimTabanliYedekAramaYapilir() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "unsafe-1", allergens: [.milk], ingredientsText: "süt")
        ]
        repository.textResults["mayonez"] = [
            makeProduct(barcode: "text-safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(
            barcode: "original",
            name: "Tat Mayonez",
            brand: "Tat",
            categories: ["en:biscuits"]
        )

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(repository.requestedTexts == ["mayonez"])
        #expect(result.map(\.barcode) == ["text-safe-1"])
    }

    /// Süt strict (ciddi alerji) ise, adayın sütü sadece eser miktar (mayContain/traces)
    /// olarak taşıması bile onu alternatif olarak elemeli — `CheckProductUseCase` strict
    /// alerjende mayContain'i unsafe saydığından, bu otomatik devralınır.
    @Test func strictAlerjendeEserMiktarTasiyanAdayAlternatifOlarakDonmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:biscuits"] = [
            makeProduct(barcode: "trace-1", traces: [.milk], ingredientsText: "şeker, su"),
            makeProduct(barcode: "safe-1", ingredientsText: "şeker, su")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original")

        let result = try await useCase.execute(
            for: product,
            currentStatus: .unsafe,
            userAllergens: [.milk],
            customTerms: [],
            strictAllergens: [.milk]
        )

        #expect(result.map(\.barcode) == ["safe-1"])
    }
}
