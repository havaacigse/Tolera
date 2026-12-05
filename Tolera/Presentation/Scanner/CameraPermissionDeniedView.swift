import SwiftUI

/// Kamera izni reddedildiğinde veya kısıtlandığında gösterilir. Kullanıcıyı Ayarlar'a yönlendirir;
/// izin durumunu kendisi kontrol etmez — bkz. `CameraScanView`'daki `CameraPermission`.
struct CameraPermissionDeniedView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Kamera izni gerekli")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("Barkod ve içindekiler taraması için kameraya erişime izin ver.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Ayarlar'a Git") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 32)
    }
}

#Preview {
    CameraPermissionDeniedView()
}
