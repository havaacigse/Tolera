import Foundation

/// Günlük dilde tanınmayan katkı/bileşen adlarının hangi alerjenden geldiğini açıklayan
/// sabit bilgi tablosu (ör. "peynir altı suyu" → sütten gelir). SADECE bilgilendirme
/// amaçlıdır; `IngredientAllergenDetector`'ın eşleştirme/karar mantığına hiç girmez,
/// zaten bulunmuş bir "neden" ifadesini kullanıcıya açıklamak için kullanılır.
enum HiddenIngredientInfo {
    struct Entry {
        let phrases: [String]
        let sentence: String
        let allergen: Allergen
    }

    /// Uzun/daha spesifik ifadeler ÖNCE gelecek şekilde sıralı: "arpa maltı" bare "malt"'tan
    /// önce kontrol edilmeli, aksi halde "arpa maltı" için de yanlışlıkla "genellikle
    /// arpadan elde edilir" (bare malt açıklaması) gösterilirdi.
    static let entries: [Entry] = [
        Entry(
            phrases: ["peynir altı suyu", "peyniraltı suyu", "whey", "kazeinat", "kazein", "laktoz", "sade yağ"],
            sentence: "sütten elde edilir",
            allergen: .milk
        ),
        Entry(phrases: ["arpa maltı", "arpa malt"], sentence: "arpa gluten içeren bir tahıldır", allergen: .gluten),
        Entry(
            phrases: ["çavdar maltı"],
            sentence: "çavdardan yapılır, çavdar gluten içeren bir tahıldır",
            allergen: .gluten
        ),
        Entry(phrases: ["malt"], sentence: "genellikle arpadan elde edilir", allergen: .gluten),
        Entry(phrases: ["bulgur", "irmik"], sentence: "buğdaydan yapılır", allergen: .gluten),
        Entry(phrases: ["durum buğdayı"], sentence: "bir buğday türüdür", allergen: .gluten),
        Entry(phrases: ["soya lesitini"], sentence: "soyadan elde edilir", allergen: .soybeans),
        Entry(phrases: ["tahin"], sentence: "susamdan yapılır", allergen: .sesame),
        Entry(phrases: ["surimi"], sentence: "balık etinden yapılır", allergen: .fish),
        Entry(phrases: ["karides", "yengeç"], sentence: "kabuklu deniz ürünüdür", allergen: .crustaceans),
        Entry(phrases: ["kaju", "hint fıstığı"], sentence: "sert kabuklu yemiştir", allergen: .nuts),
        Entry(phrases: ["sodyum metabisülfit", "kükürt dioksit"], sentence: "bir sülfit türüdür", allergen: .sulphites)
    ]

    /// Yanlış pozitif üretecek ifadeler: aranmadan önce metinden TAMAMEN silinir
    /// (`AllergenKeywords.exceptions` ile aynı desen). Örn. "laktozsuz" kelime-başı
    /// eşleşmesiyle "laktoz" anahtar ifadesini içinde yanlışlıkla barındırır.
    /// "maltodekstrin"/"maltitol"/"maltoz" (ve İngilizce "maltodextrin" yazımı) gluten
    /// KAYNAĞI DEĞİLDİR (bkz. `AllergenKeywords.exceptions`), ama bare "malt" kelime-başı
    /// eşleşmesiyle hepsinin içinde yanlışlıkla barınır — bu yüzden burada da ayrıca silinmesi
    /// gerekir.
    private static let exclusionPhrases = [
        "laktozsuz", "buğday maltı", "mısır irmiği", "ayçiçek lesitini",
        "maltodekstrin", "maltodextrin", "maltitol", "maltoz"
    ]

    /// Verilen metinde (ör. bir "neden" ifadesi) tablodaki ifadelerden biri varsa, eşleşen
    /// ifadeyi ve açıklama cümlesini döner. Metnin TAMAMI eşleşmek zorunda değildir, sadece bu
    /// ifadelerden birini İÇERMESİ yeterlidir. SADECE `allergen` parametresiyle aynı alerjene
    /// ait kayıtlar aranır (ör. "Süt" satırında yanlışlıkla "Gluten" açıklaması gösterilmesin).
    static func match(in text: String, allergen: Allergen) -> (phrase: String, sentence: String)? {
        var cleaned = TurkishWordMatcher.normalize(text)
        for exclusion in exclusionPhrases {
            cleaned = TurkishWordMatcher.removingWordStartMatches(of: exclusion, in: cleaned)
        }

        for entry in entries where entry.allergen == allergen {
            for phrase in entry.phrases where TurkishWordMatcher.matchesWordStart(keyword: phrase, in: cleaned) {
                return (phrase, entry.sentence)
            }
        }
        return nil
    }
}
