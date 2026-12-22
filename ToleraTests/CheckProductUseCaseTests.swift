import Testing
@testable import Tolera

struct CheckProductUseCaseTests {
    private func makeProduct(
        allergens: Set<Allergen> = [],
        traces: Set<Allergen> = [],
        ingredientsText: String? = "su, şeker",
        type: ProductType = .food,
        name: String = "Test Ürünü",
        categories: [String] = []
    ) -> Product {
        Product(
            barcode: "0000000000000",
            name: name,
            brand: "Test Marka",
            imageURL: nil,
            ingredientsText: ingredientsText,
            allergens: allergens,
            traces: traces,
            categories: categories,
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

    // MARK: - Besin değerleri tablosu / ürün adı güvenlik ağı
    // OFF'ta `ingredients_text` alanına gerçek içindekiler yerine yanlışlıkla besin değerleri
    // tablosu girilmiş olabilir ("Mis Süt" barkodu 8682214709393'te gözlemlendi): metin dolu
    // olduğu için mevcut `noIngredientsText` kuralı bunu yakalamaz, ama anahtar kelime taraması
    // hiçbir şey bulamadığı için yanlışlıkla "safe" döner. Bu da (B) ürün adının da taranmasıyla
    // ek bir güvenlik ağıdır.

    /// Gerçek "Mis Süt" (barkod 8682214709393) metni: içindekiler DEĞİL, besin değerleri
    /// tablosu. Süt alerjisi olan biri için bu ASLA safe olmamalı. Ad kasıtlı olarak nötr
    /// seçildi (ad kuralını değil, besin tablosu kuralını tek başına izole etmek için) —
    /// gerçek "Mis Süt" adıyla ikisi birden tetiklenir, bkz. ayrı ad testi aşağıda.
    @Test func besinDegerleriTablosuIcerenMetinSafeDonmez() {
        let product = makeProduct(
            ingredientsText: "ENERJİ VE BESİN ÖĞELERİ Enerji (kJ/kcal) Yağ (g) - Doymuş yağ (g) Karbonhidrat (g) - Şekerler (g) Protein (g) Tuz(g) 100 ml için 246/59 3,1 2,0 4,7 3,0 0,1",
            name: "Ürün X"
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.isNutritionTableOnlyText)
        #expect(result.unconfirmedNameAllergens.isEmpty)
    }

    /// İçindekiler metni "süt" kelimesini hiç geçirmiyor ama ürün adı geçiriyor: içindekiler
    /// eksik/yanlış olabilir, bu yüzden safe yerine unknown dönmeli.
    @Test func urunAdindaKullaniciAlerjeniAmaIcindekilerdeYoksaSafeDonmez() {
        let product = makeProduct(ingredientsText: "Su, şeker, tuz", name: "Tam Yağlı Süt")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(!result.isNutritionTableOnlyText)
        #expect(result.unconfirmedNameAllergens == [.milk])
    }

    /// Yanlış alarm kontrolü: ne ad ne içindekiler süt içeriyor, mısır gevreği normal şekilde
    /// safe kalmalı.
    @Test func misirGevregiSütAlerjisindeSafeKalir() {
        let product = makeProduct(ingredientsText: "mısır, şeker, tuz", name: "Mısır Gevreği")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .safe)
    }

    /// Yanlış alarm kontrolü: "Badem Sütü" adı "süt" kelimesini içerse de bitkisel süt
    /// istisnası (`AllergenKeywords.plantMilks`) hem addaki hem içindekilerdeki taramada
    /// geçerli olmalı; süt alerjisi olan biri için mevcut davranış (safe) korunmalı.
    @Test func bademSütüAdındakiSütKelimesiBitkiselİstisnaİleSafeKalir() {
        let product = makeProduct(ingredientsText: "su, badem", name: "Badem Sütü")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .safe)
    }

    /// Uçtan uca kilit testi: gerçek "Mis Süt" (barkod 8682214709393) durumu — ad HEM "süt"
    /// kelimesini taşıyor HEM içindekiler metni besin tablosu, yani iki yeni kural BİRLİKTE
    /// tetiklenir. Üç ayrı birimin (CheckProductUseCase, IngredientsScanRedirectPolicy,
    /// HistoryFormatting) bu gerçek durumda bir arada doğru davrandığını kilitler: sonuç
    /// unknown'dur, OCR'a yönlendirilmez (fotoğraf OFF'un zaten dolu ama yanlış metnini
    /// düzeltmez), ve iki sebep birlikteyken alt başlıkta besin tablosu cümlesi önceliklidir
    /// (bkz. `HistoryFormatting.unknownReasonText`'teki sıralama).
    @Test func gercekMisSutDurumundaUnknownYonlendirmeYokVeBesinTablosuMesajiOncelikli() {
        let product = makeProduct(
            ingredientsText: "ENERJİ VE BESİN ÖĞELERİ Enerji (kJ/kcal) Yağ (g) - Doymuş yağ (g) Karbonhidrat (g) - Şekerler (g) Protein (g) Tuz(g) 100 ml için 246/59 3,1 2,0 4,7 3,0 0,1",
            name: "Mis Süt"
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.isNutritionTableOnlyText)
        #expect(result.unconfirmedNameAllergens == [.milk])

        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false,
            result: result,
            isProfileEmpty: false
        )
        #expect(!shouldRedirect)

        #expect(HistoryFormatting.unknownReasonText(for: result) == "Bu üründe içindekiler yerine besin tablosu kayıtlı. İçindekileri fotoğrafla.")
    }

    // MARK: - 7) Anlamsız içindekiler metni ve kategori-içindekiler çelişkisi

    /// Gerçek bir barkod/ağırlık damgası metni ("Danette" vakası): zaten mevcut dil kontrolü
    /// (NLLanguageRecognizer bu metni Türkçe tanımıyor) bunu `.unknown` yapıyor — bu test
    /// mevcut davranışı kilitler, yeni kuralın ayrıca tetiklenmesi GEREKMEZ.
    @Test func danetteBarkodDamgasiMetniSafeDonmez() {
        let product = makeProduct(ingredientsText: "900 g e 8696368 27 1491!")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])
        #expect(result.status == .unknown)
    }

    /// "beef" tek kelimesi de zaten mevcut dil kontrolünden (bilinen kelime listesinde değil)
    /// `.unknown` çıkıyor — bu test mevcut davranışı kilitler.
    @Test func beefTekKelimeSafeDonmez() {
        let product = makeProduct(ingredientsText: "beef")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])
        #expect(result.status == .unknown)
    }

    /// Yeni kuralın asıl kanıtı: sadece rakamlardan oluşan, 20+ karakterlik bir metin mevcut
    /// dil kontrolünden GEÇER (NLLanguageRecognizer rakam-only metinde dil tespit edemeyip
    /// "desteklenir" varsayıyor — bkz. ölçüm) ama yeni rakam-oranı kuralıyla yakalanır.
    @Test func sadeceRakamlardanOlusanMetinSafeDonmez() {
        let product = makeProduct(ingredientsText: "12345678901234567890")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])
        #expect(result.status == .unknown)
        #expect(result.isMeaninglessIngredientsText)
    }

    /// Kategori-içindekiler çelişkisi: "en:yogurts" süt ürünü ima eder ama içindekiler
    /// metninde ("su, şeker, nişasta") süt hiç geçmiyor — profilde süt varsa unknown olmalı.
    /// Ad bilerek "yoğurt"/süt kelimesi İÇERMEZ ki ad-çelişkisi kuralıyla karışmasın (bu, ayrı
    /// bir testte — bkz. `gercekHarrasYogurtDurumundaHemAdHemKategoriCelismesiOlusur`).
    @Test func yogurtKategorisindeSütBulunamazsaSafeDonmez() {
        let product = makeProduct(
            ingredientsText: "su, şeker, nişasta",
            name: "Meyveli Tatlı",
            categories: ["en:yogurts"]
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.categoryAllergenConflict == ProductCheckResult.CategoryAllergenConflict(categoryDisplayName: "yoğurt", allergen: .milk))

        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false, result: result, isProfileEmpty: false
        )
        #expect(!shouldRedirect)
        #expect(HistoryFormatting.unknownReasonText(for: result) == "Bu ürün yoğurt olarak kayıtlı ama içindekilerde Süt ve Süt Ürünleri (Laktoz Dahil) bulunamadı. Etiketi kontrol et.")
    }

    /// Kategori-içindekiler çelişkisi SADECE kullanıcının o alerjeni seçtiği durumda geçerli:
    /// profilde sadece gluten varsa (süt değil), "en:yogurts" çelişkisi görmezden gelinir.
    @Test func yogurtKategorisindeProfilSadeceGlutenseEtkilenmez() {
        let product = makeProduct(
            ingredientsText: "su, şeker, nişasta",
            name: "Meyveli Tatlı",
            categories: ["en:yogurts"]
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.status == .safe)
        #expect(result.categoryAllergenConflict == nil)
    }

    /// Gerçek durum: ad "Harras Yoğurt" HEM kategori çelişkisini HEM ad çelişkisini aynı anda
    /// tetikler (ad "yoğurt" kelimesini içerdiği için) — ikisi birlikte true olabilir (mevcut
    /// tasarım, bkz. "Mis Süt" örneği); HistoryFormatting'in sırasına göre ad-çelişkisi mesajı
    /// öncelikli gösterilir. Durum/yönlendirme her iki durumda da aynı (.unknown, yönlendirme yok).
    @Test func gercekHarrasYogurtDurumundaHemAdHemKategoriCelismesiOlusur() {
        let product = makeProduct(
            ingredientsText: "su, şeker, nişasta",
            name: "Harras Yoğurt",
            categories: ["en:yogurts"]
        )
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unknown)
        #expect(result.unconfirmedNameAllergens == [.milk])
        #expect(result.categoryAllergenConflict == ProductCheckResult.CategoryAllergenConflict(categoryDisplayName: "yoğurt", allergen: .milk))

        let shouldRedirect = IngredientsScanRedirectPolicy.shouldRedirectToIngredientsScan(
            isProductNotFound: false, result: result, isProfileEmpty: false
        )
        #expect(!shouldRedirect)
    }

    @Test("\"% 3,3 yağlı inek sütü\" ondalık virgülü unsafe kararını ve allergenReasons'ı etkilemez")
    func decimalCommaDoesNotAffectStatusOrReason() {
        let product = makeProduct(ingredientsText: "% 3,3 yağlı inek sütü, su")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.milk])

        #expect(result.status == .unsafe)
        #expect(result.matchedAllergens == [.milk])
        #expect(result.allergenReasons[.milk] == "% 3,3 yağlı inek sütü")
    }

    @Test("\"...kuruyemiş izleri içerebilir\" yer fıstığı alerjisinde safe dönmez")
    func unspecifiedNutsTraceWarningPreventsSafeForPeanutProfile() {
        let product = makeProduct(ingredientsText: "buğday unu, şeker, kuruyemiş izleri içerebilir")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.peanuts])

        #expect(result.status != .safe)
        #expect(result.matchedTraces.contains(.peanuts))
    }

    @Test("\"un, şeker, bitkisel yağ, soya lesitini\" gluten alerjisinde safe dönmez")
    func bareFlourWordPreventsSafeForGlutenProfile() {
        let product = makeProduct(ingredientsText: "un, şeker, bitkisel yağ, soya lesitini")
        let result = CheckProductUseCase().execute(product: product, userAllergens: [.gluten])

        #expect(result.status != .safe)
        #expect(result.matchedTraces.contains(.gluten))
    }
}
