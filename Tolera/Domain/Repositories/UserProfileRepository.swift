import Foundation

protocol UserProfileRepository {
    func loadAllergens() -> Set<Allergen>
    func save(allergens: Set<Allergen>)

    func loadName() -> String?
    func save(name: String)

    func hasCompletedOnboarding() -> Bool
    func setOnboardingCompleted()

    func loadCustomTerms() -> [String]
    func save(customTerms: [String])

    /// Verilen alerjen için kullanıcının seçtiği şiddet. Hiç kayıt yoksa (ya da bu alerjen
    /// haritada yoksa) `.strict` döner — temkinli ilke: bilinmeyen/eski bir alerjen için en
    /// temkinli taraf seçilir.
    func severity(for allergen: Allergen) -> AllergenSeverity
    func save(severity: AllergenSeverity, for allergen: Allergen)

    /// Alerjenler, özel terimler, isim ve onboarding bayrağını siler ("Tüm verilerimi sil").
    func resetAll()
}

extension UserProfileRepository {
    /// Verilen alerjenlerden, kullanıcının "ciddi alerji" (strict) işaretlediklerini döner.
    /// `AllergenMatchStatusResolver.resolve(strictAllergens:)`'e geçilip unsafe/caution
    /// ayrımını belirler.
    func strictAllergens(from allergens: Set<Allergen>) -> Set<Allergen> {
        allergens.filter { severity(for: $0) == .strict }
    }
}
