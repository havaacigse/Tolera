import Foundation

/// Barkod taramasından sonra kullanıcıyı doğrudan "İçindekileri Fotoğrafla" ekranına
/// yönlendirip yönlendirmeme kararını tek bir yerde toplar (bkz. `SearchViewModel`).
///
/// Yönlendirilir: ürün OFF'ta hiç bulunamadıysa, VEYA ürün bulundu ama içindekiler
/// metni boşsa, VEYA metin var ama dil anlaşılamadığı için sonuç "unknown" döndüyse.
/// Yönlendirilmez: kozmetik ürünse (henüz desteklenmiyor), kullanıcının profili boşsa
/// (önce profil uyarısı gösterilmeli, OCR'a gitmek anlamsız olur), VEYA "unknown" besin
/// değerleri tablosu/ürün adı çelişkisi/anlamsız metin/kategori çelişkisi kaynaklıysa (bkz.
/// `ProductCheckResult.isNutritionTableOnlyText`, `unconfirmedNameAllergens`,
/// `isMeaninglessIngredientsText`, `categoryAllergenConflict`) — bu durumlarda fotoğraf
/// çekmek sorunu çözmez, çünkü OFF'un metni zaten dolu, sadece yanlış/eksik; kullanıcı normal
/// sonuç ekranını ve "İçindekileri Fotoğrafla" butonunu görmeli.
enum IngredientsScanRedirectPolicy {
    static func shouldRedirectToIngredientsScan(
        isProductNotFound: Bool,
        result: ProductCheckResult?,
        isProfileEmpty: Bool
    ) -> Bool {
        guard !isProfileEmpty else { return false }

        if isProductNotFound { return true }

        guard let result, !result.isCosmeticNotSupported else { return false }

        if result.product.ingredientsText?.isEmpty ?? true { return true }

        guard !result.isNutritionTableOnlyText,
              result.unconfirmedNameAllergens.isEmpty,
              !result.isMeaninglessIngredientsText,
              result.categoryAllergenConflict == nil
        else { return false }

        // Bu noktada metin var, kozmetik değil, profil boş değil, besin tablosu/ad çelişkisi/
        // anlamsız metin/kategori çelişkisi de değil: kalan tek "unknown" sebebi dil
        // anlaşılamaması olabilir (bkz. `IngredientAllergenDetector`).
        return result.status == .unknown
    }
}
