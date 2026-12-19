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

    @Test func enFazlaBirUstSeviyeyeCikar() async throws {
        let repository = MockProductRepository()
        // Hiçbir kategoride yeterli sonuç yok; en fazla 2 kategori (en spesifik + 1 üst)
        // denenmeli. "en:cakes" (2 seviye yukarı) VE "en:foods" (geniş kategori listesi
        // yüzünden zaten) hiç denenmemeli — bkz. Kural A: gerçek OFF verisinde (Nero ürünü)
        // 2 seviye yukarı çıkmak alakasız kategorilere (zeytinyağı) ulaşabiliyordu.
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(
            barcode: "original",
            categories: ["en:foods", "en:cakes", "en:biscuits-and-cakes", "en:biscuits"]
        )

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [], customTerms: [])

        #expect(result.isEmpty)
        #expect(repository.requestedCategories == ["en:biscuits", "en:biscuits-and-cakes"])
    }

    /// Kural A — ölçümdeki "Nero" vakası: en özel kategori (en:milk-powders) ve 1 üst
    /// (en:dehydrated-beverages) sonuç vermiyor; 2 üst seviyedeki "en:olive-oils" ALAKASIZ
    /// bir kategori ama OFF'un kendi (hatalı) etiketlemesi yüzünden oraya ulaşılabiliyordu.
    /// En fazla 1 seviye yukarı çıkınca bu kategoriye hiç ulaşılmamalı.
    @Test func kuralA_enFazlaBirSeviyeYukariAlakasizIkiSeviyeYukariKategoriyiEler() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:olive-oils"] = [
            makeProduct(barcode: "olive-1", name: "Zeytinyağı", ingredientsText: "zeytinyağı")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(
            barcode: "original",
            name: "Nero",
            categories: ["en:olive-oils", "en:dehydrated-beverages", "en:milk-powders"]
        )

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [], customTerms: [])

        #expect(!repository.requestedCategories.contains("en:olive-oils"))
        #expect(repository.requestedCategories == ["en:milk-powders", "en:dehydrated-beverages"])
        #expect(result.isEmpty)
    }

    /// Kural A — ölçümdeki "Tat Mayonez" vakası: en özel kategori (en:mayonnaises) adayları
    /// var, "en:condiments" zaten geniş-kategori listesiyle hariç tutuluyordu. En fazla 1
    /// seviye yukarı çıkma kısıtlaması bu ürünü ETKİLEMEMELİ.
    @Test func kuralA_mayonezAdaylariEtkilenmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:mayonnaises"] = [
            makeProduct(barcode: "mayonnaise-1", name: "Tukaş Mayonez", ingredientsText: "su, bitkisel yağ, nişasta")
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(
            barcode: "original",
            name: "Tat Mayonez",
            categories: ["en:condiments", "en:sauces", "en:mayonnaises"]
        )

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["mayonnaise-1"])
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

    // MARK: - 6) İsim tabanlı yedek aramada kategori alakası

    /// İsim araması tek bir kelimeyle ("süt") OFF'ta serbest metin eşleşmesi yaptığı için,
    /// orijinal ürünle İÇERİK olarak alakasız ama adında aynı kelimeyi taşıyan ürünler de
    /// dönebilir ("Süt Mısır" — mısırın bir çeşidi, süt ürünü değil). `CheckProductUseCase`'ten
    /// `.safe` geçse bile (süt alerjisi için gerçekten güvenlidir) kategori ALAKASIZLIĞI
    /// yüzünden "alternatif" olarak gösterilmemeli. "Badem Sütü" (bitkisel süt) ise süte
    /// eşdeğer kabul edildiği için (bkz. `categoryEquivalents`) elenmez, aşağıdaki ayrı testte.
    @Test func metinAramasindanGelenKategoriAlakasizAdayElenir() async throws {
        let repository = MockProductRepository()
        repository.textResults["süt"] = [
            makeProduct(
                barcode: "corn-1",
                name: "Süt Mısır",
                ingredientsText: "mısır, su, şeker",
                categories: ["en:canned-vegetables", "en:corn"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(repository.requestedTexts == ["süt"])
        #expect(result.isEmpty)
    }

    /// Bitkisel sütler süte alternatif sayılır (bkz. `categoryEquivalents`): "Badem Sütü"
    /// (`en:plant-milks`/`en:milk-substitutes`) orijinalin (`en:dairies`/`en:milks`) dar
    /// kategorileriyle birebir örtüşmese de, güvenlik kontrolünden geçtiği sürece (süt
    /// alerjisi için güvenlidir) alternatif olarak kalmalı.
    @Test func bitkiselSutAdayiKategoriEsdegerligiIleGecer() async throws {
        let repository = MockProductRepository()
        repository.textResults["süt"] = [
            makeProduct(
                barcode: "almond-milk-1",
                name: "Badem Sütü",
                ingredientsText: "su, badem",
                categories: ["en:plant-milks", "en:milk-substitutes"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.map(\.barcode) == ["almond-milk-1"])
    }

    /// Güvenlik testi: aynı bitkisel süt adayı, profilde sert kabuklu (nuts) alerjisi olan
    /// bir kullanıcı için ELENMELİ — "Badem Sütü" badem (nuts) içerir, kategori eşdeğerliği
    /// güvenlik kontrolünü ASLA yumuşatmaz, `CheckProductUseCase` hâlâ son sözü söyler.
    @Test func bitkiselSutAdayiSertKabukluAlerjisindeElenir() async throws {
        let repository = MockProductRepository()
        repository.textResults["süt"] = [
            makeProduct(
                barcode: "almond-milk-1",
                name: "Badem Sütü",
                ingredientsText: "su, badem",
                categories: ["en:plant-milks", "en:milk-substitutes"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.nuts], customTerms: [])

        #expect(result.isEmpty)
    }

    /// Kategori aramasında da bitkisel süt doğrudan denenir (metin aramasını beklemeden):
    /// orijinal "en:milks" içeriyorsa "en:plant-milks" de kategori listesine eklenir.
    @Test func kategoriAramasindaBitkiselSutDeDenenir() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:plant-milks"] = [
            makeProduct(
                barcode: "almond-milk-1",
                name: "Badem Sütü",
                ingredientsText: "su, badem",
                categories: ["en:plant-milks"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(repository.requestedCategories.contains("en:plant-milks"))
        #expect(result.map(\.barcode) == ["almond-milk-1"])
        #expect(repository.requestedTexts.isEmpty)
    }

    /// Eşdeğerlik SADECE "en:milks" için geçerlidir, "en:dairies" tek başına yetmez (ör.
    /// peynir "en:dairies" altındadır ama süt değildir, bitkisel süt ona "alternatif" sayılmaz).
    /// Orijinal "en:milks" içermiyorsa hem kategori aramasına "en:plant-milks" enjekte
    /// edilmez hem de isim aramasındaki filtre bitkisel süt adayını geçirmez.
    @Test func sadeceEnDairiesIcerenOrijinaldeBitkiselSutOnerilmez() async throws {
        let repository = MockProductRepository()
        repository.textResults["peynir"] = [
            makeProduct(
                barcode: "almond-milk-1",
                name: "Badem Sütü",
                ingredientsText: "su, badem",
                categories: ["en:plant-milks", "en:milk-substitutes"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Beyaz Peynir", categories: ["en:dairies", "en:cheeses"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(!repository.requestedCategories.contains("en:plant-milks"))
        #expect(result.isEmpty)
    }

    // MARK: - 6b) Bitkisel süt eşdeğerliğinde ad kontrolü

    /// Bitkisel süt eşdeğerliğinden (en:plant-milks) gelen bir aday, adında "süt"/"içecek"/
    /// "milk"/"drink" geçmiyorsa elenmeli — "Boza" bitkisel süt kategorisinde olsa da adı
    /// süt/içecek çağrışımı yapmıyor.
    @Test func bitkiselSutKategorisindeAdiUygunOlmayanAdayElenir() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:plant-milks"] = [
            makeProduct(barcode: "boza-1", name: "Boza", ingredientsText: "mısır unu, şeker, su", categories: ["en:plant-milks"])
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.isEmpty)
    }

    /// Adında "süt"/"içecek"/"milk"/"drink" geçen bitkisel süt adayları geçmeli.
    @Test func bitkiselSutKategorisindeAdiUygunAdaylarGecer() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:plant-milks"] = [
            makeProduct(barcode: "oat-milk-1", name: "Yulaf Sütü", ingredientsText: "su, yulaf", categories: ["en:plant-milks"]),
            makeProduct(barcode: "oat-drink-tr-1", name: "Yulaf İçeceği", ingredientsText: "su, yulaf", categories: ["en:plant-milks"]),
            makeProduct(barcode: "oat-drink-en-1", name: "Oat Drink", ingredientsText: "water, oat", categories: ["en:plant-milks"])
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(Set(result.map(\.barcode)) == ["oat-milk-1", "oat-drink-tr-1", "oat-drink-en-1"])
    }

    /// Daraltılmış kural: "içecek"/"drink" TEK BAŞINA yetmez, yanında bir bitki kelimesi
    /// (yulaf, badem, soya, pirinç, hindistan cevizi, fındık, oat, almond, soy, rice, coconut)
    /// de geçmeli — "Maltana Ananas Alkolsüz Malt İçecek" bitki kelimesi taşımadığı için elenir.
    @Test func icecekTekBasinaYetmezBitkiKelimesizIcecekAdayiElenir() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:plant-milks"] = [
            makeProduct(barcode: "malt-drink-1", name: "Maltana Ananas Alkolsüz Malt İçecek", ingredientsText: "malt, ananas, su", categories: ["en:plant-milks"])
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(result.isEmpty)
    }

    /// "içecek"/"drink" + bitki kelimesi birlikte geçince geçmeli; "süt"/"milk" ise tek
    /// başına (bitki kelimesi olmadan da) yeterli.
    @Test func icecekArtiBitkiKelimesiVeyaSutTekBasinaGecerliAdaylarGecer() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:plant-milks"] = [
            makeProduct(barcode: "oat-drink-tr-1", name: "Yulaf İçeceği", ingredientsText: "su, yulaf", categories: ["en:plant-milks"]),
            makeProduct(barcode: "oat-drink-en-1", name: "Oat Drink", ingredientsText: "water, oat", categories: ["en:plant-milks"]),
            makeProduct(barcode: "oat-milk-1", name: "Yulaf Sütü", ingredientsText: "su, yulaf", categories: ["en:plant-milks"]),
            makeProduct(barcode: "coconut-milk-powder-1", name: "Hindistan Cevizi Sütü Tozu", ingredientsText: "hindistan cevizi sütü tozu", categories: ["en:plant-milks"])
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.milk], customTerms: [])

        #expect(Set(result.map(\.barcode)) == ["oat-drink-tr-1", "oat-drink-en-1", "oat-milk-1", "coconut-milk-powder-1"])
    }

    /// Yanlış alarm kontrolü: ad kontrolü SADECE bitkisel süt kategorisindeki (en:plant-milks/
    /// en:milk-substitutes) adaylara uygulanır — normal bir süt kategorisi adayı (en:milks)
    /// adında süt/içecek/milk/drink geçmese de etkilenmemeli.
    @Test func normalSutKategorisindekiAdayAdKontrolundenEtkilenmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:milks"] = [
            makeProduct(barcode: "lactose-free-1", name: "Laktozsuz", ingredientsText: "laktozsuz süt", categories: ["en:milks"])
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.gluten], customTerms: [])

        #expect(result.map(\.barcode) == ["lactose-free-1"])
    }

    /// Yanlış alarm kontrolü: isim aramasından gelen aday orijinalle dar bir kategoriyi
    /// ("en:dairies") paylaşıyorsa elenmemeli.
    @Test func metinAramasindanGelenKategoriPaylasanAdayElenmez() async throws {
        let repository = MockProductRepository()
        repository.textResults["süt"] = [
            makeProduct(
                barcode: "lowfat-milk-1",
                name: "Yarım Yağlı Süt",
                ingredientsText: "yarım yağlı süt",
                categories: ["en:dairies", "en:low-fat-milks"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.gluten], customTerms: [])

        #expect(result.map(\.barcode) == ["lowfat-milk-1"])
    }

    /// Kategori aramasından gelen adaylar bu yeni kuraldan ETKİLENMEZ: orijinal ürünün
    /// kategorisiyle zaten eşleşen bir kategoriden geldikleri için ayrıca kategori
    /// karşılaştırmasına gerek yoktur (bkz. `appendSafeAlternatives`'a `nil` verilmesi).
    @Test func kategoriAramasindanGelenAdaylarKategoriKuralindanEtkilenmez() async throws {
        let repository = MockProductRepository()
        repository.categoryResults["en:milks"] = [
            makeProduct(
                barcode: "other-category-1",
                name: "Başka Kategoriden Ürün",
                ingredientsText: "su, şeker",
                categories: ["en:completely-unrelated"]
            )
        ]
        let useCase = FindAlternativesUseCase(productRepository: repository)
        let product = makeProduct(barcode: "original", name: "Tam Yağlı Süt", categories: ["en:dairies", "en:milks"])

        let result = try await useCase.execute(for: product, currentStatus: .unsafe, userAllergens: [.gluten], customTerms: [])

        #expect(result.map(\.barcode) == ["other-category-1"])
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
