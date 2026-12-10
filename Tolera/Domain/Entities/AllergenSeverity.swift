import Foundation

/// Kullanıcının bir alerjene karşı tepkisinin şiddeti. Profilde alerjen başına saklanır
/// (bkz. `UserProfileRepository.severity(for:)`).
enum AllergenSeverity: String, Codable {
    /// Ciddi alerji: eser miktar (mayContain) da güvenli değildir, `.unsafe` sayılır.
    /// Varsayılan: hem haritada hiç kayıt yoksa hem de bu alerjen haritada yoksa bu seçilir
    /// (temkinli ilke: bilinmeyen/eski bir alerjen için en temkinli taraf seçilir).
    case strict
    /// Hassasiyet: bugünkü (önceki varsayılan) davranış — eser miktar sadece dikkat
    /// (`.caution`) sayılır.
    case sensitive
}
