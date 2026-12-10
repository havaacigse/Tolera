import Foundation

/// `matchedAllergens`/`matchedTraces`/`matchedCustomTerms`'ten `CheckStatus`e TEK, paylaşılan
/// karar kuralı. `CheckProductUseCase` ve `WarningSentenceAllergenMerger` bu kuralı ayrı ayrı
/// yazmasın diye buraya çıkarıldı — aksi halde ikisi arasında kural kayması (biri güncellenip
/// diğeri unutulması) riski olurdu.
///
/// CLAUDE.md: contains > mayContain > yok (temkinli ilke). `strictAllergens` bu ilkeyi bir
/// adım ileri taşır: kullanıcı bir alerjeni "ciddi alerji" (strict) olarak işaretlemişse, o
/// alerjen için eser miktar (mayContain) bile güvenli değildir ve `.unsafe` sayılır — "hassasiyet"
/// (sensitive, varsayılan) işaretli alerjenlerde ise bugünkü gibi sadece `.caution`.
enum AllergenMatchStatusResolver {
    /// - Parameters:
    ///   - fallback: Hiçbir eşleşme yoksa (ne içerik ne eser miktar ne özel terim) döndürülecek
    ///     durum. Çağıran taraf bunu kendi ek kurallarıyla (ör. metin eksikliği → unknown,
    ///     mevcut durumu koru) belirler; bu fonksiyon sadece eşleşme varsa karar verir.
    static func resolve(
        matchedAllergens: Set<Allergen>,
        matchedTraces: Set<Allergen>,
        matchedCustomTerms: [String],
        strictAllergens: Set<Allergen>,
        fallback: CheckStatus
    ) -> CheckStatus {
        let strictTraceMatches = matchedTraces.intersection(strictAllergens)

        if !matchedAllergens.isEmpty || !matchedCustomTerms.isEmpty || !strictTraceMatches.isEmpty {
            return .unsafe
        }
        if !matchedTraces.isEmpty {
            return .caution
        }
        return fallback
    }
}
