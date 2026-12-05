import SwiftData
import SwiftUI

struct SearchView: View {
    @State private var viewModel: SearchViewModel
    @State private var historyViewModel: HistoryViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var isShowingScanner = false
    @State private var isShowingManualEntry = false
    private let onGoToProfile: () -> Void

    init(
        viewModel: SearchViewModel,
        historyViewModel: HistoryViewModel,
        profileViewModel: ProfileViewModel,
        onGoToProfile: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        _historyViewModel = State(initialValue: historyViewModel)
        _profileViewModel = State(initialValue: profileViewModel)
        self.onGoToProfile = onGoToProfile
    }

    var body: some View {
        NavigationStack {
            List {
                profileSummarySection
                mainScanCardSection
                actionsSection
                recentScansSection
                footerSection

                if viewModel.isLoading {
                    Section {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    }
                } else if viewModel.isProductNotFound {
                    Section {
                        productNotFoundNotice
                    }
                    .listRowBackground(Color.clear)
                } else if let errorMessage = viewModel.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                } else if let result = viewModel.result {
                    Section {
                        resultContent(for: result)
                    }
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Ara")
            .navigationDestination(for: Product.self) { product in
                ProductDetailView(viewModel: viewModel.makeDetailViewModel(for: product))
            }
            .navigationDestination(item: Binding(
                get: { viewModel.pendingIngredientsScanContext },
                set: { newValue in
                    // SwiftUI geri dönüldüğünde bunu nil ile çağırır; bu, bekleyen "ara"
                    // unknown/bulunamadı sonucunun artık kesinleştiği (fotoğraf çekilmediği)
                    // anlamına gelir (bkz. kural 3).
                    if newValue == nil {
                        viewModel.ingredientsScanDismissedWithoutCompleting()
                    } else {
                        viewModel.pendingIngredientsScanContext = newValue
                    }
                }
            )) { context in
                IngredientsScanView(viewModel: viewModel.makeIngredientsScanViewModel(context: context))
            }
        }
        .sheet(isPresented: $isShowingScanner) {
            BarcodeScannerView { code in
                isShowingScanner = false
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                viewModel.handleScannedBarcode(code)
            }
            .ignoresSafeArea()
        }
        .onAppear {
            historyViewModel.load()
        }
    }

    // MARK: - 1) Profil özeti

    private var profileSummarySection: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hassasiyetlerim")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(profileSummaryText)
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Spacer()

                Button("Düzenle", action: onGoToProfile)
                    .font(.subheadline)
            }
        }
    }

    private var profileSummaryText: String {
        let names = (profileViewModel.selectedAllergens.map(\.displayName) + profileViewModel.customTerms).sorted()
        return names.isEmpty ? "Henüz hassasiyet seçmedin" : names.joined(separator: ", ")
    }

    // MARK: - 2) Ana kart: barkod okut

    private var mainScanCardSection: some View {
        Section {
            if BarcodeScannerView.isAvailable {
                Button {
                    isShowingScanner = true
                } label: {
                    mainScanCardContent(
                        subtitle: "Ürünün barkodunu kameraya göster.",
                        dimmed: false
                    )
                }
                .buttonStyle(.plain)
            } else {
                mainScanCardContent(
                    subtitle: "Bu cihazda kamera ile barkod tarama kullanılamıyor.",
                    dimmed: true
                )
            }
        }
    }

    private func mainScanCardContent(subtitle: String, dimmed: Bool) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "barcode.viewfinder")
                .font(.system(size: 44))
                .foregroundStyle(dimmed ? Color.secondary : Color.accentColor)
            Text("Barkodu okut")
                .font(.headline)
                .foregroundStyle(dimmed ? .secondary : .primary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    // MARK: - 3) İçindekileri fotoğrafla / Barkodu elle gir

    private var actionsSection: some View {
        Section {
            NavigationLink {
                IngredientsScanView(viewModel: viewModel.makeIngredientsScanViewModel())
            } label: {
                Label("İçindekileri Fotoğrafla", systemImage: "camera")
            }

            Button {
                withAnimation {
                    isShowingManualEntry.toggle()
                }
            } label: {
                HStack {
                    Label("Barkodu Elle Gir", systemImage: "keyboard")
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)

            if isShowingManualEntry {
                HStack {
                    TextField("Barkod", text: $viewModel.barcode)
                        .keyboardType(.numberPad)

                    Button("Ara") {
                        viewModel.search()
                    }
                    .disabled(viewModel.isLoading)
                }
            }
        }
    }

    // MARK: - 4) Son taramalar

    @ViewBuilder
    private var recentScansSection: some View {
        let recentRows = Array(historyViewModel.dayGroups.flatMap(\.rows).prefix(3))
        if !recentRows.isEmpty {
            Section("Son taramalar") {
                ForEach(recentRows) { row in
                    NavigationLink {
                        HistoryDetailView(row: row, onDelete: { historyViewModel.delete(id: row.id) })
                    } label: {
                        ScanThumbnailRow(
                            imageURL: row.entry.imageURL,
                            title: HistoryFormatting.displayName(for: row.entry),
                            dateText: row.entry.scannedAt.formatted(date: .abbreviated, time: .shortened)
                        )
                    }
                }
            }
        }
    }

    // MARK: - 5) Alt not

    private var footerSection: some View {
        Section {
        } footer: {
            Text("Sonuç, etiketteki bilgilere göredir. Şüphede en temkinli sonucu gösteririz.")
        }
    }

    // MARK: - Arama sonucu (mevcut mantık değişmedi)

    @ViewBuilder
    private func resultContent(for result: ProductCheckResult) -> some View {
        if result.isProfileEmpty {
            emptyProfileNotice
        } else {
            VStack(alignment: .leading, spacing: 20) {
                if let saved = viewModel.savedIngredientsTextSource {
                    savedSourceNotice(saved)
                }

                ProductResultView(result: result)

                if FeatureFlags.alternativeSuggestionsEnabled,
                   result.status == .unsafe || result.status == .caution {
                    alternativesSection
                } else if result.status == .unknown && !result.isCosmeticNotSupported {
                    unknownResultIngredientsScanNotice(for: result)
                }
            }
        }
    }

    private func savedSourceNotice(_ saved: SavedIngredientsText) -> some View {
        HStack {
            Text("Bu sonuç daha önce fotoğrafla okuduğun içeriğe göre.")
                .font(.caption2)
                .foregroundStyle(.secondary)

            Spacer()

            NavigationLink {
                IngredientsScanView(viewModel: viewModel.makeIngredientsScanViewModel(
                    context: IngredientsScanContext(
                        barcode: saved.barcode,
                        productName: saved.productName,
                        brand: saved.brand,
                        imageURL: saved.imageURL,
                        categories: saved.categories
                    ),
                    refreshesResultOnSuccess: true
                ))
            } label: {
                Text("Yeniden fotoğrafla")
                    .font(.caption2.bold())
            }
        }
    }

    private func unknownResultIngredientsScanNotice(for result: ProductCheckResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bu ürün için içindekiler bilgisi yok. Ambalaj fotoğrafından kontrol edebilirsin.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ingredientsScanLink(context: IngredientsScanContext(
                barcode: result.product.barcode,
                productName: result.product.name,
                brand: result.product.brand,
                imageURL: result.product.imageURL,
                categories: result.product.categories
            ))
        }
    }

    private func ingredientsScanLink(context: IngredientsScanContext? = nil) -> some View {
        NavigationLink {
            IngredientsScanView(viewModel: viewModel.makeIngredientsScanViewModel(context: context))
        } label: {
            Label("İçindekileri Fotoğrafla", systemImage: "camera.viewfinder")
                .font(.footnote)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private var alternativesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Bunun yerine deneyebileceklerin")
                .font(.headline)

            if viewModel.isLoadingAlternatives {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if viewModel.alternativesLoadFailed {
                Text("Alternatifler şu an yüklenemedi.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if let alternatives = viewModel.alternatives {
                if alternatives.isEmpty {
                    Text("Bu kategoride senin için uygun ve içerik bilgisi olan bir alternatif bulamadık.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(alternatives) { alternative in
                        NavigationLink(value: alternative) {
                            alternativeCard(for: alternative)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func alternativeCard(for product: Product) -> some View {
        HStack(spacing: 12) {
            if let imageURL = product.imageURL {
                AsyncImage(url: imageURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Color.secondary.opacity(0.1)
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(product.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)

                if let brand = product.brand {
                    Text(brand)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text("Seçtiğin hassasiyetlerin hiçbirini içermiyor.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var emptyProfileNotice: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Önce hassasiyetlerini seç")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("Hangi alerjenlere dikkat etmen gerektiğini bilmeden ürünleri senin için değerlendiremeyiz.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Profile Git", action: onGoToProfile)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var productNotFoundNotice: some View {
        VStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Bu ürün veritabanında bulunamadı.")
                .font(.title3.bold())
                .multilineTextAlignment(.center)

            VStack(spacing: 10) {
                Button("Tekrar Tara") {
                    isShowingScanner = true
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Barkodu Elle Gir") {
                    withAnimation { isShowingManualEntry = true }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Link(destination: URL(string: "https://world.openfoodfacts.org")!) {
                    Text("Ürünü Open Food Facts'e Ekle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                ingredientsScanLink(context: IngredientsScanContext(
                    barcode: viewModel.barcode,
                    productName: nil,
                    brand: nil,
                    imageURL: nil,
                    categories: []
                ))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    let productRepository = ProductRepositoryImpl()
    let checkProductUseCase = CheckProductUseCase()
    let modelContainer = try! ModelContainer(
        for: SavedIngredientsTextModel.self, ScanHistoryEntryModel.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let profileRepository = UserProfileRepositoryImpl()
    SearchView(
        viewModel: SearchViewModel(
            productRepository: productRepository,
            profileRepository: profileRepository,
            checkProductUseCase: checkProductUseCase,
            findAlternativesUseCase: FindAlternativesUseCase(
                productRepository: productRepository,
                checkProductUseCase: checkProductUseCase
            ),
            textRecognitionService: VisionTextRecognitionService(),
            savedIngredientsTextRepository: SavedIngredientsTextRepositoryImpl(modelContainer: modelContainer),
            scanHistoryRepository: ScanHistoryRepositoryImpl(modelContainer: modelContainer)
        ),
        historyViewModel: HistoryViewModel(
            scanHistoryRepository: ScanHistoryRepositoryImpl(modelContainer: modelContainer),
            profileRepository: profileRepository
        ),
        profileViewModel: ProfileViewModel(
            repository: profileRepository,
            deleteAllUserDataUseCase: DeleteAllUserDataUseCase(
                savedIngredientsTextRepository: SavedIngredientsTextRepositoryImpl(modelContainer: modelContainer),
                scanHistoryRepository: ScanHistoryRepositoryImpl(modelContainer: modelContainer),
                userProfileRepository: profileRepository
            )
        ),
        onGoToProfile: {}
    )
}
