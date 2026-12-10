import Foundation

enum ProductError: Error {
    case notFound
    case network
    case unknown
}

protocol ProductRepository {
    func product(barcode: String) async throws -> Product

    /// Aynı kategorideki ürünleri (popülerliğe göre) döndürür; verilen barkod hariç tutulur.
    func products(inCategory category: String, excludingBarcode barcode: String) async throws -> [Product]

    /// Verilen serbest metinle OFF'ta ürün adı arar (popülerliğe göre); verilen barkod
    /// hariç tutulur. Kategori yoksa veya kategorilerden hiç alternatif çıkmadıysa kullanılır.
    func products(matchingText text: String, excludingBarcode barcode: String) async throws -> [Product]
}
