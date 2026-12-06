import AVFoundation
import SwiftUI
import UIKit

/// AVCaptureSession tabanlı canlı kamera önizlemesi. `CameraCaptureView` (bkz.
/// `UIImagePickerController` sarmalayıcısı, tek kare fotoğraf için hâlâ kullanılıyor)
/// kendi tam ekran sistem arayüzünü getirdiğinden `CameraScanView`'ın özel mod
/// geçişi/çekim butonu chrome'unun üstüne koyulamıyordu; bu view sadece ham canlı
/// görüntüyü verir, geri kalan arayüz `CameraScanView` tarafından eklenir.
struct LiveContentCapturePreview: UIViewControllerRepresentable {
    @Binding var captureTrigger: Bool
    let onCapture: (Data) -> Void

    static var isAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    func makeUIViewController(context: Context) -> LiveCaptureViewController {
        let controller = LiveCaptureViewController()
        controller.onCapture = onCapture
        return controller
    }

    func updateUIViewController(_ uiViewController: LiveCaptureViewController, context: Context) {
        uiViewController.onCapture = onCapture
        guard captureTrigger else { return }
        uiViewController.capturePhoto()
        DispatchQueue.main.async { captureTrigger = false }
    }
}

final class LiveCaptureViewController: UIViewController {
    var onCapture: ((Data) -> Void)?

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    /// Simülatörde gerçek kamera donanımı olmadığından `device`/`input` burada nil
    /// döner; bu durumda sessizce siyah ekran kalır (gerçek cihazda canlı görüntü akar).
    private func configureSession() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return }

        session.beginConfiguration()
        session.sessionPreset = .photo
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        previewLayer = layer

        let session = self.session
        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }

    func capturePhoto() {
        guard session.isRunning else { return }
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    deinit {
        session.stopRunning()
    }
}

extension LiveCaptureViewController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation() else { return }
        onCapture?(data)
    }
}
