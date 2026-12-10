import Observation

@Observable
final class ProfileViewModel {
    private(set) var selectedAllergens: Set<Allergen>
    private(set) var customTerms: [String]
    var name: String
    private let repository: UserProfileRepository
    private let deleteAllUserDataUseCase: DeleteAllUserDataUseCase
    /// Alerjen/özel terim her değiştiğinde çağrılır (bkz. `SearchViewModel.clearStaleResultsAfterProfileChange()`):
    /// `SearchViewModel`'in önceki profille hesaplanmış, artık güncel olmayan sonucunu/
    /// alternatiflerini temizlemesi için.
    private let onProfileChanged: (() -> Void)?

    init(
        repository: UserProfileRepository,
        deleteAllUserDataUseCase: DeleteAllUserDataUseCase,
        onProfileChanged: (() -> Void)? = nil
    ) {
        self.repository = repository
        self.deleteAllUserDataUseCase = deleteAllUserDataUseCase
        self.onProfileChanged = onProfileChanged
        self.selectedAllergens = repository.loadAllergens()
        self.name = repository.loadName() ?? ""
        self.customTerms = repository.loadCustomTerms()
    }

    var greeting: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Hoş geldin 👋" : "Merhaba \(trimmed) 👋"
    }

    func isSelected(_ allergen: Allergen) -> Bool {
        selectedAllergens.contains(allergen)
    }

    func toggle(_ allergen: Allergen) {
        if selectedAllergens.contains(allergen) {
            selectedAllergens.remove(allergen)
        } else {
            selectedAllergens.insert(allergen)
        }
        repository.save(allergens: selectedAllergens)
        onProfileChanged?()
    }

    func saveName() {
        repository.save(name: name)
        name = repository.loadName() ?? ""
    }

    func severity(for allergen: Allergen) -> AllergenSeverity {
        repository.severity(for: allergen)
    }

    func setSeverity(_ severity: AllergenSeverity, for allergen: Allergen) {
        repository.save(severity: severity, for: allergen)
        onProfileChanged?()
    }

    func addCustomTerm(_ term: String) {
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        customTerms.append(term)
        repository.save(customTerms: customTerms)
        customTerms = repository.loadCustomTerms()
        onProfileChanged?()
    }

    func removeCustomTerm(_ term: String) {
        customTerms.removeAll { $0 == term }
        repository.save(customTerms: customTerms)
        customTerms = repository.loadCustomTerms()
        onProfileChanged?()
    }

    /// Profil verisini depodan yeniden okur. Bu ViewModel uygulama ömrü boyunca TEK bir
    /// örnek olarak yaşar; "Tüm verilerimi sil" sonrası yeniden onboarding'den geçilip yeni
    /// bir isim/alerjen kaydedilirse (bkz. `OnboardingViewModel.finish()`), bu ViewModel
    /// kendiliğinden haberdar olmaz — hâlâ `init` anındaki eski kopyayı tutar. `ProfileView`
    /// her göründüğünde bu çağrılmalı.
    func refresh() {
        selectedAllergens = repository.loadAllergens()
        name = repository.loadName() ?? ""
        customTerms = repository.loadCustomTerms()
    }

    /// "Tüm verilerimi sil": barkod hafızası, tarama geçmişi, profil ve ağ önbelleğinin
    /// tamamını siler (bkz. `DeleteAllUserDataUseCase`). Çağıran taraf (`ProfileView`),
    /// bundan sonra uygulamayı onboarding ekranına döndürmelidir — bu ViewModel navigasyonu
    /// kendisi tetiklemez.
    func deleteAllData() {
        deleteAllUserDataUseCase.execute()
    }
}
