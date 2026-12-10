import Foundation
import Testing
@testable import Tolera

/// `UserProfileRepositoryImpl`'in alerjen şiddeti (strict/sensitive) okuma/yazmasını test
/// eder. Her test kendi izole `UserDefaults` suite'ini kullanır ki testler birbirini etkilemesin.
struct UserProfileRepositoryImplTests {
    private func makeRepository() -> (UserProfileRepositoryImpl, UserDefaults) {
        let suiteName = "UserProfileRepositoryImplTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (UserProfileRepositoryImpl(defaults: defaults), defaults)
    }

    /// Hiç kaydedilmemiş (anahtar yok) bir alerjen için varsayılan "ciddi alerji" (strict)
    /// sayılır — bilinmeyen/eski bir alerjen için en temkinli taraf seçilir.
    @Test func severityAnahtarYoksaStrictDoner() {
        let (repository, _) = makeRepository()
        #expect(repository.severity(for: .milk) == .strict)
    }

    @Test func kaydedilenSeverityGeriOkunur() {
        let (repository, _) = makeRepository()
        repository.save(severity: .sensitive, for: .milk)
        #expect(repository.severity(for: .milk) == .sensitive)
    }

    /// Haritada BAŞKA alerjenler kayıtlı olsa da, haritada OLMAYAN bir alerjen için
    /// yine strict varsayılır (ör. profile sonradan eklenen bir alerjen).
    @Test func haritadaOlmayanBaskaBirAlerjenStrictDoner() {
        let (repository, _) = makeRepository()
        repository.save(severity: .sensitive, for: .milk)
        #expect(repository.severity(for: .nuts) == .strict)
    }
}
