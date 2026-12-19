import SwiftData
import SwiftUI

struct SearchView: View {
    @State private var viewModel: SearchViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var isShowingManualEntry = false
    @State private var isShowingManualEntrySheet = false
    /// "Barkodu elle gir" sheet'inde "Ara"ya basılınca set edilir; sheet tamamen kapanana kadar
    /// (`.sheet(isPresented:onDismiss:)`'in `onDismiss`'i) arama BAŞLATILMAZ. Elle giriş ve
    /// sonuç ayrı iki `.sheet` olduğu için teorik olarak aynı anda ikisi de açılabilir; bu,
    /// aramayı dismiss tamamlanana kadar ertelenmesini garantiler.
    @State private var pendingManualSearch = false
    @State private var cameraPresentation: ScanMode?
    /// `CameraScanView`'daki İçindekiler modunda çekilen fotoğraf için kurulan, henüz
    /// barkoda bağlı olmayan doğrudan tarama. Aynı `IngredientsScanView` ekranını,
    /// barkod yönlendirmesinin kullandığı `pendingIngredientsScanContext`'ten tamamen
    /// ayrı bir mekanizmayla gösterir.
    @State private var directIngredientsScanViewModel: IngredientsScanViewModel?
    /// `List` içindeki `NavigationLink(value:)` satırları otomatik bir sistem oku ekliyordu;
    /// `alternativeCard`'ın kendi oku ile birlikte iki ok görünmesine sebep oluyordu. Düz
    /// `Button` + seçim durumu kullanılarak tek ok (kartın kendi oku) kalması sağlandı.
    @State private var selectedAlternative: Product?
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

    private var isProfileEmpty: Bool {
        profileViewModel.selectedAllergens.isEmpty && profileViewModel.customTerms.isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if isProfileEmpty {
                    EmptyProfileNotice(onGoToProfile: onGoToProfile)
                        .padding()
                } else {
                    homeContent
                }
            }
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
            .navigationDestination(isPresented: Binding(
                get: { directIngredientsScanViewModel != nil },
                set: { isPresented in
                    if !isPresented { directIngredientsScanViewModel = nil }
                }
            )) {
                if let directIngredientsScanViewModel {
                    IngredientsScanView(viewModel: directIngredientsScanViewModel)
                }
            }
        }
        .fullScreenCover(item: $cameraPresentation) { mode in
            CameraScanView(
                viewModel: viewModel,
                initialMode: mode,
                onCaptureIngredientsPhoto: { data in
                    // Aynen eski `CameraCaptureView` akışında olduğu gibi (bkz.
                    // `IngredientsScanView.swift`'teki `onCapture`): çekilen fotoğraf
                    // doğrudan `IngredientsScanViewModel.recognizeText(from:)`'a gider.
                    let scanViewModel = viewModel.makeIngredientsScanViewModel()
                    scanViewModel.recognizeText(from: data)
                    directIngredientsScanViewModel = scanViewModel
                }
            )
        }
        // İKİ AYRI `.sheet`: tek bir `.sheet(item:)` üzerinden iki farklı içerik (elle giriş /
        // sonuç) göstermek, sheet zaten açıkken item'ın değerini değiştirmeye dayanıyordu; bu,
        // gözlemle doğrulandığı üzere SwiftUI'da güvenilir çalışmıyordu (aynı sheet açık kalıp
        // eski içeriği göstermeye devam ediyordu, kullanıcı elle kapatana kadar yeni içerik hiç
        // görünmüyordu). Ayrı `.sheet` kullanmak `CameraScanView`'ın `fullScreenCover`+bu sheet
        // arasındaki (zaten çalışan) ilişkiyle aynı deseni kurar: biri kapanırken diğeri açılmak
        // istiyorsa sistem bunu kendiliğinden sırayla yapar.
        .sheet(isPresented: $isShowingManualEntrySheet, onDismiss: {
            if pendingManualSearch {
                pendingManualSearch = false
                viewModel.search()
            }
        }) {
            manualEntrySheetContent
        }
        .sheet(isPresented: resultSheetPresented) {
            resultSheetContent
        }
    }

    // MARK: - Başlangıç ekranı

    private var homeContent: some View {
        ScrollView {
            VStack(spacing: 28) {
                profileSummaryBar

                ScanHeroIllustration()
                    .padding(.top, 8)

                VStack(spacing: 10) {
                    Text("Ürünü tara")
                        .font(.title2.bold())
                    Text("Barkodu okut ya da içindekiler yazısının fotoğrafını çek.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Button {
                        cameraPresentation = .barcode
                    } label: {
                        Text("Taramaya başla")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 36)
                            .padding(.vertical, 14)
                            .background(Color(hex: 0x2F7A57), in: Capsule())
                    }
                    .padding(.top, 6)

                    HStack(spacing: 20) {
                        Button("Barkodu elle gir") {
                            isShowingManualEntrySheet = true
                        }
                        Button("İçindekileri fotoğrafla") {
                            cameraPresentation = .ingredients
                        }
                    }
                    .font(.footnote.bold())
                    .foregroundStyle(Color(hex: 0x2F7A57))
                    .padding(.top, 4)
                }
                .multilineTextAlignment(.center)

                infoCardsRow
            }
            .padding()
        }
        .background(
            Color(.systemGroupedBackground)
                .overlay(Color(hex: 0x2F7A57).opacity(0.06))
        )
    }

    private var profileSummaryBar: some View {
        HStack {
            Text(profileSummaryText)
                .font(.footnote.bold())
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer()

            Button("Düzenle", action: onGoToProfile)
                .font(.footnote.bold())
                .foregroundStyle(Color(hex: 0x2F7A57))
        }
    }

    private var profileSummaryText: String {
        (profileViewModel.selectedAllergens.map(\.displayName) + profileViewModel.customTerms)
            .sorted()
            .joined(separator: ", ")
    }

    private var infoCardsRow: some View {
        HStack(spacing: 12) {
            infoCard(icon: "checkmark.shield", title: "Temkinli")
            infoCard(icon: "list.bullet", title: "14 alerjen")
            infoCard(icon: "bolt", title: "Saniyeler içinde")
        }
    }

    private func infoCard(icon: String, title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(Color(hex: 0x2F7A57))
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 4, y: 2)
    }

    private var manualEntrySheetContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "keyboard")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text("Barkodu elle gir")
                .font(.title3.bold())

            HStack {
                TextField("Barkod", text: $viewModel.barcode)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)

                Button("Ara") {
                    guard !viewModel.barcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    // Arama burada DEĞİL, sheet tamamen kapandıktan sonra (bkz. aşağıdaki
                    // `.sheet(isPresented:onDismiss:)`) başlatılır.
                    pendingManualSearch = true
                    isShowingManualEntrySheet = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isLoading)
            }
        }
        .padding()
        .presentationDetents([.height(220)])
    }

    // MARK: - Sonuç/bulunamadı/hata sheet'i

    /// `pendingIngredientsScanContext` doluyken sheet hiç gösterilmez: bu durumda outer
    /// `NavigationStack` zaten otomatik olarak `IngredientsScanView`'a geçiş yapıyor
    /// (bkz. yukarıdaki `navigationDestination(item:)`), kesin olmayan sonuç hiç görünmemeli.
    private var resultSheetShouldShow: Bool {
        viewModel.pendingIngredientsScanContext == nil && (
            viewModel.isLoading
            || viewModel.isProductNotFound
            || viewModel.errorMessage != nil
            || viewModel.result != nil
        )
    }

    /// Sonuç sheet'i artık elle giriş sheet'inden TAMAMEN ayrı bir `.sheet` (bkz. yukarısı).
    /// Kullanıcı sheet'i kendi kapatırsa (`newValue == false`) ve o anda hâlâ bir sonuç
    /// gösteriliyorsa `viewModel.reset()` çağrılır; "Barkodu Elle Gir" satırının (bulunamadı
    /// kartındaki) açık kalmaması için `isShowingManualEntry` de sıfırlanır.
    private var resultSheetPresented: Binding<Bool> {
        Binding(
            get: { resultSheetShouldShow },
            set: { newValue in
                guard !newValue, resultSheetShouldShow else { return }
                viewModel.reset()
                isShowingManualEntry = false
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
            .navigationTitle("Sonuç")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(item: $selectedAlternative) { product in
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

    /// Barkod hafızası yolunda (bkz. `SearchViewModel.search()`) alternatifler hiç
    /// istenmez: `alternatives` kalıcı olarak nil, `isLoadingAlternatives`/
    /// `alternativesLoadFailed` hep false kalır. Bu durumda bölüm (başlık dahil) hiç
    /// gösterilmez — "istendi ama boş döndü" (alternatives == []) durumundan farklı
    /// olarak burada gösterilecek anlamlı bir bilgi yok.
    private var alternativesWereRequested: Bool {
        viewModel.isLoadingAlternatives || viewModel.alternativesLoadFailed || viewModel.alternatives != nil
    }

    @ViewBuilder
    private var alternativesSection: some View {
        if alternativesWereRequested {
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
                        Text("Bu ürün için alternatif bulunamadı.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Seçtiğin hassasiyetlerin hiçbirini içermiyor.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        VStack(spacing: 0) {
                            ForEach(Array(alternatives.enumerated()), id: \.element.id) { index, alternative in
                                if index > 0 {
                                    Divider().padding(.leading, 70)
                                }
                                Button {
                                    selectedAlternative = alternative
                                } label: {
                                    alternativeRow(for: alternative)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }
    }

    private func alternativeRow(for product: Product) -> some View {
        HStack(spacing: 12) {
            ProductThumbnail(
                imageURL: product.imageURL,
                source: product.barcode.isEmpty ? .photo : .barcode
            )
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 8))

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
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

}

/// Ara ekranının başlangıç ekranındaki tek parça illüstrasyon: büyük soluk yeşil daire,
/// önünde barkod ikonlu beyaz kart, çevresinde tek SF Symbol'lü pastel "paket" şekilleri.
/// Stok fotoğraf/marka kullanmaz; ileride gerçek bir görselle değiştirilebilir.
private struct ScanHeroIllustration: View {
    private struct PackageItem {
        let icon: String
        let color: Color
        let angle: Double
        let offset: CGSize
    }

    private let packages: [PackageItem] = [
        PackageItem(icon: "waterbottle", color: .blue, angle: -12, offset: CGSize(width: -90, height: -40)),
        PackageItem(icon: "carrot", color: .orange, angle: 10, offset: CGSize(width: 85, height: -55)),
        PackageItem(icon: "fish", color: .teal, angle: -8, offset: CGSize(width: -95, height: 50)),
        PackageItem(icon: "birthday.cake", color: .pink, angle: 14, offset: CGSize(width: 90, height: 55)),
        PackageItem(icon: "leaf", color: .green, angle: 6, offset: CGSize(width: 0, height: -85))
    ]

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0x2F7A57).opacity(0.18))
                .frame(width: 220, height: 220)

            ForEach(packages, id: \.icon) { item in
                RoundedRectangle(cornerRadius: 18)
                    .fill(item.color.opacity(0.18))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: item.icon)
                            .font(.system(size: 22))
                            .foregroundStyle(item.color)
                    )
                    .rotationEffect(.degrees(item.angle))
                    .offset(item.offset)
                    .shadow(color: .black.opacity(0.06), radius: 4, y: 2)
            }

            RoundedRectangle(cornerRadius: 24)
                .fill(Color(.secondarySystemGroupedBackground))
                .frame(width: 120, height: 120)
                .overlay(
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 46, weight: .medium))
                        .foregroundStyle(Color(hex: 0x2F7A57))
                )
                .shadow(color: .black.opacity(0.08), radius: 10, y: 6)

            sparkle(offset: CGSize(width: -70, height: -90))
            sparkle(offset: CGSize(width: 75, height: -10))
            sparkle(offset: CGSize(width: -40, height: 95))
        }
        .frame(height: 260)
    }

    private func sparkle(offset: CGSize) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: 14))
            .foregroundStyle(Color(hex: 0x2F7A57).opacity(0.5))
            .offset(offset)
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
