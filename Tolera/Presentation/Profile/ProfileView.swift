import SwiftData
import SwiftUI

struct ProfileView: View {
    @State private var viewModel: ProfileViewModel
    @State private var isAddingCustomTerm = false
    @State private var newCustomTerm = ""
    let onAllDataDeleted: () -> Void

    init(viewModel: ProfileViewModel, onAllDataDeleted: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onAllDataDeleted = onAllDataDeleted
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    noteCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    ForEach(Allergen.allCases) { allergen in
                        Button {
                            viewModel.toggle(allergen)
                        } label: {
                            allergenRow(allergen)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Yasal 14 alerjen")
                        .textCase(nil)
                }

                Section {
                    ForEach(viewModel.customTerms, id: \.self) { term in
                        Text(term)
                            .foregroundStyle(.primary)
                            .swipeActions {
                                Button(role: .destructive) {
                                    viewModel.removeCustomTerm(term)
                                } label: {
                                    Label("Sil", systemImage: "trash")
                                }
                            }
                    }

                    Button {
                        isAddingCustomTerm = true
                    } label: {
                        Label("Ekle", systemImage: "plus")
                    }
                } header: {
                    Text("Diğer hassasiyetlerim")
                        .textCase(nil)
                } footer: {
                    Text("Bilgilerin sadece bu cihazda saklanır.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Hassasiyetlerim")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView(viewModel: viewModel, onAllDataDeleted: onAllDataDeleted)
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
        .alert("Yeni hassasiyet", isPresented: $isAddingCustomTerm) {
            TextField("Örn. çilek", text: $newCustomTerm)
            Button("Ekle") {
                viewModel.addCustomTerm(newCustomTerm)
                newCustomTerm = ""
            }
            Button("Vazgeç", role: .cancel) {
                newCustomTerm = ""
            }
        }
        .onAppear {
            viewModel.refresh()
        }
    }

    private var noteCard: some View {
        Text("Tolera bir uyarı aracıdır, tıbbi tavsiye değildir. Emin değilsen ürünün etiketini kontrol et.")
            .font(.footnote)
            .foregroundStyle(.primary)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: 0x2F7A57).opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            .padding(.vertical, 4)
    }

    private func allergenRow(_ allergen: Allergen) -> some View {
        let isSelected = viewModel.isSelected(allergen)
        return HStack(spacing: 12) {
            Image(systemName: Self.icon(for: allergen))
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(isSelected ? Color(hex: 0x2F7A57) : .secondary)
                .frame(width: 24)

            Text(allergen.displayName)
                .foregroundStyle(.primary)

            Spacer()

            if isSelected {
                HStack(spacing: 4) {
                    Text("Kaçınıyorum")
                    Image(systemName: "checkmark")
                }
                .font(.caption.bold())
                .foregroundStyle(Color(hex: 0x2F7A57))
            }
        }
        .contentShape(Rectangle())
    }

    /// `ProductResultView`'daki "Neden bu sonuç?" listesinde AYNI simgeler kullanılsın diye
    /// internal bırakılır (erişim dışında davranış değişmedi).
    static func icon(for allergen: Allergen) -> String {
        switch allergen {
        case .gluten: return "leaf"
        case .crustaceans: return "drop"
        case .eggs: return "circle.lefthalf.filled"
        case .fish: return "fish"
        case .peanuts: return "tree"
        case .soybeans: return "leaf.arrow.triangle.circlepath"
        case .milk: return "waterbottle"
        case .nuts: return "tree.fill"
        case .celery: return "carrot"
        case .mustard: return "flame"
        case .sesame: return "circle.grid.3x3"
        case .sulphites: return "testtube.2"
        case .lupin: return "leaf.fill"
        case .molluscs: return "drop.fill"
        }
    }
}

#Preview {
    let modelContainer = try! ModelContainer(
        for: SavedIngredientsTextModel.self, ScanHistoryEntryModel.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    ProfileView(
        viewModel: ProfileViewModel(
            repository: UserProfileRepositoryImpl(),
            deleteAllUserDataUseCase: DeleteAllUserDataUseCase(
                savedIngredientsTextRepository: SavedIngredientsTextRepositoryImpl(modelContainer: modelContainer),
                scanHistoryRepository: ScanHistoryRepositoryImpl(modelContainer: modelContainer),
                userProfileRepository: UserProfileRepositoryImpl()
            )
        ),
        onAllDataDeleted: {}
    )
}
