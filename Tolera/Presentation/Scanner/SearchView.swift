import SwiftData
import SwiftUI

struct SearchView: View {
    @State private var viewModel: SearchViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var isShowingManualEntry = false
    private let onGoToProfile: () -> Void

    init(
        viewModel: SearchViewModel,
        profileViewModel: ProfileViewModel,
        onGoToProfile: @escaping () -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        _profileViewModel = State(initialValue: profileViewModel)
        self.onGoToProfile = onGoToProfile
    }

    var body: some View {
        NavigationStack {
            CameraScanView(
                viewModel: viewModel,
                profileViewModel: profileViewModel,
                onGoToProfile: onGoToProfile
            )
            .toolbar(.hidden, for: .navigationBar)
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
        .sheet(isPresented: isPresentingResultSheet) {
            resultSheetContent
        }
    }

    // MARK: - Sonuç/bulunamadı/hata sheet'i

    /// `pendingIngredientsScanContext` doluyken sheet hiç gösterilmez: bu durumda outer
    /// `NavigationStack` zaten otomatik olarak `IngredientsScanView`'a geçiş yapıyor
    /// (bkz. yukarıdaki `navigationDestination(item:)`), kesin olmayan sonuç hiç görünmemeli.
    private var isPresentingResultSheet: Binding<Bool> {
        Binding(
            get: {
                viewModel.pendingIngredientsScanContext == nil && (
                    viewModel.isLoading
                    || viewModel.isProductNotFound
                    || viewModel.errorMessage != nil
                    || viewModel.result != nil
                )
            },
            set: { newValue in
                if !newValue {
                    viewModel.reset()
                    isShowingManualEntry = false
                }
            }
        )
    }

    @ViewBuilder
    private var resultSheetContent: some View {
        NavigationStack {
            List {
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
            .navigationDestination(for: Product.self) { product in
                ProductDetailView(viewModel: viewModel.makeDetailViewModel(for: product))
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
                    viewModel.reset()
                    isShowingManualEntry = false
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Barkodu Elle Gir") {
                    withAnimation { isShowingManualEntry.toggle() }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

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

    // MARK: - Arama sonucu (mevcut mantık değişmedi)

    @ViewBuilder
    private func resultContent(for result: ProductCheckResult) -> some View {
        if result.isProfileEmpty {
            EmptyProfileNotice(onGoToProfile: onGoToProfile)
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
