import SwiftUI

/// Ürün fotoğrafı yokken ya da yüklenemediğinde (yükleme sırasında da) gösterilen yedek
/// görünüm: `#2F7A57`'nin açık tonu zemin üzerinde, ürünün nereden geldiğine göre değişen
/// bir SF Symbol. `ProductResultView`, `SearchView`'daki alternatif satırları ve
/// `ScanThumbnailRow` (Geçmiş listesi) aynı görünümü paylaşır.
struct ProductThumbnailPlaceholder: View {
    enum Source {
        /// Barkodla (Open Food/Beauty Facts) gelen ürün.
        case barcode
        /// Ambalaj fotoğrafından (OCR) okunan ürün.
        case photo

        var systemImage: String {
            switch self {
            case .barcode: return "shippingbox.fill"
            case .photo: return "doc.text.viewfinder"
            }
        }
    }

    let source: Source

    var body: some View {
        Rectangle()
            .fill(Color(hex: 0x2F7A57).opacity(0.14))
            .overlay {
                Image(systemName: source.systemImage)
                    .foregroundStyle(Color(hex: 0x2F7A57))
            }
    }
}

/// `imageURL` varsa yükler; yoksa ya da yükleme başarısız olursa (ikisinde de aynı yedek
/// görünüm) `ProductThumbnailPlaceholder` gösterir. Boyut/köşe yuvarlama çağıran tarafından
/// (`.frame`/`.clipShape`) belirlenir.
struct ProductThumbnail: View {
    let imageURL: URL?
    let source: ProductThumbnailPlaceholder.Source

    var body: some View {
        if let imageURL {
            AsyncImage(url: imageURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ProductThumbnailPlaceholder(source: source)
            }
        } else {
            ProductThumbnailPlaceholder(source: source)
        }
    }
}
