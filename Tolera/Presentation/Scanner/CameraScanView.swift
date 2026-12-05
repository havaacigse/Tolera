import AVFoundation
import SwiftData
import SwiftUI

/// Ara ekranının kamera öncelikli ana gövdesi. Barkod modunda tam ekran canlı barkod
/// taraması gösterir (bkz. `BarcodeScannerView`, zaten çalışan `DataScannerViewController`
/// sarmalayıcısı); üstte yarı saydam profil şeridi, ortada #2F7A57 renkli köşeli çerçeve
/// overlay'i vardır. Profil boşsa kamera hiç açılmaz. Arama mantığı değişmeden
/// `SearchViewModel.handleScannedBarcode` üzerinden çalışır.
struct CameraScanView: View {
    @State private var viewModel: SearchViewModel
    @State private var profileViewModel: ProfileViewModel
    @State private var cameraAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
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
        Group {
            if isProfileEmpty {
                EmptyProfileNotice(onGoToProfile: onGoToProfile)
            } else if cameraAuthorizationStatus == .denied || cameraAuthorizationStatus == .restricted {
                CameraPermissionDeniedView()
            } else if !BarcodeScannerView.isAvailable {
                cameraUnavailableNotice
            } else {
                barcodeCameraContent
            }
        }
        .onAppear(perform: requestCameraAuthorizationIfNeeded)
    }

    private var barcodeCameraContent: some View {
        ZStack {
            BarcodeScannerView { code in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                viewModel.handleScannedBarcode(code)
            }
            .ignoresSafeArea()

            VStack {
                profileSummaryBar
                Spacer()
                ScanCornerFrame()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 260, height: 160)
                Spacer()
                Spacer()
            }
            .padding()
        }
    }

    private var profileSummaryBar: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Hassasiyetlerim")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                Text(profileSummaryText)
                    .font(.footnote.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }

            Spacer()

            Button("Düzenle", action: onGoToProfile)
                .font(.footnote.bold())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
    }

    private var profileSummaryText: String {
        (profileViewModel.selectedAllergens.map(\.displayName) + profileViewModel.customTerms)
            .sorted()
            .joined(separator: ", ")
    }

    private var cameraUnavailableNotice: some View {
        VStack(spacing: 12) {
            Image(systemName: "barcode.viewfinder")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Bu cihazda kamera ile barkod tarama kullanılamıyor.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }

    private func requestCameraAuthorizationIfNeeded() {
        guard cameraAuthorizationStatus == .notDetermined else { return }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                cameraAuthorizationStatus = granted ? .authorized : .denied
            }
        }
    }
}

/// Dört köşede L şeklinde çizgilerden oluşan tarama çerçevesi; kamera görüntüsünün
/// üstüne overlay olarak çizilir, kendisi hiçbir dokunma/tarama mantığına katılmaz.
private struct ScanCornerFrame: Shape {
    var cornerLength: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let corners: [(point: CGPoint, horizontal: CGFloat, vertical: CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.minY), 1, 1),
            (CGPoint(x: rect.maxX, y: rect.minY), -1, 1),
            (CGPoint(x: rect.minX, y: rect.maxY), 1, -1),
            (CGPoint(x: rect.maxX, y: rect.maxY), -1, -1)
        ]

        for corner in corners {
            path.move(to: CGPoint(x: corner.point.x + corner.horizontal * cornerLength, y: corner.point.y))
            path.addLine(to: corner.point)
            path.addLine(to: CGPoint(x: corner.point.x, y: corner.point.y + corner.vertical * cornerLength))
        }

        return path
    }
}

#Preview {
    let productRepository = ProductRepositoryImpl()
    let checkProductUseCase = CheckProductUseCase()
    let profileRepository = UserProfileRepositoryImpl()
    let modelContainer = try! ModelContainer(
        for: SavedIngredientsTextModel.self, ScanHistoryEntryModel.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    CameraScanView(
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
