import Foundation

enum ProductError: Error {
    case notFound
    case network
    case unknown
}

protocol ProductRepository {
    func product(barcode: String) async throws -> Product

    /// Aynı kategorideki ürünleri (popülerliğe göre) döndürür; verilen barkod hariç tutulur.
    /// `isSatisfied`, her yeni ürün detayı geldiğinde o ana kadar toplanan ürünlerle çağrılır;
    /// `true` dönerse zaten yeterli aday bulunduğu için daha fazla detay isteği başlatılmaz
    /// (OFF'u gereksiz yere yormamak için) — sırada olan istekler yine de tamamlanır.
    /// `eliminatedByIngredientsText`, arama sonucundaki (doğrulanmış) içindekiler metniyle
    /// her aday için detay isteğinden ÖNCE çağrılır; `true` dönerse o aday için detay isteği
    /// hiç atılmaz. SADECE eleyebilir — metin boşsa çağrılmaz, nihai güvenlik kararı yine
    /// detaydan gelen tam veriyle `CheckProductUseCase`'de verilir.
    func products(inCategory category: String, excludingBarcode barcode: String, isSatisfied: @escaping ([Product]) -> Bool, eliminatedByIngredientsText: @escaping (String) -> Bool) async throws -> [Product]

    /// Verilen serbest metinle OFF'ta ürün adı arar (popülerliğe göre); verilen barkod
    /// hariç tutulur. Kategori yoksa veya kategorilerden hiç alternatif çıkmadıysa kullanılır.
    func products(matchingText text: String, excludingBarcode barcode: String, isSatisfied: @escaping ([Product]) -> Bool, eliminatedByIngredientsText: @escaping (String) -> Bool) async throws -> [Product]
}
