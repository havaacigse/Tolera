import SwiftUI

/// Profilde hiç seçili alerjen/özel terim yokken gösterilir. `CameraScanView` (kamera
/// hiç açılmadan önce) ve `SearchView` (arama sonucu `isProfileEmpty` döndüğünde) aynı
/// görünümü paylaşır.
struct EmptyProfileNotice: View {
    let onGoToProfile: () -> Void

    var body: some View {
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
}

#Preview {
    EmptyProfileNotice(onGoToProfile: {})
}
