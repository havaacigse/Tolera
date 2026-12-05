import SwiftUI

/// Küçük ürün resmi + isim + altında gri tarih satırı. `SearchView`'daki "Son taramalar"
/// bölümü ile `HistoryView`'daki geçmiş satırları ortak bu düzeni kullanır; her ikisi de
/// kendi ek bilgisini (durum/kaynak metni vb.) bu satırın etrafına kendisi ekler.
struct ScanThumbnailRow: View {
    let imageURL: URL?
    let title: String
    let dateText: String

    var body: some View {
        HStack(spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(dateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let imageURL {
            AsyncImage(url: imageURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                placeholderIcon
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            placeholderIcon
        }
    }

    private var placeholderIcon: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(.secondarySystemFill))
            .frame(width: 48, height: 48)
            .overlay {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
            }
    }
}

#Preview {
    List {
        ScanThumbnailRow(imageURL: nil, title: "Tam Yağlı Doğal Süt", dateText: "4 Ara 2026, 14:08")
        ScanThumbnailRow(imageURL: URL(string: "https://example.com/x.jpg"), title: "Örnek Ürün", dateText: "14:08")
    }
}
