import SwiftData
import SwiftUI

struct ProfileView: View {
    @State private var viewModel: ProfileViewModel
    @State private var newCustomTerm = ""
    /// Hangi alerjenin şiddet segmenti (Ciddi alerji/Hassasiyet) açık gösteriliyor. Sadece
    /// bu ekranın görsel durumu; profille birlikte saklanmaz, ekran her açıldığında boşalır.
    @State private var expandedAllergens: Set<Allergen> = []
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
                    if viewModel.selectedAllergens.isEmpty && viewModel.customTerms.isEmpty {
                        Text("Henüz bir şey seçmedin")
                            .foregroundStyle(.secondary)
                    } else {
                        avoidedChipsFlow
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                } header: {
                    Text("Kaçındıklarım")
                        .textCase(nil)
                }

                Section {
                    ForEach(Allergen.allCases) { allergen in
                        VStack(alignment: .leading, spacing: 0) {
                            Button {
                                if viewModel.isSelected(allergen) {
                                    toggleExpanded(allergen)
                                } else {
                                    viewModel.toggle(allergen)
                                    expandedAllergens.insert(allergen)
                                }
                            } label: {
                                allergenRow(allergen)
                            }
                            .buttonStyle(.plain)

                            if viewModel.isSelected(allergen), expandedAllergens.contains(allergen) {
                                severitySegment(for: allergen)
                            }
                        }
                    }
                } header: {
                    Text("Alerjenler")
                        .textCase(nil)
                }

                Section {
                    if !suggestedCustomTerms.isEmpty {
                        suggestionChipsFlow
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }

                    TextField("Başka bir şey ekle…", text: $newCustomTerm)
                        .onSubmit {
                            viewModel.addCustomTerm(newCustomTerm)
                            newCustomTerm = ""
                        }
                } header: {
                    Text("Başka bir şey ekle")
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
        .onAppear {
            viewModel.refresh()
        }
    }

    /// Hazır öneri kapsülleri: dokununca `viewModel.addCustomTerm(_:)` elle yazılmış gibi çağrılır,
    /// ayrı bir ekleme yolu yoktur. Zaten eklenmiş bir terimin kapsülü listeden düşer.
    private let allSuggestedTerms = ["çilek", "kivi", "domates"]

    private var suggestedCustomTerms: [String] {
        allSuggestedTerms.filter { !viewModel.customTerms.contains($0) }
    }

    /// Seçili yasal alerjenler + eklenen özel terimler, hepsi dolu kapsül olarak aynı
    /// sarmalayan akışta; satıra sığmayan kapsül alt satıra geçer (yatay kaydırma yok).
    private var avoidedChipsFlow: some View {
        FlowLayout(spacing: 8) {
            ForEach(Allergen.allCases.filter(viewModel.isSelected)) { allergen in
                filledChip(allergen.displayName) { viewModel.toggle(allergen) }
            }
            ForEach(viewModel.customTerms, id: \.self) { term in
                filledChip(term) { viewModel.removeCustomTerm(term) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// Hazır öneriler için (çerçeveli, dolgusuz) kapsüller aynı sarmalayan akışta dizilir.
    private var suggestionChipsFlow: some View {
        FlowLayout(spacing: 8) {
            ForEach(suggestedCustomTerms, id: \.self) { term in
                suggestionChip(term)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func filledChip(_ label: String, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.footnote.bold())

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(hex: 0x2F7A57), in: Capsule())
    }

    private func suggestionChip(_ term: String) -> some View {
        Button {
            viewModel.addCustomTerm(term)
        } label: {
            Text("+ \(term)")
                .font(.footnote.bold())
                .foregroundStyle(Color(hex: 0x2F7A57))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .overlay(Capsule().stroke(Color(hex: 0x2F7A57), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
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
                    Text(viewModel.severity(for: allergen) == .strict ? "Ciddi" : "Hassasiyet")
                    Image(systemName: "checkmark")
                }
                .font(.caption.bold())
                .foregroundStyle(Color(hex: 0x2F7A57))
            }
        }
        .contentShape(Rectangle())
    }

    private func toggleExpanded(_ allergen: Allergen) {
        if expandedAllergens.contains(allergen) {
            expandedAllergens.remove(allergen)
        } else {
            expandedAllergens.insert(allergen)
        }
    }

    /// Seçili bir alerjenin satırı altında açılan şiddet seçici: "Ciddi alerji" (varsayılan)
    /// seçiliyse eser miktar ("bulunabilir") ifadeleri de uygun değil sayılır; "Hassasiyet"
    /// bugünkü (önceki) davranışı korur — sadece dikkat (caution) sayılır.
    private func severitySegment(for allergen: Allergen) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: Binding(
                get: { viewModel.severity(for: allergen) },
                set: { viewModel.setSeverity($0, for: allergen) }
            )) {
                Text("Ciddi alerji").tag(AllergenSeverity.strict)
                Text("Hassasiyet").tag(AllergenSeverity.sensitive)
            }
            .pickerStyle(.segmented)

            Text("Ciddi alerjide \"bulunabilir\" ifadeleri de uygun değil sayılır.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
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
