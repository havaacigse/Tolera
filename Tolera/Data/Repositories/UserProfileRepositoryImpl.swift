import Foundation

final class UserProfileRepositoryImpl: UserProfileRepository {
    private static let allergensKey = "user.allergens"
    private static let nameKey = "user.name"
    private static let onboardingCompletedKey = "user.onboardingCompleted"
    private static let customTermsKey = "user.customTerms"
    private static let allergenSeveritiesKey = "user.allergenSeverities"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadAllergens() -> Set<Allergen> {
        let rawValues = defaults.stringArray(forKey: Self.allergensKey) ?? []
        return Set(rawValues.compactMap(Allergen.init(rawValue:)))
    }

    func save(allergens: Set<Allergen>) {
        defaults.set(allergens.map(\.rawValue), forKey: Self.allergensKey)
    }

    func loadName() -> String? {
        defaults.string(forKey: Self.nameKey)
    }

    func save(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: Self.nameKey)
        } else {
            defaults.set(trimmed, forKey: Self.nameKey)
        }
    }

    func hasCompletedOnboarding() -> Bool {
        defaults.bool(forKey: Self.onboardingCompletedKey)
    }

    func setOnboardingCompleted() {
        defaults.set(true, forKey: Self.onboardingCompletedKey)
    }

    func loadCustomTerms() -> [String] {
        defaults.stringArray(forKey: Self.customTermsKey) ?? []
    }

    func save(customTerms: [String]) {
        var seen = Set<String>()
        var normalized: [String] = []

        for term in customTerms {
            let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let lowercased = TurkishWordMatcher.normalize(trimmed)
            if seen.insert(lowercased).inserted {
                normalized.append(lowercased)
            }
        }

        defaults.set(normalized, forKey: Self.customTermsKey)
    }

    /// Anahtar yoksa ya da bu alerjen haritada yoksa `.strict` döner (temkinli ilke:
    /// bilinmeyen/eski bir alerjen için en temkinli taraf seçilir).
    func severity(for allergen: Allergen) -> AllergenSeverity {
        let raw = defaults.dictionary(forKey: Self.allergenSeveritiesKey) as? [String: String] ?? [:]
        guard let value = raw[allergen.rawValue], let severity = AllergenSeverity(rawValue: value) else {
            return .strict
        }
        return severity
    }

    func save(severity: AllergenSeverity, for allergen: Allergen) {
        var raw = defaults.dictionary(forKey: Self.allergenSeveritiesKey) as? [String: String] ?? [:]
        raw[allergen.rawValue] = severity.rawValue
        defaults.set(raw, forKey: Self.allergenSeveritiesKey)
    }

    func resetAll() {
        defaults.removeObject(forKey: Self.allergensKey)
        defaults.removeObject(forKey: Self.customTermsKey)
        defaults.removeObject(forKey: Self.nameKey)
        defaults.removeObject(forKey: Self.onboardingCompletedKey)
        defaults.removeObject(forKey: Self.allergenSeveritiesKey)
    }
}
