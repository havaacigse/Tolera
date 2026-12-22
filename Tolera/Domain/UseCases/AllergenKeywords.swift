import Foundation

/// `IngredientAllergenDetector`'ın kullandığı tüm anahtar kelime, istisna ve izinli
/// kelime listeleri. Mantıktan ayrı tutulur ki sözlüğü güncellemek (yeni kelime
/// eklemek/çıkarmak) algoritmaya dokunmayı gerektirmesin.
enum AllergenKeywords {
    /// İstisnalar: anahtar kelimelerle yanlışlıkla çakışan ama alerjenle ilgisi olmayan
    /// ifadeler. Eşleşmeden önce metinden tamamen silinir.
    /// - "eggplant" → "egg" (yumurta) ile, "nutmeg" → gelecekte eklenebilecek "nut" ile çakışabilir.
    /// - "coconut" → "coconut milk" normalize edildikten sonra (ks. plantMilks) geriye kalan tek kelime.
    /// - "ekmek mayası" → maya demektir, gluten içermez; "ekmek" (bileşik yiyecek) ile çakışır.
    /// - "kekik" (baharat, "kek" ile çakışır) BURADA DEĞİL — çekimli halleri ("kekiği" gibi)
    ///   literal eşleşmeyi atlattığı için `IngredientAllergenDetector`'daki özel regex ile
    ///   (bkz. `removingKekikInflectedForm`) ayrıca ele alınır.
    /// - "cocoa butter"/"shea butter" → süt değildir (bitkisel yağ), "butter" (süt) ile çakışır.
    /// - "cream of tartar" → potasyum bitartarat'tır, süt ürünü değildir, "cream" ile çakışır.
    static let exceptions = [
        "kakao yağı", "maltodekstrin", "maltitol", "maltoz",
        "eggplant", "nutmeg", "coconut", "ekmek mayası",
        "cocoa butter", "shea butter", "cream of tartar"
    ]

    /// Ünsüz yumuşaması / özel durum: "Antep fıstığı/fıstıklı/fıstık" sert kabuklu
    /// yemiştir (pistachio), ama bare "fıstık" (peanuts) anahtar kelimesiyle çakışır.
    /// Bu yüzden genel aramadan önce ayrıca aranıp metinden çıkarılır.
    /// Boşluksuz yazımlar ("antepfıstığı") da ayrıca listelenir: kelime başı eşleşmesinde
    /// "antep fıstığı" bunları yakalamaz. "antepfıstık" de "antepfıstığı"yı yakalamaz
    /// (ünsüz yumuşaması: k → ğ), bu yüzden üç biçim de ayrı yazılır.
    static let pistachioPhrases = [
        "antep fıstığı", "antep fıstıklı", "antep fıstık",
        "antepfıstığı", "antepfıstıklı", "antepfıstık"
    ]

    /// SADECE kabuklu deniz ürünü (.crustaceans) taramasında metinden silinen ifadeler.
    /// "sert kabuklular" sert kabuklu yemiştir, ama "kabuklular" (kabuklu deniz ürünü)
    /// anahtar kelimesi kelime başı eşleşmesiyle bu ifadenin içinde de eşleşirdi.
    /// Genel `exceptions` listesine konamaz: o liste ifadeyi TÜM alerjenler için siler,
    /// sert kabuklu yemiş uyarısı da kaybolurdu. Tek başına "kabuklular" etkilenmez.
    /// Tek başına "kabuklu" eklenince (aşağıda) aynı çakışma "kabuklu yemiş"/"kabuklu fındık"
    /// gibi sert kabuklu yemiş ifadeleri için de oluştu; bu yüzden onlar da buraya eklendi.
    static let crustaceanOnlyExceptions = [
        "sert kabuklu", "kabuklu yemiş", "kabuklu yemis",
        "kabuklu fındık", "kabuklu findik", "kabuklu fıstık", "kabuklu fistik",
        "kabuklu antep", "kabuklu badem", "kabuklu ceviz",
        "kabuklu susam", "kabuklu kuruyemiş", "kabuklu kuruyemis", "kabuklu meyve"
    ]

    /// Bitkisel sütler dairy değildir: "X sütü"/"X milk" kalıbında sadece süt kısmı
    /// silinir, X (badem, soya, hindistan cevizi vb.) kalır ki kendi alerjeni olarak
    /// (ör. badem → sert kabuklu yemiş) doğru yakalansın.
    static let plantMilks: [(phrase: String, replacement: String)] = [
        ("badem sütü", "badem"),
        ("soya sütü", "soya"),
        ("yulaf sütü", "yulaf"),
        ("pirinç sütü", "pirinç"),
        ("hindistan cevizi sütü", "hindistan cevizi"),
        ("fındık sütü", "fındık"),
        ("coconut milk", "coconut"),
        // Literal bir "süt" bileşiği değil ama ayni mekanizma işi görüyor: "peanut butter"
        // süt ürünü değildir, "butter" (süt) ile çakışır; "peanut" (yer fıstığı) kalmalı.
        ("peanut butter", "peanut")
    ]

    /// Her alerjen için aranacak anahtar kelimeler. Kelime başı eşleşmesi kullanıldığından
    /// (bkz. `TurkishWordMatcher`) çekimli haller de ("sütlü", "fındığı") otomatik yakalanır.
    static let keywordsByAllergen: [Allergen: [String]] = [
        .gluten: [
            "buğday", "arpa", "çavdar", "yulaf", "malt", "irmik", "irmiğ", "bulgur", "kepek", "kepeğ",
            "gluten", "galeta", "kuskus", "spelt", "wheat", "barley", "rye", "oat",
            // Bileşik yiyecekler: un/tahıl bazlı oldukları için gluten kaynağı sayılır.
            "makarna", "şehriye", "erişte", "yufka", "ekmek", "bisküvi", "kraker", "simit", "kek", "kadayıf",
            "semolina", "ruşeym"
        ],
        .milk: [
            "süt", "peynir", "tereyağ", "krema", "kaymak", "kaymağ", "yoğurt", "yoğurd", "laktoz", "kazein", "kazeinat", "peynir altı suyu", "whey", "milk",
            // OFF/gerçek etiketlerde geçen, "süt"/"peynir" gibi genel kelimeler olmadan da
            // tek başına geçebilen süt ürünü isimleri (Türkçe ve İngilizce).
            "kefir", "ayran", "kaşar", "lor", "çökelek", "labne",
            "cream", "butter", "cheese", "lactose", "yoghurt", "casein"
        ],
        .eggs: ["yumurta", "albümin", "egg", "mayonez", "mayonnaise", "lizozim", "lysozyme"],
        .fish: [
            "balık", "balığ", "ançüez", "hamsi", "somon", "ton balığı", "fish",
            // "balık" kelime başı eşleşmesiyle arandığından "alabalık" gibi "balık"ın
            // ORTADA geçtiği birleşik isimler bununla yakalanamaz; ayrıca eklenir.
            "alabalık", "sardalya", "uskumru", "levrek", "çipura", "palamut",
            "salmon", "tuna", "anchovy", "cod",
            // Ton balığının Türkçe adı; OFF verisinde sözlüğün kaçırdığı bulundu.
            "orkinos"
        ],
        // "kabuklular"/"kabuklu"/"kabuklu deniz ürün": etiketlerde kabuklu deniz ürünleri için
        // kısa ad, bazen tür belirtilmeden tek başına "kabuklu" olarak da geçer (ör. "balık,
        // kabuklu, yumuşakçalar içerebilir"). "sert kabuklular"/"kabuklu yemiş"/"kabuklu fındık"
        // gibi sert kabuklu yemiş ifadeleri içindeki eşleşmesi `crustaceanOnlyExceptions` ile engellenir.
        .crustaceans: ["karides", "yengeç", "yengec", "ıstakoz", "kerevit", "shrimp", "crab", "kabuklular", "kabuklu", "kabuklu deniz ürün"],
        // "yumuşakça"/"yumusakca": tür belirtilmeden geçen genel ifade (ör. "yumuşakçalar içerebilir").
        .molluscs: ["midye", "kalamar", "ahtapot", "ahtapod", "istiridye", "mussel", "squid", "yumuşakça", "yumusakca"],
        .peanuts: ["yer fıstığı", "yerfıstığı", "fıstık", "peanut"],
        .nuts: [
            "fındık", "fındığ", "badem", "ceviz", "kaju", "pikan", "makadamya",
            "hazelnut", "almond", "walnut", "cashew", "pistachio", "pecan", "macadamia",
            // Yaygın etiket ifadeleri: hepsi sert kabuklu yemiş kategorisine girer.
            // "sert kabuklu" tek başına da eklendi ki "sert kabuklular" gibi kısa hâller de yakalansın.
            "sert kabuklu meyve", "sert kabuklu yemiş", "kabuklu yemiş", "sert kabuklu",
            "brazil nut", "pralin", "marzipan"
        ],
        .soybeans: ["soya", "soy"],
        .celery: ["kereviz", "celery"],
        .mustard: ["hardal", "mustard"],
        // "simit" (susamlı ekmek halkası) hem gluten hem susam kaynağıdır; gluten listesinden
        // kaldırılmadı, buraya da eklendi. "humus" (nohut ezmesi) geleneksel olarak tahin
        // (susam ezmesi) içerir.
        .sesame: ["susam", "tahin", "sesame", "simit", "humus"],
        .sulphites: [
            "sülfit", "sülfür dioksit", "metabisülfit", "e220", "e221", "e222", "e223", "e224", "e226", "e227", "e228", "sulphite", "sulfite",
            "kükürt dioksit", "sulphur dioxide", "sulfur dioxide"
        ],
        .lupin: ["acı bakla", "lupin", "termiye"]
    ]

    /// "eser miktarda"/"may contain" bir BAŞLANGIÇ ifadesidir: bu ifadeden önceki
    /// alerjenler gerçek içerik, sonrakiler eser miktar sayılır. "eser miktarda" önce
    /// denenir ki "da" eki "sonrası" metinde sarkık kalmasın (temiz bir "neden" ifadesi için).
    static let leadingTraceMarkers = ["eser miktarda", "eser miktar", "may contain"]

    /// Başlangıç ifadesi yoksa ve sadece "içerebilir"/"bulunabilir" fiili varsa devreye girer.
    static let trailingTriggerPhrases = ["içerebilir", "bulunabilir"]

    /// `detect(in:)` (OFF yolu) için: bir parçada bu ifadelerden biri geçerse o parçadaki
    /// alerjenler gerçek içerik değil, çapraz bulaşma/eser miktar (mayContain) sayılır — bu,
    /// "aynı hatta/tesiste üretilmektedir" gibi OFF `ingredients_text` alanına gelebilen
    /// tesis uyarılarının, tetikleyici fiil ("içerebilir"/"bulunabilir") taşımadıkları için
    /// yanlışlıkla content/contains sayılmasını önler. "üretilmektedir" TEK BAŞINA listeye
    /// eklenmedi (aşırı genel, gerçek bir üretim/içerik cümlesinde de geçebilir).
    static let facilityTracePhrases = [
        "aynı hatta", "aynı hatlarda", "aynı tesiste",
        "üretildiği tesiste", "işlendiği tesiste",
        "tesiste üretilmiştir", "tesiste üretilmektedir", "işlenmektedir"
    ]

    /// `facilityTracePhrases` virgülle ayrılmış bir alt bölümde geçse de, o bölüm AYRICA bu
    /// ifadelerden birini içeriyorsa (ör. "Süt içerir ve aynı tesiste fındık işlenmektedir")
    /// bu açık bir içerik beyanıdır — facility kuralı o bölüme uygulanmaz, temkinli ilke
    /// gereği eski kural (contains) geçerli kalır.
    static let facilityTraceOverridePhrases = ["içerir", "içermektedir"]

    /// `IngredientAllergenDetector.detectWarningSentences` için: içindekiler listesi
    /// PENCERESİ DIŞINDA (etiketin başka bir yerinde) geçen alerjen uyarı cümlelerini
    /// tetikleyen, çapraz bulaşma/ihtimal belirten ifadeler — bulunursa eser miktar (mayContain).
    static let warningSentenceTraceStrengthPhrases = [
        "içerebilir", "eser miktarda", "may contain", "tesiste üretilmiştir", "işlenmektedir"
    ]

    /// Aynı tarama için: daha kesin/belirsiz ifadeler — yukarıdaki çapraz bulaşma
    /// ifadelerinden biri YOKSA (temkinli ilke: belirsizlikte içerik sayılır) içerik (contains).
    static let warningSentenceAdditionalTriggerPhrases = ["içerir", "alerjen", "contains"]

    /// Uyarı taramasında "alerjen"/"içerir" gibi tetikleyiciler olumsuzlanmış bir ifadeyle
    /// ("Gluten içermez") aynı VİRGÜLLE AYRILMIŞ ifadede geçerse yanlış alarm vermesin diye:
    /// bu ifadelerden biri varsa, sadece o ifadedeki (virgülle ayrılmış) kısım yok sayılır —
    /// aynı cümledeki DİĞER ifadeler ("..., fındık içerebilir" gibi) etkilenmez.
    static let warningSentenceNegationPhrases = ["içermez", "içermiyor"]

    /// Eser miktar cümlesinde fiil dışında sadece bu BAĞLAÇ kelimeleri varsa belirsizlik
    /// oluşturmaz (tam kelime eşleşmesi: "ve" kelimesi "venüs" gibi kelimelerle karışmasın).
    static let traceSentenceAllowedConnectorWords = ["ve", "ile", "veya", "bu", "iz", "may", "of", "and"]

    /// Eser miktar cümlesinde fiil dışında bu KATEGORİ kelimeleri de belirsizlik oluşturmaz.
    /// Kelime başı eşleşmesi kullanılır ki "ürünleri", "meyveler", "türevleri", "tohumu"
    /// gibi çoğul/ek almış halleri de karşılansın.
    static let traceSentenceAllowedCategoryWords = [
        "ürün", "eser", "miktar", "içerebilir", "bulunabilir", "düzeyde",
        "contain", "traces", "meyve", "türev", "tohum"
    ]

    /// "glutensiz yulaf/buğday": sadece "glutensiz"in hemen ardından gelen tahılı kapsar.
    /// Gerçek dünyada glutensiz yulaf/un ürünleri çapraz bulaşma riski taşıdığından gluten
    /// tamamen yok sayılmaz, eser miktar (mayContain) sayılır. Aynı cümledeki başka bir
    /// gluten kaynağı (ör. ayrı bir "buğday unu") bu kuraldan etkilenmez.
    static let glutenFreeCrossContaminationPhrases = ["glutensiz yulaf", "glutensiz buğday"]

    /// "gluten içermez/içermiyor" sadece kendi ifadesini etkiler (silinir); metindeki
    /// başka bir gluten kaynağı bu temizlikten sonra normal şekilde içerik sayılmaya devam eder.
    static let glutenNegationPhrases = ["gluten içermez", "gluten içermiyor"]

    /// "Laktozsuz": bu kelimenin KENDİSİ süt alarmı vermesin diye ("laktoz" anahtar
    /// kelimesi kelime-başı eşleşmesiyle "laktozsuz" içinde önek olarak yanlışlıkla
    /// eşleşiyordu) `exceptions` ile aynı desende metinden TAMAMEN silinir. Metnin GERİ
    /// KALANI (ör. "laktozsuz süt"teki "süt") normal şekilde taranmaya devam eder. SADECE
    /// bu kelime için — başka hiçbir kelimeye olumsuzlama kuralı eklenmedi. ("Glutensiz"
    /// bilerek bu listede DEĞİL: "glutensiz yulaf/buğday" için ayrı, daha temkinli
    /// `glutenFreeCrossContaminationPhrases` kuralı var — bkz. yukarısı.)
    static let standaloneFreeFromClaimWords = ["laktozsuz"]

    /// "Ayçiçek/ayçiçeği" kaynaklı lesitin/E322: soya DEĞİLDİR. Kaynaksız lesitin/E322
    /// kuralına (`unspecifiedSourceLecithinKeywords`) hiç girmesinler diye `exceptions` ile
    /// aynı desende metinden TAMAMEN (parantezli ifadenin tamamı) silinir.
    static let sunflowerSourcedLecithinPhrases = [
        "ayçiçek lesitini", "ayçiçeği lesitini",
        "lesitin (ayçiçeği)", "lesitin (ayçiçek)", "e322 (ayçiçek)"
    ]

    /// Kaynağı belirtilmeyen lesitin/E322 (katkı maddesi kodu, büyük/küçük harf ve boşluklu
    /// hali dahil): soya kaynaklı OLABİLİR ama kesin değildir (ayçiçeği, yumurta sarısı da
    /// olabilir) — bu yüzden her zaman eser miktar (mayContain) sayılır, asla içerik
    /// (contains) değil. "Soya lesitini"/"Soya lesitini (E322)" bu listeye dahil DEĞİLDİR:
    /// zaten mevcut "soya" anahtar kelimesiyle içerik olarak yakalanıyor (bkz.
    /// `keywordsByAllergen[.soybeans]`).
    static let unspecifiedSourceLecithinKeywords = ["lesitin", "e322", "e 322"]

    /// Kaynağı/içeriği belirtilmeyen çikolata ("damla çikolata", "bitter çikolata",
    /// "çikolatalı" vb.): kelimenin hemen ardından (boşluk hariç) kendi içeriğini açan bir
    /// parantez/köşeli parantez YOKSA, bu çoğunlukla sütlü çikolatadır (süt tozu/kazein
    /// içerir) ama metin bunu açmıyorsa kesin değildir — bu yüzden süt her zaman eser miktar
    /// (mayContain) sayılır, asla doğrudan içerik (contains) değil. Türkçe karaktersiz yazım
    /// ("cikolata") da kapsanır. İçeriği parantezle verilmiş bir çikolata ("çikolata [şeker,
    /// kakao yağı...]") bu kurala hiç girmez, mevcut tarama o içeriğe normal şekilde bakar.
    static let unspecifiedChocolateWords = ["çikolata", "cikolata"]

    /// "Çikolata aroması"/"çikolata aroma vericisi" gerçek çikolata İÇERİĞİ değildir (sadece
    /// tat/koku vericisi) — bu yüzden `unspecifiedChocolateWords` kuralına girmez. "kakao"
    /// ayrı bir kelime olduğu için zaten bu kurala hiç girmiyor.
    static let chocolateFlavoringWords = ["aroma"]

    /// Kaynağı/içeriği belirtilmemiş "kuruyemiş" ("kuruyemiş izleri içerebilir", "kabuklu
    /// kuruyemiş" vb.): kelimenin hemen ardından (boşluk hariç) kendi içeriğini açan bir
    /// parantez/köşeli parantez YOKSA, hem sert kabuklu yemiş (.nuts) hem yer fıstığı
    /// (.peanuts) için her zaman eser miktar (mayContain) sayılır, asla doğrudan içerik
    /// (contains) değil — `unspecifiedChocolateWords`/süt kuralıyla aynı mantık. Kelime
    /// başı eşleşmesi kullanıldığı için "kuruyemişli" gibi ekler de ayrıca kelime listelenmeden
    /// kapsanır. İçeriği parantezle verilmiş bir kuruyemiş ("kuruyemiş (fındık, badem)") bu
    /// kurala hiç girmez, mevcut tarama o içeriğe normal şekilde bakar.
    static let genericNutsTerms = ["kuruyemiş", "kuruyemis", "kuru yemiş", "kuru yemis"]

    /// Kaynağı belirtilmemiş tam kelime "un" ("un, şeker, bitkisel yağ" vb.): tam kelime
    /// eşleşmesi (`matchesWholeWord`) kullanılır, "kelime başı" DEĞİL — aksi halde "mısır unu"/
    /// "pirinç unu" gibi "unu" ekli kelimeler de yanlışlıkla eşleşirdi. Eşleşirse gluten için her
    /// zaman eser miktar (mayContain) sayılır, asla doğrudan içerik (contains) değil —
    /// `unspecifiedChocolateWords`/`genericNutsTerms` ile aynı mantık. Ürün ayrıca "buğday unu"
    /// gibi açıkça gluten içeriyorsa `combine()`'daki "mayContain.subtract(contains)" kuralı
    /// içerik sonucunu korur. "glutensiz"'e dokunmaz; o ayrı bir konudur.
    static let genericFlourTerms = ["un"]

    /// Kısa metinlerde dil tespiti için: bunlardan en az biri geçmeli, yoksa metin
    /// Türkçe/İngilizce dışında bir dil olarak kabul edilir (bkz. `isSupportedLanguage`).
    static let commonGenericIngredientWords = [
        "su", "şeker", "tuz", "yağ", "sirke", "maya", "nişasta", "aroma",
        "water", "sugar", "salt", "oil"
    ]
}
