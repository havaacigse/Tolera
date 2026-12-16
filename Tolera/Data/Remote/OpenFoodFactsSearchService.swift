import Foundation

/// Arama sonucundaki tek bir adayın barkodu ve (varsa) içindekiler metni. `ingredientsText`/
/// `ingredientsTextTr`, doğrulanmış, search-a-licious'un güvenilir döndürdüğü iki alandır;
/// `ProductRepositoryImpl` bunu detay isteği atmadan ÖNCE bir ön eleme için kullanır.
struct OFFSearchCandidate {
    let barcode: String
    let ingredientsText: String?
    let ingredientsTextTr: String?
}

/// OFF'un search-a-licious arama API'sini (dünya genelinde farklı bir host:
/// search.openfoodfacts.org) kategoriye göre ürün aramak için kullanır.
/// `allergens_tags`/`categories_tags`/`brands` gibi alanları güvenilir dönmediğinden
/// (bkz. doğrulama notları) bunlar istenmez; tam veri `OpenFoodFactsService` ile tamamlanır.
final class OpenFoodFactsSearchService {
    private let baseURL: String
    private let session: URLSession

    init(baseURL: String = "https://search.openfoodfacts.org", session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Türkiye'de satılan, verilen kategorideki, içindekiler metni dolu olduğu işaretli
    /// ("en:ingredients-completed") ürünlerin barkodlarını popülerliğe göre sıralı döndürür.
    /// Bu filtre, detay isteklerini boşa harcamamak için içindekiler metni olmayan
    /// ürünleri daha arama aşamasında eler (sonra zaten `unknown` sayılıp önerilmeyeceklerdi).
    func searchBarcodes(category: String, pageSize: Int) async throws -> [OFFSearchCandidate] {
        try await search(
            query: "countries:\"en:turkey\" AND categories:\"\(category)\" AND states:\"en:ingredients-completed\"",
            pageSize: pageSize
        )
    }

    /// Kategori yoksa veya kategorilerden hiç güvenli alternatif çıkmadıysa, ürün adındaki
    /// (marka hariç) son anlamlı kelimeyle serbest metin araması yapar.
    func searchBarcodes(text: String, pageSize: Int) async throws -> [OFFSearchCandidate] {
        try await search(
            query: "\(text) AND countries:\"en:turkey\" AND states:\"en:ingredients-completed\"",
            pageSize: pageSize
        )
    }

    private func search(query: String, pageSize: Int) async throws -> [OFFSearchCandidate] {
        var components = URLComponents(string: baseURL + "/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "sort_by", value: "popularity_key"),
            URLQueryItem(name: "fields", value: "code,ingredients_text,ingredients_text_tr")
        ]

        guard let url = components?.url else {
            throw OFFServiceError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.setValue("Tolera/0.1 (iOS; bitirme projesi)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw OFFServiceError.network(error)
        }

        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            throw OFFServiceError.invalidResponse
        }

        let decoded: OFFCategorySearchResponseDTO
        do {
            decoded = try JSONDecoder().decode(OFFCategorySearchResponseDTO.self, from: data)
        } catch {
            throw OFFServiceError.decoding(error)
        }

        return decoded.hits.compactMap { hit in
            guard let code = hit.code else { return nil }
            return OFFSearchCandidate(barcode: code, ingredientsText: hit.ingredientsText, ingredientsTextTr: hit.ingredientsTextTr)
        }
    }
}
