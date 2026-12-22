import Testing
@testable import Tolera

struct IngredientAllergenDetectorTests {
    private let detector = IngredientAllergenDetector()

    @Test("buğday unu glüten olarak yakalanır")
    func wheatFlourDetectsGluten() {
        let result = detector.detect(in: "buğday unu, şeker")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.isEmpty)
    }

    @Test("büyük harfli ve Türkçe İ içeren süt ifadeleri yakalanır")
    func uppercaseTurkishTextDetectsMilk() {
        let result = detector.detect(in: "SÜT TOZU, İNEK SÜTÜ")
        #expect(result.contains == [.milk])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"sütlü\" kelimesi süt alerjeni olarak yakalanır")
    func sutluWordDetectsMilk() {
        let result = detector.detect(in: "sütlü çikolata")
        #expect(result.contains == [.milk])
        #expect(result.mayContain.isEmpty)
    }
    
    @Test("\"fındığı\" çekimli hali sert kabuklu yemiş olarak yakalanır")
    func findigiInflectedFormDetectsNuts() {
        let result = detector.detect(in: "fındığı ezilmiş")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("kaymak ve süt birlikte geçtiğinde süt alerjeni döner")
    func kaymakAndMilkDetectMilk() {
        let result = detector.detect(in: "kaymağı alınmış süt")
        #expect(result.contains == [.milk])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"ton balığı\" ifadesi balık alerjeni olarak yakalanır")
    func tunaFishDetectsFish() {
        let result = detector.detect(in: "ton balığı, zeytinyağı")
        #expect(result.contains == [.fish])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"hindistan cevizi\" istisnadır, alerjen sayılmaz")
    func coconutIsException() {
        let result = detector.detect(in: "hindistan cevizi")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"hindistan cevizi sütü\" süt alerjeni sayılmaz")
    func coconutMilkIsNotDairy() {
        let result = detector.detect(in: "hindistan cevizi sütü")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"badem sütü\" süt değil, sert kabuklu yemiş olarak yakalanır")
    func almondMilkDetectsNutsNotMilk() {
        let result = detector.detect(in: "badem sütü")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"maltodekstrin\" gluten alerjeni olarak yanlış yakalanmaz")
    func maltodextrinDoesNotTriggerGluten() {
        let result = detector.detect(in: "maltodekstrin, şeker")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"arpa maltı\" gluten alerjeni olarak yakalanır")
    func barleyMaltDetectsGluten() {
        let result = detector.detect(in: "arpa maltı")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.isEmpty)
    }

    @Test("E220 kodu sülfit alerjeni olarak yakalanır")
    func e220CodeDetectsSulphites() {
        let result = detector.detect(in: "koruyucu (E220)")
        #expect(result.contains == [.sulphites])
        #expect(result.mayContain.isEmpty)
    }

    @Test("alerjen içermeyen bir metinde hiçbir alerjen bulunmaz")
    func plainTextHasNoAllergens() {
        let result = detector.detect(in: "su, şeker, tuz")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("birden fazla alerjen aynı metinde birlikte yakalanır")
    func multipleAllergensDetectedTogether() {
        let result = detector.detect(in: "yumurta, susam, soya lesitini")
        #expect(result.contains == [.eggs, .sesame, .soybeans])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"antep fıstığı\" sert kabuklu yemiştir, yer fıstığı sayılmaz")
    func antepPistachioDetectsNutsNotPeanuts() {
        let result = detector.detect(in: "antep fıstığı içerir")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"antep fıstıklı baklava\" sert kabuklu yemiştir, yer fıstığı sayılmaz")
    func antepPistachioAdjectiveFormDetectsNutsNotPeanuts() {
        let result = detector.detect(in: "antep fıstıklı baklava")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"antepfıstığı\" (boşluksuz yazım) sert kabuklu yemiş olarak yakalanır")
    func antepPistachioWithoutSpaceDetectsNuts() {
        let result = detector.detect(in: "antepfıstığı, şeker")
        #expect(result.contains.contains(.nuts))
    }

    @Test("\"antep fistik\" (Türkçe karakter olmadan) sert kabuklu yemiştir, yer fıstığı sayılmaz")
    func antepPistachioAsciiFoldedDetectsNutsNotPeanuts() {
        let result = detector.detect(in: "antep fistik, seker")
        #expect(result.contains.contains(.nuts))
        #expect(!result.contains.contains(.peanuts))
        #expect(!result.mayContain.contains(.peanuts))
    }

    @Test("\"antep fistikli, yer fıstığı\" → Antep fıstığı silinirken gerçek yer fıstığı silinmez, ikisi birlikte yakalanır")
    func antepPistachioRemovalKeepsRealPeanuts() {
        let result = detector.detect(in: "antep fistikli, yer fıstığı")
        #expect(result.contains.contains(.nuts))
        #expect(result.contains.contains(.peanuts))
    }

    @Test("\"fıstıklı\" (antep öneki olmadan) yer fıstığı olarak yakalanır")
    func bareFistikliDetectsPeanuts() {
        let result = detector.detect(in: "fıstıklı çikolata")
        #expect(result.contains == [.peanuts])
        // "çikolata" burada kaynağı/içeriği belirtilmemiş: süt mayContain sayılır
        // (bkz. unspecifiedChocolateKeyword) — testin asıl amacı olan yer fıstığı/peanuts
        // ayrımını etkilemez.
        #expect(result.mayContain == [.milk])
    }

    // MARK: - Eser miktar (trace) cümle ayrımı

    @Test("tamamı eser miktar uyarısı olan tarçın metninde gerçek içerik boş, eser miktar dolu olmalı")
    func traceOnlyCinnamonTextHasEmptyContentAndFullTrace() {
        let text = "Öğütülmüş Tarçın. Eser miktarda gluten, yumurta, soya, susam, süt ürünleri, kereviz, badem, fıstık içerebilir."
        let result = detector.detect(in: text)
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.gluten, .eggs, .soybeans, .sesame, .milk, .celery, .nuts, .peanuts])
    }

    @Test("\"fındık içerebilir\" eser miktardır, gluten gerçek içeriktir")
    func traceHazelnutDoesNotLeakIntoContent() {
        let text = "buğday unu, şeker. Fındık içerebilir."
        let result = detector.detect(in: text)
        #expect(result.contains == [.gluten])
        #expect(result.mayContain == [.nuts])
    }

    @Test("\"yer fıstığı bulunabilir\" eser miktardır, süt gerçek içeriktir")
    func tracePeanutDoesNotLeakIntoContent() {
        let text = "süt, kakao. Eser miktarda yer fıstığı bulunabilir."
        let result = detector.detect(in: text)
        #expect(result.contains == [.milk])
        #expect(result.mayContain == [.peanuts])
    }

    @Test("İngilizce \"may contain traces of milk\" ifadesi eser miktar sayılır")
    func englishMayContainPhraseDetectsMilkAsTrace() {
        let result = detector.detect(in: "May contain traces of milk.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.milk])
    }

    // MARK: - İngilizce anahtar kelimeler

    @Test("İngilizce tahıl kelimeleri gluten olarak yakalanır")
    func englishGrainKeywordsDetectGluten() {
        let result = detector.detect(in: "Contains wheat, barley, rye and oat.")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.isEmpty)
    }

    @Test("İngilizce sert kabuklu yemiş kelimeleri doğru alerjeni yakalar")
    func englishNutKeywordsDetectNuts() {
        let result = detector.detect(in: "Contains hazelnut, walnut, cashew, pistachio, pecan and macadamia.")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("İngilizce deniz ürünü kelimeleri kabuklu/yumuşakça olarak ayrılır")
    func englishSeafoodKeywordsDetectCrustaceansAndMolluscs() {
        let result = detector.detect(in: "Contains shrimp, crab, mussel and squid.")
        #expect(result.contains == [.crustaceans, .molluscs])
        #expect(result.mayContain.isEmpty)
    }

    @Test("İngilizce diğer alerjen kelimeleri doğru yakalanır")
    func englishMiscKeywordsDetectCorrectAllergens() {
        let result = detector.detect(in: "Contains soy, celery, mustard, sesame, sulphite and lupin.")
        #expect(result.contains == [.soybeans, .celery, .mustard, .sesame, .sulphites, .lupin])
        #expect(result.mayContain.isEmpty)
    }

    @Test("Amerikan yazımı \"sulfite\" de sülfit olarak yakalanır")
    func americanSulfiteSpellingDetectsSulphites() {
        let result = detector.detect(in: "Contains sulfite.")
        #expect(result.contains == [.sulphites])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"eggplant\" ve \"nutmeg\" alerjen olarak yakalanmaz")
    func eggplantAndNutmegAreNotAllergens() {
        let result = detector.detect(in: "Eggplant and nutmeg are not allergens.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("İngilizce \"coconut milk\" süt alerjeni sayılmaz")
    func coconutMilkIsNotDairyInEnglish() {
        let result = detector.detect(in: "Coconut milk.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    // MARK: - "Glutensiz" beyanı ve Türkçe karakter toleransı

    @Test("\"glutensiz yulaf unu\" kalıbında gluten eser miktar olmalı, içerik değil")
    func glutenFreeOatFlourMarksGlutenAsTraceNotContent() {
        let result = detector.detect(in: "glutensiz yulaf unu")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.gluten])
    }

    @Test("\"gluten içermez\" ifadesinde hiçbir alerjen yakalanmamalı")
    func glutenContainsNegationDetectsNothing() {
        let result = detector.detect(in: "gluten içermez")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("Türkçe karakter toleransı: \"findik, sut tozu\" sert kabuklu yemiş ve süt olarak yakalanmalı")
    func asciiFoldedTurkishCharactersStillMatchNutsAndMilk() {
        let result = detector.detect(in: "findik, sut tozu")
        #expect(result.contains == [.nuts, .milk])
        #expect(result.mayContain.isEmpty)
    }

    @Test("Türkçe karakter toleransı: \"bugday unu\" gluten olarak yakalanmalı")
    func asciiFoldedBugdayStillMatchesGluten() {
        let result = detector.detect(in: "bugday unu")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.isEmpty)
    }

    @Test("Türkçe karakter toleransı alakasız kelimelerde yanlış pozitif oluşturmaz")
    func asciiFoldedToleranceDoesNotIntroduceFalsePositives() {
        let result = detector.detect(in: "su, seker, tuz, nisasta")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    // MARK: - "glutensiz" ve "gluten içermez" kapsamı

    @Test("\"glutensiz\" kuralı sadece hemen ardından gelen tahıla uygulanır, diğer gluten kaynakları içerik kalır")
    func glutenFreeRuleOnlyAppliesToImmediatelyFollowingGrain() {
        let result = detector.detect(in: "buğday unu, şeker, glutensiz yulaf")
        #expect(result.contains == [.gluten])
    }

    @Test("\"gluten içermez\" sadece kendisini etkiler, metindeki başka gluten kaynağı içerik kalır")
    func glutenNegationOnlyAffectsItselfNotOtherSources() {
        let result = detector.detect(in: "buğday unu, şeker. gluten içermez.")
        #expect(result.contains == [.gluten])
    }

    @Test("Aynı cümlede olsalar bile \"gluten içermez\" diğer gluten kaynağını etkilemez")
    func glutenNegationInSameSentenceStillKeepsOtherSource() {
        let result = detector.detect(in: "buğday unu içerir, gluten içermez")
        #expect(result.contains == [.gluten])
    }

    @Test("Gerçek gluten kaynağı yoksa \"gluten içermez\" hiçbir şey yakalamaz")
    func glutenNegationWithNoRealSourceDetectsNothing() {
        let result = detector.detect(in: "pirinç, mısır. gluten içermez.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    // MARK: - Noktasız eser miktar cümleleri

    @Test("Alerjen olmayan içerik (şeker) varsa belirsizdir, hepsi contains sayılır")
    func ambiguousTraceSentenceWithFillerIngredientIsAllContains() {
        let result = detector.detect(in: "şeker, buğday unu, fındık içerebilir")
        #expect(result.contains == [.gluten, .nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"eser miktarda\" başlangıç ifadesinden önceki contains, sonraki mayContain")
    func leadingTraceMarkerSplitsBeforeAndAfter() {
        let result = detector.detect(in: "şeker, buğday unu. eser miktarda fındık içerebilir")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain == [.nuts])
    }

    @Test("Beyaz listede olmayan bir kelime (kakao) varsa belirsizdir, hepsi contains sayılır")
    func unknownWordOutsideWhitelistMakesSentenceAmbiguous() {
        let result = detector.detect(in: "kakao, fındık içerebilir")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("Sadece alerjenler ve izinli bağlaç kelimeleri varsa hepsi mayContain sayılır")
    func onlyAllergensAndAllowedConnectorWordsIsAllMayContain() {
        let result = detector.detect(in: "Bu ürün fındık, süt ve soya içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.nuts, .milk, .soybeans])
    }

    @Test("Parça sadece alerjenlerden oluşuyorsa hepsi mayContain sayılır")
    func partConsistingOnlyOfAllergensIsAllMayContain() {
        let result = detector.detect(in: "fındık ve süt içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.nuts, .milk])
    }

    // MARK: - Sık görülen etiket ifadeleri

    @Test("\"Süt ürünleri içerebilir.\" → mayContain [milk]")
    func dairyProductsPhraseDetectsMilkAsTrace() {
        let result = detector.detect(in: "Süt ürünleri içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.milk])
    }

    @Test("\"Yer fıstığı içerebilir.\" → mayContain [peanuts]")
    func peanutPhraseDetectsPeanutsAsTrace() {
        let result = detector.detect(in: "Yer fıstığı içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.peanuts])
    }

    @Test("\"Sert kabuklu meyve içerebilir.\" → mayContain [nuts]")
    func hardShelledFruitPhraseDetectsNutsAsTrace() {
        let result = detector.detect(in: "Sert kabuklu meyve içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.nuts])
    }

    @Test("\"Sert kabuklu meyveler ve susam içerebilir.\" → mayContain [nuts, sesame]")
    func hardShelledFruitsAndSesamePhraseDetectsBothAsTrace() {
        let result = detector.detect(in: "Sert kabuklu meyveler ve susam içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.nuts, .sesame])
    }

    @Test("\"Kabuklu yemişler içerebilir.\" → mayContain [nuts]")
    func shelledNutsPhraseDetectsNutsAsTrace() {
        let result = detector.detect(in: "Kabuklu yemişler içerebilir.")
        #expect(result.contains.isEmpty)
        #expect(result.mayContain == [.nuts])
    }

    @Test("\"Sert kabuklu meyveler\" içerik listesinde geçerse contains [nuts] olur")
    func hardShelledFruitsInContentListIsContains() {
        let result = detector.detect(in: "Sert kabuklu meyveler, şeker, tuz.")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    // MARK: - Bileşik yiyecekler

    @Test("Un bazlı bileşik yiyecekler gluten olarak yakalanır (makarna, şehriye, erişte, yufka)")
    func pastaAndDoughCompoundFoodsDetectGluten() {
        let result = detector.detect(in: "makarna, şehriye, erişte, yufka")
        #expect(result.contains == [.gluten])
    }

    @Test("Fırın ürünleri gluten olarak yakalanır (ekmek, bisküvi, kraker, simit, kek, kadayıf)")
    func bakeryCompoundFoodsDetectGluten() {
        // "simit" artık hem gluten hem susam kaynağı sayıldığından (bkz. simitDetectsBothGlutenAndSesame),
        // bu metin için contains artık [.gluten, .sesame] olur.
        let result = detector.detect(in: "ekmek, bisküvi, kraker, simit, kek, kadayıf")
        #expect(result.contains == [.gluten, .sesame])
    }

    @Test("\"mayonez\" yumurta alerjeni olarak yakalanır")
    func mayonnaiseDetectsEggs() {
        let result = detector.detect(in: "mayonez")
        #expect(result.contains == [.eggs])
    }

    @Test("\"ekmek mayası\" (maya) gluten olarak yanlış yakalanmaz")
    func breadYeastDoesNotFalselyTriggerGluten() {
        let result = detector.detect(in: "ekmek mayası, su, tuz")
        #expect(result.contains.isEmpty)
    }

    @Test("\"kekik\" (baharat) \"kek\" kelimesinden gluten olarak yanlış yakalanmaz")
    func thymeDoesNotFalselyTriggerGlutenFromKek() {
        let result = detector.detect(in: "kekik, tuz, zeytinyağı")
        #expect(result.contains.isEmpty)
    }

    // MARK: - Yabancı dil tespiti

    @Test("Arapça metin anlaşılamadı olarak işaretlenir")
    func arabicTextIsMarkedAsUnrecognizedLanguage() {
        let result = detector.detect(in: "يحتوي هذا المنتج على القمح والحليب والبيض")
        #expect(result.isUnrecognizedLanguage)
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("Rusça metin anlaşılamadı olarak işaretlenir")
    func russianTextIsMarkedAsUnrecognizedLanguage() {
        let result = detector.detect(in: "Этот продукт содержит пшеницу, молоко и яйца")
        #expect(result.isUnrecognizedLanguage)
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    @Test("Kiril alfabesiyle kısa metin de (uzunluktan bağımsız) anlaşılamadı sayılır")
    func cyrillicShortTextIsUnrecognizedRegardlessOfLength() {
        let result = detector.detect(in: "Мука, сахар")
        #expect(result.isUnrecognizedLanguage)
    }

    @Test("Latin alfabeli ama bilinen kelime içermeyen kısa yabancı metin anlaşılamadı sayılır")
    func shortLatinTextWithNoKnownWordIsUnrecognized() {
        let result = detector.detect(in: "Weizenmehl, Zucker")
        #expect(result.isUnrecognizedLanguage)
    }

    @Test("\"mayonez\" kısa olsa da bilinen bir alerjen kelimesi, anlaşılamadı sayılmaz")
    func shortTextWithKnownAllergenWordIsNotUnrecognized() {
        let result = detector.detect(in: "mayonez")
        #expect(!result.isUnrecognizedLanguage)
        #expect(result.contains == [.eggs])
    }

    @Test("\"su\" kısa olsa da bilinen yaygın bir kelime, anlaşılamadı sayılmaz")
    func shortTextWithKnownGenericWordIsNotUnrecognized() {
        let result = detector.detect(in: "su")
        #expect(!result.isUnrecognizedLanguage)
        #expect(result.contains.isEmpty)
        #expect(result.mayContain.isEmpty)
    }

    // MARK: - Dil kontrolü sadece "safe"i engeller, alerjen bulunduğunda devreye girmez

    /// Gerçek cihaz hatası: marka adı ağırlıklı, 20+ karakterlik bir OCR metninde
    /// NLLanguageRecognizer metni Türkçe/İngilizce olarak tanımayabiliyor ("BİRŞAH"
    /// gibi marka kelimesi yüzünden), ama metinde "yoğurt" (süt) geçiyor. Alerjen
    /// araması dil kontrolünden ÖNCE yapılmalı ki bu durumda yanlışlıkla "unknown"
    /// dönülmesin.
    @Test("Marka adı ağırlıklı kısa OCR metninde \"yoğurt\" geçerse dil kontrolü sonucu ezmez")
    func brandHeavyOcrTextWithMilkKeywordIsNotUnrecognized() {
        let result = detector.detect(in: "BİRŞAH YOĞURT TAM YAĞLI 500 G")
        #expect(!result.isUnrecognizedLanguage)
        #expect(result.contains == [.milk])
    }

    @Test("Türkçe karakter eksik \"yogurt\" da aynı şekilde dil kontrolünden önce bulunur")
    func brandHeavyOcrTextWithAsciiMilkKeywordIsNotUnrecognized() {
        let result = detector.detect(in: "BIRSAH YOGURT 500G")
        #expect(!result.isUnrecognizedLanguage)
        #expect(result.contains == [.milk])
    }

    @Test("Hiç alerjen kelimesi eşleşmeyen Kiril metin anlaşılamadı kalır")
    func cyrillicTextWithNoAllergenMatchStillUnrecognized() {
        let result = detector.detect(in: "Мука, сахар, молоко")
        #expect(result.isUnrecognizedLanguage)
        #expect(result.contains.isEmpty)
    }

    // MARK: - "Neden?" (tetikleyen ifade)

    @Test("gluten alerjeni için tetikleyen ifade (virgülle ayrılmış öğe) döner")
    func glutenReasonReturnsTriggeringCommaItem() {
        let result = detector.detect(in: "buğday unu, şeker")
        #expect(result.reasons[.gluten] == "buğday unu")
    }

    @Test("eser miktar alerjeni için tetikleyen ifade döner")
    func traceAllergenReasonReturnsTriggeringPhrase() {
        let result = detector.detect(in: "eser miktarda fındık içerebilir")
        #expect(result.reasons[.nuts] == "fındık içerebilir")
    }

    @Test("\"glutensiz yulaf\" çapraz bulaşma uyarısının tetikleyen ifadesi kendisidir")
    func glutenFreeCrossContaminationReasonIsThePhraseItself() {
        let result = detector.detect(in: "glutensiz yulaf unu")
        #expect(result.reasons[.gluten] == "glutensiz yulaf")
    }

    // MARK: - Yeni süt ürünü kelimeleri (OFF verisinde süt bulunamayan ama alerjenle ilgili kelimeler)

    @Test("Türkçe süt ürünü isimleri (kefir, ayran, kaşar, lor, çökelek, labne) süt alerjeni olarak yakalanır")
    func turkishDairyProductNamesDetectMilk() {
        #expect(detector.detect(in: "kefir").contains == [.milk])
        #expect(detector.detect(in: "ayran").contains == [.milk])
        #expect(detector.detect(in: "kaşar peyniri tozu").contains == [.milk])
        #expect(detector.detect(in: "lor peyniri").contains == [.milk])
        #expect(detector.detect(in: "çökelek").contains == [.milk])
        #expect(detector.detect(in: "labne").contains == [.milk])
    }

    @Test("İngilizce süt ürünü kelimeleri (cream, butter, cheese, lactose, yoghurt, casein) süt alerjeni olarak yakalanır")
    func englishDairyWordsDetectMilk() {
        #expect(detector.detect(in: "whipping cream").contains == [.milk])
        #expect(detector.detect(in: "salted butter").contains == [.milk])
        #expect(detector.detect(in: "cheddar cheese").contains == [.milk])
        #expect(detector.detect(in: "lactose").contains == [.milk])
        #expect(detector.detect(in: "plain yoghurt").contains == [.milk])
        #expect(detector.detect(in: "casein").contains == [.milk])
    }

    @Test("\"brazil nut\" sert kabuklu yemiş olarak yakalanır")
    func brazilNutDetectsNuts() {
        #expect(detector.detect(in: "brazil nuts").contains == [.nuts])
    }

    @Test("\"semolina\" (irmik) gluten olarak yakalanır")
    func semolinaDetectsGluten() {
        #expect(detector.detect(in: "semolina, su").contains == [.gluten])
    }

    @Test("Türkçe balık türü isimleri (alabalık, sardalya, uskumru, levrek, çipura, palamut) balık alerjeni olarak yakalanır")
    func turkishFishSpeciesDetectFish() {
        #expect(detector.detect(in: "alabalık fileto").contains == [.fish])
        #expect(detector.detect(in: "sardalya").contains == [.fish])
        #expect(detector.detect(in: "uskumru").contains == [.fish])
        #expect(detector.detect(in: "levrek").contains == [.fish])
        #expect(detector.detect(in: "çipura").contains == [.fish])
        #expect(detector.detect(in: "palamut").contains == [.fish])
    }

    @Test("\"alabalık\" kelimesi, \"balık\" kelime ortasında geçtiği için ayrı bir anahtar kelime olarak yakalanmalı")
    func alabalikIsMatchedAsItsOwnKeywordNotViaBalik() {
        // "balık" kelime başı eşleşmesiyle aranır; "alabalık" içinde "balık" kelime BAŞINDA
        // değil ortada geçtiği için önceden hiç yakalanmıyordu — bu test o boşluğu kapatır.
        #expect(detector.detect(in: "alabalık").contains == [.fish])
    }

    @Test("İngilizce balık isimleri (salmon, tuna, anchovy, cod) balık alerjeni olarak yakalanır")
    func englishFishNamesDetectFish() {
        #expect(detector.detect(in: "salmon fillet").contains == [.fish])
        #expect(detector.detect(in: "tuna, su").contains == [.fish])
        #expect(detector.detect(in: "anchovy paste").contains == [.fish])
        #expect(detector.detect(in: "cod liver oil").contains == [.fish])
    }

    @Test("\"kükürt dioksit\", \"sulphur dioxide\", \"sulfur dioxide\" sülfit alerjeni olarak yakalanır")
    func sulphurDioxideVariantsDetectSulphites() {
        #expect(detector.detect(in: "kükürt dioksit").contains == [.sulphites])
        #expect(detector.detect(in: "sulphur dioxide").contains == [.sulphites])
        #expect(detector.detect(in: "sulfur dioxide").contains == [.sulphites])
    }

    @Test("\"termiye\" acı bakla (lupin) alerjeni olarak yakalanır")
    func termiyeDetectsLupin() {
        #expect(detector.detect(in: "termiye").contains == [.lupin])
    }

    @Test("\"lizozim\", \"lysozyme\", \"mayonnaise\" yumurta alerjeni olarak yakalanır")
    func eggRelatedWordsDetectEggs() {
        #expect(detector.detect(in: "lizozim").contains == [.eggs])
        #expect(detector.detect(in: "lysozyme").contains == [.eggs])
        #expect(detector.detect(in: "mayonnaise").contains == [.eggs])
    }

    @Test("\"simit\" hem gluten hem susam alerjeni olarak yakalanır")
    func simitDetectsBothGlutenAndSesame() {
        let result = detector.detect(in: "simit")
        #expect(result.contains.isSuperset(of: [.gluten, .sesame]))
    }

    // MARK: - İstisnalar: süt ürünü OLMAYAN "butter"/"cream" bileşikleri

    @Test("\"cocoa butter\" ve \"shea butter\" süt alerjeni sayılmaz")
    func cocoaAndSheaButterAreNotDairy() {
        #expect(detector.detect(in: "cocoa butter").contains.isEmpty)
        #expect(detector.detect(in: "shea butter").contains.isEmpty)
    }

    @Test("\"peanut butter\" süt alerjeni sayılmaz, yer fıstığı alerjeni olarak yakalanır")
    func peanutButterIsPeanutsNotMilk() {
        let result = detector.detect(in: "peanut butter")
        #expect(result.contains == [.peanuts])
        #expect(!result.contains.contains(.milk))
    }

    @Test("\"cream of tartar\" süt alerjeni sayılmaz")
    func creamOfTartarIsNotDairy() {
        #expect(detector.detect(in: "cream of tartar").contains.isEmpty)
    }

    @Test("\"lor\" kelime başı eşleşmesi \"klorür\" kelimesinin içinde tetiklenmez")
    func lorDoesNotFalsePositiveInsideChloride() {
        #expect(detector.detect(in: "kalsiyum klorür").contains.isEmpty)
    }

    // MARK: - Eksik türev terimleri

    @Test("\"tahin helvası\" susam alerjeni olarak yakalanır")
    func tahiniHalvaDetectsSesame() {
        let result = detector.detect(in: "tahin helvası")
        #expect(result.contains == [.sesame])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"humus\" susam alerjeni olarak yakalanır")
    func humusDetectsSesame() {
        let result = detector.detect(in: "humus")
        #expect(result.contains == [.sesame])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"ruşeym\" tek başına (buğday/un gibi başka bir gluten kelimesi olmadan) gluten alerjeni olarak yakalanır")
    func wheatGermAloneDetectsGluten() {
        let result = detector.detect(in: "ruşeym, şeker")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"pralin\" ve \"marzipan\" sert kabuklu yemiş alerjeni olarak yakalanır")
    func pralineAndMarzipanDetectNuts() {
        #expect(detector.detect(in: "pralin").contains == [.nuts])
        #expect(detector.detect(in: "marzipan").contains == [.nuts])
    }

    // MARK: - Kaynağı belirsiz "lesitin": soya için eser miktar, asla içerik

    @Test("Kaynaksız \"lesitin\" soya için eser miktar (mayContain) sayılır, içerik (contains) sayılmaz")
    func unspecifiedLecithinIsSoyTraceNotContains() {
        let result = detector.detect(in: "lesitin, şeker")
        #expect(!result.contains.contains(.soybeans))
        #expect(result.mayContain.contains(.soybeans))
    }

    @Test("\"ayçiçek lesitini\"/\"ayçiçeği lesitini\" soya alerjeni üretmez")
    func sunflowerLecithinDoesNotProduceSoy() {
        let first = detector.detect(in: "ayçiçek lesitini")
        #expect(!first.contains.contains(.soybeans))
        #expect(!first.mayContain.contains(.soybeans))

        let second = detector.detect(in: "ayçiçeği lesitini")
        #expect(!second.contains.contains(.soybeans))
        #expect(!second.mayContain.contains(.soybeans))
    }

    @Test("\"soya lesitini\" hâlâ soya alerjeni için içerik (contains) sayılır")
    func soyLecithinStillContainsSoy() {
        let result = detector.detect(in: "soya lesitini")
        #expect(result.contains.contains(.soybeans))
        #expect(!result.mayContain.contains(.soybeans))
    }

    @Test("\"E322\" ve \"E 322\" kaynaksız lesitin gibi işlenir: soya için eser miktar (mayContain), içerik (contains) değil")
    func e322CodeIsTreatedAsUnspecifiedLecithin() {
        let withoutSpace = detector.detect(in: "E322, şeker")
        #expect(!withoutSpace.contains.contains(.soybeans))
        #expect(withoutSpace.mayContain.contains(.soybeans))

        let withSpace = detector.detect(in: "E 322, şeker")
        #expect(!withSpace.contains.contains(.soybeans))
        #expect(withSpace.mayContain.contains(.soybeans))
    }

    @Test("\"lesitin (ayçiçeği)\", \"lesitin (ayçiçek)\" ve \"E322 (ayçiçek)\" ayçiçeği kaynaklı sayılır, soya üretmez")
    func parenthesizedSunflowerSourceDoesNotProduceSoy() {
        for text in ["lesitin (ayçiçeği)", "lesitin (ayçiçek)", "E322 (ayçiçek)"] {
            let result = detector.detect(in: text)
            #expect(!result.contains.contains(.soybeans), "\(text) içerik üretmemeli")
            #expect(!result.mayContain.contains(.soybeans), "\(text) eser miktar da üretmemeli")
        }
    }

    @Test("\"Soya lesitini (E322)\" hâlâ soya alerjeni için içerik (contains) sayılır")
    func soyLecithinWithE322CodeStillContainsSoy() {
        let result = detector.detect(in: "Soya lesitini (E322)")
        #expect(result.contains.contains(.soybeans))
        #expect(!result.mayContain.contains(.soybeans))
    }

    // MARK: - "Laktozsuz" kelimesinin KENDİSİ alarm vermesin

    @Test("\"laktozsuz süt\" → süt içerir kalmalı")
    func lactoseFreeMilkStillContainsMilk() {
        let result = detector.detect(in: "laktozsuz süt")
        #expect(result.contains.contains(.milk))
        #expect(!result.mayContain.contains(.milk))
    }

    @Test("\"laktozsuz, peynir altı suyu tozu\" → süt içerir kalmalı")
    func lactoseFreeWheyPowderStillContainsMilk() {
        let result = detector.detect(in: "laktozsuz, peynir altı suyu tozu")
        #expect(result.contains.contains(.milk))
        #expect(!result.mayContain.contains(.milk))
    }

    // MARK: - Balık / kabuklu deniz ürünü / sert kabuklu yemiş ayrımı
    // OFF verisiyle yapılan karşılaştırmada (tolera-ml/baseline.py) sözlüğün kaçırdığı
    // "orkinos" ve "kabuklular" terimleri bulundu. "kabuklu" kökü hem kabuklu deniz
    // ürünlerinde hem sert kabuklu yemişlerde geçtiği için iki alerjenin birbirine
    // karışmadığı da burada sabitlenir.

    @Test("\"orkinos\" (ton balığı) balık alerjeni olarak yakalanır")
    func orkinosDetectsFish() {
        let result = detector.detect(in: "orkinos, ayçiçek yağı, tuz")
        #expect(result.contains == [.fish])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"kabuklular\" kabuklu deniz ürünü alerjeni olarak yakalanır")
    func kabuklularDetectsCrustaceans() {
        let result = detector.detect(in: "surimi, pirinç, kabuklular, tuz")
        #expect(result.contains.contains(.crustaceans))
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    @Test("\"kabuklu yemiş içerir\" sert kabuklu yemiştir, kabuklu deniz ürünü sayılmaz")
    func kabukluYemisIsNutsNotCrustaceans() {
        let result = detector.detect(in: "kabuklu yemiş içerir")
        #expect(result.contains.contains(.nuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"sert kabuklular içerebilir\" → mayContain [nuts], kabuklu deniz ürünü sayılmaz")
    func sertKabuklularIsTraceNutsNotCrustaceans() {
        let result = detector.detect(in: "sert kabuklular içerebilir")
        #expect(result.mayContain.contains(.nuts))
        #expect(!result.contains.contains(.nuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    // MARK: - Tek başına "kabuklu" ve "yumuşakça(lar)" (market etiketi: "balık, kabuklu,
    // yumuşakçalar içerebilir" gibi tür belirtilmeden geçen genel ifadeler)

    @Test("\"Eser miktarda balık, kabuklu, yumuşakçalar içerebilir.\" → balık, kabuklu deniz, yumuşakça mayContain")
    func traceFishCrustaceansMolluscsListIsDetected() {
        let result = detector.detect(in: "Eser miktarda balık, kabuklu, yumuşakçalar içerebilir.")
        #expect(result.mayContain == [.fish, .crustaceans, .molluscs])
        #expect(result.contains.isEmpty)
    }

    @Test("\"Kabuklu deniz ürünleri içerebilir.\" → kabuklu deniz mayContain")
    func traceKabukluDenizUrunleriIsDetectedAsCrustaceans() {
        let result = detector.detect(in: "Kabuklu deniz ürünleri içerebilir.")
        #expect(result.mayContain.contains(.crustaceans))
        #expect(!result.contains.contains(.crustaceans))
    }

    @Test("\"Kabuklu fındık, şeker\" sert kabuklu yemiştir, kabuklu deniz ürünü sayılmaz")
    func kabukluFindikIsNutsNotCrustaceans() {
        let result = detector.detect(in: "Kabuklu fındık, şeker")
        #expect(result.contains.contains(.nuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"kabuklu antep fıstığı\" sert kabuklu yemiştir, kabuklu deniz ürünü sayılmaz")
    func kabukluAntepFistigiIsNutsNotCrustaceans() {
        let result = detector.detect(in: "kabuklu antep fıstığı")
        #expect(result.contains.contains(.nuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"yumusakcalar icerebilir\" (Türkçe karaktersiz) yumuşakça mayContain")
    func yumusakcalarAsciiIsDetectedAsMolluscsTrace() {
        let result = detector.detect(in: "yumusakcalar icerebilir")
        #expect(result.mayContain.contains(.molluscs))
        #expect(!result.contains.contains(.molluscs))
    }

    @Test("\"kabuklu susamdan tahin\" susam yakalanır, kabuklu deniz ürünü sayılmaz")
    func kabukluSusamdanTahinIsSesameNotCrustaceans() {
        let result = detector.detect(in: "kabuklu susamdan tahin")
        #expect(result.contains.contains(.sesame))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"iz miktarda kabuklu kuruyemiş, susam\" kabuklu deniz ürünü sayılmaz; sert kabuklu artık eser miktar sayılır, susam tespiti değişmez")
    func kabukluKuruyemisIsNotCrustaceansAndDoesNotAffectOtherAllergens() {
        let result = detector.detect(in: "iz miktarda kabuklu kuruyemiş, susam")
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
        #expect(!result.contains.contains(.nuts))
        #expect(result.mayContain.contains(.nuts))
        #expect(result.contains.contains(.sesame))
    }

    @Test("\"sert kabuklu meyveler ve yer kabuklu meyveler içerebilir\" sert kabuklu yemiştir (\"yer\" belirsizliği yüzünden contains sayılır), kabuklu deniz ürünü sayılmaz")
    func sertKabukluAndYerKabukluMeyvelerIsNutsNotCrustaceans() {
        // "yer" kelimesi bağlaç/kategori kelimesi listelerinde yok; bu ayrı belirsizlik
        // kontrolü (hasUnaccountedWord) yüzünden tüm cümle temkinli ilkeyle contains sayılıyor
        // (mayContain değil) — crustaceanOnlyExceptions'ı etkilemez, davranış bilerek değiştirilmedi.
        let result = detector.detect(in: "sert kabuklu meyveler ve yer kabuklu meyveler içerebilir")
        #expect(result.contains.contains(.nuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"balık, kabuklu, yumuşakçalar içerebilir\" → kabuklu deniz mayContain (önceki düzeltme bozulmamalı)")
    func balikKabukluYumusakcalarRegressionStillDetectsCrustaceans() {
        let result = detector.detect(in: "balık, kabuklu, yumuşakçalar içerebilir")
        #expect(result.mayContain.contains(.crustaceans))
        #expect(!result.contains.contains(.crustaceans))
    }

    // MARK: - Tesis/hat çapraz bulaşma ifadeleri (detect(in:) — OFF yolu)

    @Test("\"Buğday unu, süt tozu. Fındık işlenen tesiste üretilmiştir.\" → gluten ve süt contains, fındık mayContain")
    func facilityTraceOnlyAffectsItsOwnPart() {
        let result = detector.detect(in: "Buğday unu, süt tozu. Fındık işlenen tesiste üretilmiştir.")
        #expect(result.contains == [.gluten, .milk])
        #expect(result.mayContain == [.nuts])
    }

    @Test("\"Süt tozu. Aynı hatta süt ve fındık işlenmektedir.\" → süt contains kazanır, fındık mayContain")
    func facilityTraceContainsWinsOverSameAllergenElsewhere() {
        let result = detector.detect(in: "Süt tozu. Aynı hatta süt ve fındık işlenmektedir.")
        #expect(result.contains == [.milk])
        #expect(result.mayContain == [.nuts])
    }

    @Test("Hat/tesis ifadesi olmayan \"Fındık, kakao.\" → contains (eski davranış korunur)")
    func noFacilityTracePhraseKeepsOldContainsBehavior() {
        let result = detector.detect(in: "Fındık, kakao.")
        #expect(result.contains == [.nuts])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"Şeker, süt tozu, kakao, fındık işlenen tesiste üretilmiştir\" → süt contains, fındık mayContain (facility kuralı sadece kendi virgüllü bölümünü etkiler)")
    func facilityTraceOnlyAppliesToItsOwnCommaClause() {
        let result = detector.detect(in: "Şeker, süt tozu, kakao, fındık işlenen tesiste üretilmiştir")
        #expect(result.contains == [.milk])
        #expect(result.mayContain == [.nuts])
    }

    @Test("\"Süt içerir ve aynı tesiste fındık işlenmektedir\" → bölümde \"içerir\" geçtiği için facility kuralı uygulanmaz, süt contains kalır")
    func facilityTraceDoesNotApplyWhenClauseAlsoAssertsIcerir() {
        let result = detector.detect(in: "Süt içerir ve aynı tesiste fındık işlenmektedir")
        #expect(result.contains.contains(.milk))
    }

    // MARK: - Kaynağı belirtilmeyen çikolata → süt eser miktar (mayContain)

    @Test("\"Yulaf ezmesi, fıstık ezmesi, badem, damla çikolata\" → içeriği açılmamış çikolata nedeniyle süt mayContain")
    func unspecifiedChocolateWithoutBreakdownIsMilkMayContain() {
        let result = detector.detect(in: "Yulaf ezmesi, fıstık ezmesi, badem, damla çikolata")
        #expect(result.mayContain.contains(.milk))
        #expect(!result.contains.contains(.milk))
    }

    @Test("İçeriği köşeli parantezle açılmış \"Bitter çikolata [şeker, kakao kitlesi, kakao yağı, emülgatör (ayçiçek lesitini)]\" → süt yok")
    func chocolateWithBracketedBreakdownHasNoMilk() {
        let result = detector.detect(in: "Bitter çikolata [şeker, kakao kitlesi, kakao yağı, emülgatör (ayçiçek lesitini)]")
        #expect(!result.contains.contains(.milk))
        #expect(!result.mayContain.contains(.milk))
    }

    @Test("\"Sütlü çikolata, şeker\" → süt contains (contains kazanır, mayContain'e düşmez)")
    func sutluChocolatePhraseKeepsMilkAsContains() {
        let result = detector.detect(in: "Sütlü çikolata, şeker")
        #expect(result.contains == [.milk])
        #expect(result.mayContain.isEmpty)
    }

    @Test("\"Çikolata aroması, şeker\" → aroma gerçek çikolata içeriği değildir, süt yok")
    func chocolateFlavoringDoesNotTriggerMilkTrace() {
        let result = detector.detect(in: "Çikolata aroması, şeker")
        #expect(!result.contains.contains(.milk))
        #expect(!result.mayContain.contains(.milk))
    }

    @Test("\"Bitter çikolata, şeker\" → içeriği açılmamış çikolata nedeniyle süt mayContain")
    func bitterChocolateWithoutBreakdownIsMilkMayContain() {
        let result = detector.detect(in: "Bitter çikolata, şeker")
        #expect(result.mayContain.contains(.milk))
        #expect(!result.contains.contains(.milk))
    }

    // MARK: - "hindistan cevizi" istisnası çekimli hallerde de çalışmalı

    @Test("\"hindistan cevizli\" sert kabuklu yanlış alarmı vermemeli")
    func coconutInflectedLiFormIsNotNuts() {
        let result = detector.detect(in: "hindistan cevizli")
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    @Test("\"hindistan cevizinden\" sert kabuklu yanlış alarmı vermemeli")
    func coconutInflectedAblativeFormIsNotNuts() {
        let result = detector.detect(in: "hindistan cevizinden")
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    @Test("\"hindistan cevizinin\" sert kabuklu yanlış alarmı vermemeli")
    func coconutInflectedGenitiveFormIsNotNuts() {
        let result = detector.detect(in: "hindistan cevizinin")
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    @Test("Büyük harfli \"Hindistan Cevizli\" de sert kabuklu yanlış alarmı vermemeli")
    func coconutInflectedUppercaseFormIsNotNuts() {
        let result = detector.detect(in: "Hindistan Cevizli")
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    @Test("Güvenlik: \"hindistan cevizli, cevizli\" → ayrı duran \"cevizli\" gerçek sert kabuklu uyarısını kaybetmemeli")
    func coconutExceptionDoesNotSwallowSeparateWalnutWord() {
        let result = detector.detect(in: "hindistan cevizli, cevizli")
        #expect(result.contains.contains(.nuts))
    }

    @Test("Güvenlik: \"hindistan cevizli fındıklı\" → ayrı duran \"fındıklı\" gerçek sert kabuklu uyarısını kaybetmemeli")
    func coconutExceptionDoesNotSwallowSeparateHazelnutWord() {
        let result = detector.detect(in: "hindistan cevizli fındıklı")
        #expect(result.contains.contains(.nuts))
    }

    @Test("Güvenlik: tek başına \"cevizli\" sert kabuklu olarak yakalanmaya devam etmeli")
    func bareWalnutWordStillDetectsNuts() {
        let result = detector.detect(in: "cevizli")
        #expect(result.contains == [.nuts])
    }

    @Test("Güvenlik: boşluksuz \"hindistancevizi\" zaten sert kabuklu yakalamıyor (kelime başı eşleşmesi oluşmuyor)")
    func coconutWithoutSpaceIsNotNuts() {
        let result = detector.detect(in: "hindistancevizi")
        #expect(!result.contains.contains(.nuts))
        #expect(!result.mayContain.contains(.nuts))
    }

    // MARK: - "kekik" istisnası çekimli hallerde de çalışmalı

    @Test("\"kekiği\" gluten yanlış alarmı vermemeli")
    func kekikInflectedPossessiveFormIsNotGluten() {
        let result = detector.detect(in: "kekiği")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("\"izmir kekiği\" gluten yanlış alarmı vermemeli")
    func izmirThymeIsNotGluten() {
        let result = detector.detect(in: "izmir kekiği")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("Büyük harfli \"İzmir Kekiği\" de gluten yanlış alarmı vermemeli")
    func izmirThymeUppercaseIsNotGluten() {
        let result = detector.detect(in: "İzmir Kekiği")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("Güvenlik: tek başına \"kek\" gluten olarak yakalanmaya devam etmeli")
    func bareKekWordStillDetectsGluten() {
        let result = detector.detect(in: "kek")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"keki\" gluten olarak yakalanmaya devam etmeli")
    func kekPossessiveFormStillDetectsGluten() {
        let result = detector.detect(in: "keki")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekli\" gluten olarak yakalanmaya devam etmeli")
    func kekliFormStillDetectsGluten() {
        let result = detector.detect(in: "kekli")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekin\" gluten olarak yakalanmaya devam etmeli")
    func kekGenitiveFormStillDetectsGluten() {
        let result = detector.detect(in: "kekin")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekler\" gluten olarak yakalanmaya devam etmeli")
    func kekPluralFormStillDetectsGluten() {
        let result = detector.detect(in: "kekler")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekikli kek\" içindeki ayrı \"kek\" kelimesi gluten uyarısını kaybetmemeli")
    func kekikliFollowedBySeparateKekStillDetectsGluten() {
        let result = detector.detect(in: "kekikli kek")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekiği ve kek\" içindeki ayrı \"kek\" kelimesi gluten uyarısını kaybetmemeli")
    func kekikiAndSeparateKekStillDetectsGluten() {
        let result = detector.detect(in: "kekiği ve kek")
        #expect(result.contains.contains(.gluten))
    }

    @Test("Güvenlik: \"kekikli\" zaten gluten yakalamıyor (literal istisna tutuyor)")
    func kekikliIsNotGluten() {
        let result = detector.detect(in: "kekikli")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("Güvenlik: \"kekikten\" zaten gluten yakalamıyor (literal istisna tutuyor)")
    func kekiktenIsNotGluten() {
        let result = detector.detect(in: "kekikten")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    // MARK: - Ondalık virgül/nokta (rakam,rakam) "neden" ifadesini bölmemeli

    @Test("\"% 3,3 yağlı inek sütü\" içindeki ondalık virgül neden ifadesini bölmemeli")
    func decimalCommaDoesNotSplitReason() {
        let result = detector.detect(in: "% 3,3 yağlı inek sütü, su")
        #expect(result.reasons[.milk] == "% 3,3 yağlı inek sütü")
        #expect(result.contains == [.milk])
    }

    @Test("Normal virgüllü liste eskisi gibi bölünmeye devam etmeli")
    func normalCommaListStillSplitsReason() {
        let result = detector.detect(in: "süt, şeker")
        #expect(result.reasons[.milk] == "süt")
    }

    // MARK: - İçeriği belirtilmemiş "kuruyemiş": sert kabuklu VE yer fıstığı için her zaman eser miktar

    @Test("\"...kuruyemiş izleri içerebilir\" sert kabuklu ve yer fıstığı eser miktar sayılır, gluten içerik kalır")
    func unspecifiedNutsTraceWarningAddsNutsAndPeanutsMayContain() {
        let result = detector.detect(in: "buğday unu, şeker, kuruyemiş izleri içerebilir")
        #expect(result.contains == [.gluten])
        #expect(result.mayContain.contains(.nuts))
        #expect(result.mayContain.contains(.peanuts))
    }

    @Test("\"kabuklu kuruyemiş\" sert kabuklu ve yer fıstığı eser miktar sayılır, kabuklu deniz ürünü sayılmaz")
    func bareKabukluKuruyemisAddsNutsAndPeanutsMayContainNotCrustaceans() {
        let result = detector.detect(in: "kabuklu kuruyemiş")
        #expect(result.mayContain.contains(.nuts))
        #expect(result.mayContain.contains(.peanuts))
        #expect(!result.contains.contains(.crustaceans))
        #expect(!result.mayContain.contains(.crustaceans))
    }

    @Test("\"kuruyemiş içerir\" fiile bakılmaksızın sert kabuklu ve yer fıstığı eser miktar sayılır")
    func unspecifiedNutsContainsVerbStillBecomesMayContain() {
        let result = detector.detect(in: "kuruyemiş içerir")
        #expect(result.mayContain.contains(.nuts))
        #expect(result.mayContain.contains(.peanuts))
        #expect(!result.contains.contains(.nuts))
        #expect(!result.contains.contains(.peanuts))
    }

    @Test("\"karışık kuruyemiş (fındık, badem)\" parantezle açılmışsa genel kural devreye girmez; sadece fındık/badem içerik, yer fıstığı yok")
    func parenthesizedNutsBreakdownOnlyCountsListedItems() {
        let result = detector.detect(in: "karışık kuruyemiş (fındık, badem)")
        #expect(result.contains == [.nuts])
        #expect(!result.contains.contains(.peanuts))
        #expect(!result.mayContain.contains(.peanuts))
    }

    @Test("\"kuru yemiş izleri\" (ayrı yazım) de sert kabuklu ve yer fıstığı eser miktar sayılır")
    func spacedKuruYemisVariantAddsNutsAndPeanutsMayContain() {
        let result = detector.detect(in: "kuru yemiş izleri")
        #expect(result.mayContain.contains(.nuts))
        #expect(result.mayContain.contains(.peanuts))
    }

    // MARK: - Kaynağı belirtilmemiş tam kelime "un": gluten için her zaman eser miktar

    @Test("Tam kelime \"un\" gluten eser miktar sayılır, soya içerik etkilenmez")
    func bareFlourWordAddsGlutenMayContain() {
        let result = detector.detect(in: "un, şeker, bitkisel yağ, soya lesitini")
        #expect(result.mayContain.contains(.gluten))
        #expect(!result.contains.contains(.gluten))
        #expect(result.contains.contains(.soybeans))
    }

    @Test("\"buğday unu, un, şeker\" içinde açıkça tespit edilen gluten içerik kalır, eser miktara düşmez")
    func bareFlourWordDoesNotDowngradeExistingGlutenContains() {
        let result = detector.detect(in: "buğday unu, un, şeker")
        #expect(result.contains == [.gluten])
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("\"mısır unu, pirinç unu, şeker\" tam kelime \"un\" içermez, gluten uyarısı hiç olmaz")
    func qualifiedFlourWordsDoNotTriggerFlourRule() {
        let result = detector.detect(in: "mısır unu, pirinç unu, şeker")
        #expect(!result.contains.contains(.gluten))
        #expect(!result.mayContain.contains(.gluten))
    }

    @Test("Büyük harfli \"UN, ŞEKER\" de gluten eser miktar sayılır")
    func uppercaseFlourWordAddsGlutenMayContain() {
        let result = detector.detect(in: "UN, ŞEKER")
        #expect(result.mayContain.contains(.gluten))
    }
}
