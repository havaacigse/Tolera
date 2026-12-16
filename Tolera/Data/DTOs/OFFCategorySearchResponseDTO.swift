import Foundation

/// OFF search-a-licious API'sinin kategori arama cevabı. `allergens_tags`/`categories_tags`
/// gibi alanları güvenilir biçimde döndürmediği için ürünün tam verisi ayrıca ürün detayı
/// endpoint'inden çekilir (bkz. `OpenFoodFactsSearchService`); sadece `ingredients_text`/
/// `ingredients_text_tr` (doğrulanmış, güvenilir dönen alanlar) ön eleme için okunur.
struct OFFCategorySearchResponseDTO: Decodable {
    let hits: [Hit]

    struct Hit: Decodable {
        let code: String?
        let ingredientsText: String?
        let ingredientsTextTr: String?

        enum CodingKeys: String, CodingKey {
            case code
            case ingredientsText = "ingredients_text"
            case ingredientsTextTr = "ingredients_text_tr"
        }
    }
}
