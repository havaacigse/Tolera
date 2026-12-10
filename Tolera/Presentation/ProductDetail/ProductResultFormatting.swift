import Foundation

/// `ProductResultView`'ın kullandığı metin biçimlendirmeleri. View'dan ayrı, saf (side-effect'siz)
/// fonksiyonlar olarak tutulur ki View'a dokunmadan test edilebilsinler (bkz. `HistoryFormatting`
/// ile aynı desen).
enum ProductResultFormatting {
    /// `.unsafe` durumu için başlık altındaki gerekçe metni. Normalde eşleşen alerjenler/özel
    /// terimler "X içeriyor" denir. Ama bir alerjen SADECE eser miktar (mayContain) eşleşmesiyle
    /// unsafe'e yükseldiyse (kullanıcı o alerjeni "ciddi alerji"/strict işaretlemiş — bkz.
    /// `AllergenMatchStatusResolver`), o alerjen `matchedAllergens`'ta DEĞİL hâlâ
    /// `matchedTraces`'tadır (karar mantığı bunu taşımaz); bu durumda metin "içeriyor" değil
    /// "bulunabilir" der — renk/başlık değişmez, sadece bu metin.
    static func unsafeReasonText(for result: ProductCheckResult) -> String {
        let strictTraceOnly = result.matchedAllergens.isEmpty
            && result.matchedCustomTerms.isEmpty
            && !result.matchedTraces.isEmpty

        if strictTraceOnly {
            let names = result.matchedTraces.map(\.displayName).sorted().joined(separator: ", ")
            return "\(names) bulunabilir"
        }

        let names = (result.matchedAllergens.map(\.displayName) + result.matchedCustomTerms)
            .sorted()
            .joined(separator: ", ")
        return "\(names) içeriyor"
    }
}
