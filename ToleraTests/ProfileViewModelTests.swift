import Foundation
import Testing
@testable import Tolera

/// `ProfileViewModel`'in alerjen seçim/kaldırma davranışını test eder.
struct ProfileViewModelTests {
    private func makeViewModel(defaultsSuite: String = "ProfileViewModelTests.\(UUID().uuidString)") -> ProfileViewModel {
        let defaults = UserDefaults(suiteName: defaultsSuite)!
        let repository = UserProfileRepositoryImpl(defaults: defaults)
        return ProfileViewModel(
            repository: repository,
            deleteAllUserDataUseCase: DeleteAllUserDataUseCase(
                savedIngredientsTextRepository: NoOpSavedIngredientsTextRepository(),
                scanHistoryRepository: NoOpScanHistoryRepository(),
                userProfileRepository: repository
            )
        )
    }

    /// Birden çok alerjen seçiliyken birini kaldırmak SADECE o alerjeni kaldırmalı,
    /// diğerleri (ve seçili kalmaları) etkilenmemeli.
    @Test func birAlerjeniKaldirmakDigerleriniEtkilemez() {
        let viewModel = makeViewModel()

        viewModel.toggle(.milk)
        viewModel.toggle(.nuts)
        viewModel.toggle(.gluten)

        viewModel.toggle(.nuts)

        #expect(viewModel.selectedAllergens == [.milk, .gluten])
    }
}

private struct NoOpSavedIngredientsTextRepository: SavedIngredientsTextRepository {
    func find(barcode: String) -> SavedIngredientsText? { nil }
    func save(_ record: SavedIngredientsText) {}
    func delete(barcode: String) {}
    func deleteAll() {}
    func all() -> [SavedIngredientsText] { [] }
}

private struct NoOpScanHistoryRepository: ScanHistoryRepository {
    func save(_ entry: ScanHistoryEntry) {}
    func all() -> [ScanHistoryEntry] { [] }
    func delete(id: UUID) {}
    func deleteAll() {}
}
