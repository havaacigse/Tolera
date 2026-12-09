import AVFoundation
import SwiftData
import SwiftUI

enum ScanMode: CaseIterable, Identifiable {
    case barcode
    case ingredients
    case manualEntry

    var id: String {
        switch self {
        case .barcode: return "barcode"
        case .ingredients: return "ingredients"
        case .manualEntry: return "manualEntry"
        }
    }

    var icon: String {
        switch self {
        case .barcode: return "barcode.viewfinder"
        case .ingredients: return "text.viewfinder"
        case .manualEntry: return "keyboard"
        }
    }

    var label: String {
        switch self {
        case .barcode: return "Barkod"
        case .ingredients: return "İçindekiler"
        case .manualEntry: return "Elle gir"
        }
    }
}

/// Ara ekranının kamera öncelikli ekranı: açık (systemGroupedBackground) zemin üzerinde
/// yuvarlak köşeli, kırpılmış küçük bir kamera kartı (bkz. `BarcodeScannerView`,
/// `LiveContentCapturePreview`), dışında boşluklu ince #2F7A57 köşe çerçevesi, altında
/// Barkod/İçindekiler kutu geçişi ve 3'lü alt buton sırası (elle gir, çekim, flaş) vardır.
/// Her zaman `SearchView` tarafından `.fullScreenCover` ile açılır; kapat (X) ve okuma/çekim
/// sonrası `dismiss()` ile kapanır, sonucu her zaman `SearchView`'daki mevcut mekanizmalar
/// (sonuç sheet'i / içindekiler push'u) gösterir. Barkod arama mantığı
/// `SearchViewModel.handleScannedBarcode` üzerinden, değişmeden çalışır.
struct CameraScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: SearchViewModel
    @State private var cameraAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var mode: ScanMode
    @State private var captureTrigger = false
    @State private var isFlashOn = false
    private let onCaptureIngredientsPhoto: (Data) -> Void

    init(
        viewModel: SearchViewModel,
        initialMode: ScanMode,
        onCaptureIngredientsPhoto: @escaping (Data) -> Void
    ) {
        _viewModel = State(initialValue: viewModel)
        _mode = State(initialValue: initialMode)
        self.onCaptureIngredientsPhoto = onCaptureIngredientsPhoto
    }

    var body: some View {
        Group {
            if cameraAuthorizationStatus == .denied || cameraAuthorizationStatus == .restricted {
                CameraPermissionDeniedView()
            } else {
                scannerLayout
            }
        }
        .onAppear(perform: requestCameraAuthorizationIfNeeded)
    }

    private var scannerLayout: some View {
        VStack(spacing: 16) {
            topBar
            Spacer()
            if mode == .manualEntry {
                manualEntryCard
            } else {
                frameArea
            }
            Spacer()
            modeSwitcher
            bottomButtonsRow
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var topBar: some View {
        ZStack {
            Text("Tara")
                .font(.headline)

            HStack {
                closeButton
                Spacer()
            }
        }
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .background(Color(.secondarySystemGroupedBackground), in: Circle())
        }
    }

    private var frameArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color.black)
                .frame(width: 280, height: 280)

            frameContent
                .frame(width: 280, height: 280)
                .clipShape(RoundedRectangle(cornerRadius: 24))

            ScanCornerFrame()
                .stroke(Color(hex: 0x2F7A57), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .frame(width: 312, height: 312)

            if mode == .barcode {
                Rectangle()
                    .fill(Color(hex: 0x2F7A57))
                    .frame(width: 220, height: 2)
            }
        }
    }

    @ViewBuilder
    private var frameContent: some View {
        switch mode {
        case .barcode:
            if BarcodeScannerView.isAvailable {
                BarcodeScannerView { code in
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    viewModel.handleScannedBarcode(code)
                    dismiss()
                }
            } else {
                frameplaceholder(icon: "barcode.viewfinder")
            }
        case .ingredients:
            if LiveContentCapturePreview.isAvailable {
                LiveContentCapturePreview(captureTrigger: $captureTrigger) { data in
                    onCaptureIngredientsPhoto(data)
                    dismiss()
                }
            } else {
                frameplaceholder(icon: "text.viewfinder")
            }
        case .manualEntry:
            EmptyView()
        }
    }

    private func frameplaceholder(icon: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 48))
            .foregroundStyle(.white.opacity(0.25))
    }

    private var manualEntryCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "keyboard")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Barkodu elle gir")
                .font(.title3.bold())

            HStack {
                TextField("Barkod", text: $viewModel.barcode)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)

                Button("Ara") {
                    // Barkod okununca olduğu gibi (bkz. `BarcodeScannerView` kapanışı): arama
                    // başlatılır başlatılmaz kamera kapanır ki sonuç `SearchView`'ın sheet'i
                    // (fullScreenCover'ın arkasında kalmadan) hemen görünsün.
                    viewModel.search()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isLoading)
            }
            .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var modeSwitcher: some View {
        HStack(spacing: 8) {
            ForEach([ScanMode.barcode, .ingredients], id: \.self) { candidate in
                Button {
                    mode = candidate
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: candidate.icon)
                            .font(.system(size: 18))
                        Text(candidate.label)
                            .font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundStyle(mode == candidate ? Color(hex: 0x2F7A57) : Color.primary)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(mode == candidate ? Color(hex: 0x2F7A57) : .clear, lineWidth: 2)
                    )
                }
            }
        }
    }

    private var bottomButtonsRow: some View {
        HStack {
            circleButton(icon: "keyboard") {
                mode = .manualEntry
            }
            Spacer()
            if mode == .ingredients {
                captureButton
            } else {
                // Barkod modunda çekim butonu tamamen gizlenir; sol/sağ buton
                // konumlarının kaymaması için aynı boyutta görünmez bir yer tutucu.
                Color.clear.frame(width: 72, height: 72)
            }
            Spacer()
            circleButton(icon: isFlashOn ? "bolt.fill" : "bolt.slash", tinted: isFlashOn) {
                toggleFlash()
            }
        }
    }

    private func circleButton(icon: String, tinted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(tinted ? Color(hex: 0x2F7A57) : Color.primary)
                .frame(width: 52, height: 52)
                .background(Color(.secondarySystemGroupedBackground), in: Circle())
        }
    }

    private var captureButton: some View {
        Button {
            captureTrigger = true
        } label: {
            Circle()
                .fill(Color(hex: 0x2F7A57))
                .frame(width: 72, height: 72)
                .overlay {
                    Circle()
                        .stroke(.white, lineWidth: 3)
                        .padding(4)
                }
        }
    }

    private func toggleFlash() {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = isFlashOn ? .off : .on
            isFlashOn.toggle()
            device.unlockForConfiguration()
        } catch {
            // Flaş bu cihazda değiştirilemedi; sessizce yok sayılır.
        }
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

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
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
        initialMode: .barcode,
        onCaptureIngredientsPhoto: { _ in }
    )
}
