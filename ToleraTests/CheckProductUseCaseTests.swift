import Testing
@testable import Tolera

struct CheckProductUseCaseTests {
    private func makeProduct(
        allergens: Set<Allergen> = [],
        traces: Set<Allergen> = [],
        ingredientsText: String? = "su, şeker",
        type: ProductType = .food
    ) -> Product {
        Product(
            barcode: "0000000000000",
            name: "Test Ürünü",
            brand: "Test Marka",
            imageURL: nil,
            ingredientsText: ingredientsText,
            allergens: allergens,
            traces: traces,
            categories: [],
            type: type
        )
    }

    @Test func sütAlerjisiVeSütİcerenÜrünUnsafeDöner() {
        let product = makeProduct(allergens: [.milk])
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unsafe)
        #expect(result.matchedAllergens == [.milk])
    }

    @Test func fındıkAlerjisiVeEserMiktarFındıkCautionDöner() {
        let product = makeProduct(traces: [.nuts])
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.nuts])

        #expect(result.status == .caution)
        #expect(result.matchedTraces == [.nuts])
    }

    @Test func aynıAlerjenHemAllergensHemTracesteSadeceMatchedAllergensteOlur() {
        let product = makeProduct(allergens: [.milk], traces: [.milk])
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.matchedAllergens == [.milk])
        #expect(result.matchedTraces.isEmpty)
    }

    @Test func glutenAlerjisiVeSadeceSütİcerenÜrünSafeDöner() {
        let product = makeProduct(allergens: [.milk], ingredientsText: "süt")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.status == .safe)
        #expect(result.matchedAllergens.isEmpty)
        #expect(result.matchedTraces.isEmpty)
    }

    @Test func alerjenBilgisiBosVeIcindekilerNilUnknownDöner() {
        let product = makeProduct(ingredientsText: nil)
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
    }

    @Test func alerjenBilgisiBosVeIcindekilerBosStringUnknownDöner() {
        let product = makeProduct(ingredientsText: "")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
    }

    /// OFF'ta kullanıcının alerjeniyle İLGİSİZ bir etiket (ör. gluten) varken içindekiler
    /// metni hiç yoksa (nil), sonuç safe olmamalı — kullanıcının gerçek alerjeni (süt) için
    /// hiçbir doğrulanabilir veri yok. Sadece "hem OFF etiketi hem metin boşsa unknown"
    /// kuralı bunu kaçırıyordu (OFF etiketi boş DEĞİLDİ, sadece ilgisizdi).
    @Test func offdeIlgisizAlerjenVarIcindekilerNilIseUnknownDoner() {
        let product = makeProduct(allergens: [.gluten], ingredientsText: nil)
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.matchedAllergens.isEmpty)
        #expect(result.matchedTraces.isEmpty)
    }

    /// Aynı senaryo, boş string içindekiler metniyle.
    @Test func offdeIlgisizAlerjenVarIcindekilerBosStringIseUnknownDoner() {
        let product = makeProduct(allergens: [.gluten], ingredientsText: "")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.matchedAllergens.isEmpty)
        #expect(result.matchedTraces.isEmpty)
    }

    @Test func birdenFazlaAlerjenVarsaHepsiMatchedAllergensteOlur() {
        let product = makeProduct(allergens: [.milk, .gluten])
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk, .gluten])

        #expect(result.status == .unsafe)
        #expect(result.matchedAllergens == [.milk, .gluten])
    }

    @Test func icerikMetnindenTespitEdilenAlerjenMatchedAllergensteOlur() {
        let product = makeProduct(ingredientsText: "buğday unu, su")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.status == .unsafe)
        #expect(result.matchedAllergens == [.gluten])
        #expect(result.detectedFromIngredients == [.gluten])
    }

    @Test func offEtiketiVeIcerikTespitiBirlesir() {
        let product = makeProduct(allergens: [.milk], ingredientsText: "buğday unu")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk, .gluten])

        #expect(result.matchedAllergens == [.milk, .gluten])
        #expect(result.detectedFromIngredients == [.gluten])
    }

    @Test func detectedFromIngredientsOffEtiketindekiAlerjeniTekrarIcermez() {
        let product = makeProduct(allergens: [.milk], ingredientsText: "süt, buğday unu")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk, .gluten])

        #expect(result.detectedFromIngredients == [.gluten])
        #expect(result.matchedAllergens == [.milk, .gluten])
    }

    @Test func ozelTerimEslesirseUnsafeDöner() {
        let product = makeProduct(ingredientsText: "çilek aroması, şeker")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [], customTerms: ["çilek"])

        #expect(result.status == .unsafe)
        #expect(result.matchedCustomTerms == ["çilek"])
    }

    @Test func ozelTerimVarAmaIcindekilerBosUnknownDöner() {
        let product = makeProduct(ingredientsText: nil)
        let result = CheckProductUseCase().execute(product: product, userAllergens: [], customTerms: ["çilek"])

        #expect(result.status == .unknown)
        #expect(result.matchedCustomTerms.isEmpty)
    }

    @Test func tarcinUrunuGlutenEserMiktarCautionOlmaliUnsafeOlmamali() {
        let cinnamonText = "Öğütülmüş Tarçın. Eser miktarda gluten, yumurta, soya, susam, süt ürünleri, kereviz, badem, fıstık içerebilir."
        let product = makeProduct(allergens: [.gluten], ingredientsText: cinnamonText)
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.status == .caution)
    }

    @Test func kozmetikUrunUnknownDonerVeAlerjenAnaliziYapilmaz() {
        let product = makeProduct(
            allergens: [.milk],
            traces: [.nuts],
            ingredientsText: "süt, buğday unu",
            type: .cosmetic
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk, .gluten, .nuts])

        #expect(result.status == .unknown)
        #expect(result.matchedAllergens.isEmpty)
        #expect(result.matchedTraces.isEmpty)
        #expect(result.isCosmeticNotSupported)
    }

    @Test func yabanciDilIcindekilerMetniUnknownDoner() {
        let product = makeProduct(
            allergens: [.milk],
            ingredientsText: "Этот продукт содержит пшеницу, молоко и яйца"
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.matchedAllergens.isEmpty)
    }

    @Test func bosProfilSafeDonmezAyriBirBayrakOlur() {
        let product = makeProduct(ingredientsText: "su, şeker")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [], customTerms: [])

        #expect(result.status != .safe)
        #expect(result.isProfileEmpty)
    }

    @Test func metindenGelenAlerjenIcinNedenTetikleyenIfadedir() {
        let product = makeProduct(ingredientsText: "buğday unu, su")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.allergenReasons[.gluten] == "buğday unu")
    }

    @Test func offEtiketindenGelenAlerjenIcinNedenOFFEtiketidir() {
        let product = makeProduct(allergens: [.milk], ingredientsText: "su, şeker")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.allergenReasons[.milk] == "Open Food Facts etiketi")
    }

    /// "Aynı hatta üretilmektedir" bir çapraz bulaşma uyarısıdır, gerçek içerik beyanı değil;
    /// OFF yolunda (sadece `detect(in:)` çalışır, `detectWarningSentences` değil) bu metin
    /// şimdiye kadar hiçbir tetikleyici fiil ("içerebilir"/"bulunabilir") taşımadığı için
    /// yanlışlıkla contains/unsafe sayılıyordu.
    @Test func ayniHattaUretimUyarisiSütIcinCautionDoner() {
        let product = makeProduct(ingredientsText: "Bu ürün süt içeren ürünlerin üretildiği aynı hatta üretilmektedir.")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .caution)
        #expect(result.matchedTraces == [.milk])
        #expect(result.matchedAllergens.isEmpty)
    }

    /// Kaynağı belirtilmeyen "damla çikolata" (içeriği parantezle açılmamış) süt için eser
    /// miktar (mayContain) sayılır — çoğu paketli üründe sütlü çikolatadır ama OFF metni bunu
    /// açmıyorsa kesin değildir, bu yüzden doğrudan içerik (unsafe) değil caution olmalı.
    @Test func kaynagiBelirtilmeyenCikolataSutIcinCautionDoner() {
        let product = makeProduct(ingredientsText: "Yulaf ezmesi, fıstık ezmesi, badem, damla çikolata")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .caution)
        #expect(result.matchedTraces == [.milk])
        #expect(result.matchedAllergens.isEmpty)
    }

    // MARK: - Alerjen şiddeti (strict/sensitive)

    /// Süt "ciddi alerji" (strict) olarak işaretlenmişse, eser miktar (mayContain) bile
    /// güvenli değildir — temkinli ilke bu alerjen için en üst seviyede uygulanır.
    @Test func strictAlerjendeEserMiktarUnsafeDoner() {
        let product = makeProduct(ingredientsText: "fındık, süt içerebilir")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk], strictAllergens: [.milk])

        #expect(result.status == .unsafe)
    }

    /// Süt "hassasiyet" (sensitive, varsayılan — strictAllergens boş) olarak işaretlenmişse
    /// bugünkü davranış değişmez: eser miktar sadece dikkat (caution) sayılır.
    @Test func sensitiveAlerjendeEserMiktarCautionDoner() {
        let product = makeProduct(ingredientsText: "fındık, süt içerebilir")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .caution)
    }
}
