import Foundation

/// OCR ile okunan ambalaj metninden "içindekiler" bölümünü ayıklar: başlık öncesi
/// (marka/logo gibi gürültü) ve "besin değerleri" gibi sonraki bölümler elenir.
/// Başlık bulunamazsa metnin tamamı döner.
enum IngredientsSectionExtractor {
    private static let startMarkerPatterns = ["icindekiler", "bilesenler", "ingredients"]
    private static let endMarkerPatterns = ["besin\\s+degerleri", "beslenme\\s+bilgisi", "enerji", "nutrition"]

    /// Besin değerleri tablosuna özgü işaretler. OFF'ta `ingredients_text` alanına yanlışlıkla
    /// gerçek içindekiler yerine bu tablo girilmiş olabilir ("Mis Süt" barkodu 8682214709393'te
    /// gözlemlendi: metin dolu ama "ENERJİ VE BESİN ÖĞELERİ Enerji (kJ/kcal) ..." şeklinde).
    /// Bu işaretlerden en az ikisi birden geçmesi, metnin güvenilir bir içindekiler listesi
    /// olmadığına işarettir (bkz. `CheckProductUseCase.nutritionTableMarkerCount` kullanımı).
    private static let nutritionTableMarkerPatterns = [
        "enerji", "kcal", "kj", "karbonhidrat", "besin\\s+ogeleri", "doymus\\s+yag", "protein"
    ]

    private static let trimCharacterSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":-"))

    static func extract(from text: String) -> String {
        let normalizedText = fold(text)
        let characters = Array(text)

        var startOffset = 0
        if let range = firstMatchCharacterRange(for: startMarkerPatterns, in: normalizedText) {
            startOffset = min(range.upperBound, characters.count)
        }

        var endOffset = characters.count
        if let range = firstMatchCharacterRange(for: endMarkerPatterns, in: normalizedText, searchingFrom: startOffset) {
            endOffset = max(range.lowerBound, startOffset)
        }

        guard startOffset < endOffset else {
            return text.trimmingCharacters(in: trimCharacterSet)
        }

        return String(characters[startOffset..<endOffset]).trimmingCharacters(in: trimCharacterSet)
    }

    /// Metinde "içindekiler"/"bileşenler"/"ingredients" başlığı var mı? `extract` başlık
    /// bulunamazsa metnin tamamını döndürdüğü için (gürültü metni de dahil), bu bilgi ayrıca
    /// saklanmalı: başlıksız bir metin (ör. sadece üretim yeri/adres) yanlışlıkla "safe"
    /// sayılmasın diye çağıran taraf (bkz. `CheckIngredientsTextUseCase`) bunu kullanır.
    static func headingFound(in text: String) -> Bool {
        firstMatchCharacterRange(for: startMarkerPatterns, in: fold(text)) != nil
    }

    /// Metinde kaç FARKLI besin değerleri tablosu işareti (enerji, kcal, karbonhidrat vb.)
    /// geçtiğini sayar (bkz. `nutritionTableMarkerPatterns`).
    static func nutritionTableMarkerCount(in text: String) -> Int {
        let normalizedText = fold(text)
        return nutritionTableMarkerPatterns.filter {
            firstMatchCharacterRange(for: [$0], in: normalizedText) != nil
        }.count
    }

    /// Metindeki rakam karakterlerinin, boşluk olmayan karakterlere oranı (0...1). Barkod/
    /// ağırlık damgası gibi anlamsız metinlerde bu oran yüksek olur (bkz. `CheckProductUseCase`).
    static func digitRatio(in text: String) -> Double {
        let nonSpace = text.filter { !$0.isWhitespace }
        guard !nonSpace.isEmpty else { return 0 }
        let digitCount = nonSpace.filter(\.isNumber).count
        return Double(digitCount) / Double(nonSpace.count)
    }

    /// Metindeki, en az 3 harf içeren (gerçek bir kelime olma ihtimali yüksek) kelimeleri
    /// sırayla döndürür. Tek harfli/kısa parçalar (rakam, birim, noktalama) sayılmaz.
    static func meaningfulWords(in text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .filter { $0.filter(\.isLetter).count >= 3 }
    }

    private static let asciiFoldMap: [Character: Character] = [
        "ı": "i", "İ": "i", "I": "i",
        "ğ": "g", "Ğ": "g",
        "ş": "s", "Ş": "s",
        "ç": "c", "Ç": "c",
        "ö": "o", "Ö": "o",
        "ü": "u", "Ü": "u"
    ]

    /// Türkçe karakter eksik/hatalı OCR çıktılarında da başlık eşleşsin diye
    /// ı/İ/I → i, ğ/ş/ç/ö/ü varyantlarını ortak forma indirger ve küçük harfe çevirir.
    private static func fold(_ text: String) -> String {
        String(text.map { asciiFoldMap[$0] ?? Character(String($0).lowercased()) })
    }

    private static func firstMatchCharacterRange(
        for patterns: [String],
        in normalizedText: String,
        searchingFrom startOffset: Int = 0
    ) -> Range<Int>? {
        guard let searchStartIndex = normalizedText.index(
            normalizedText.startIndex, offsetBy: startOffset, limitedBy: normalizedText.endIndex
        ) else { return nil }

        let searchRange = NSRange(searchStartIndex..., in: normalizedText)
        var best: Range<Int>?

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: "\\b" + pattern + "\\b") else { continue }
            guard let match = regex.firstMatch(in: normalizedText, range: searchRange) else { continue }
            guard let swiftRange = Range(match.range, in: normalizedText) else { continue }

            let lower = normalizedText.distance(from: normalizedText.startIndex, to: swiftRange.lowerBound)
            let upper = normalizedText.distance(from: normalizedText.startIndex, to: swiftRange.upperBound)

            if best == nil || lower < best!.lowerBound {
                best = lower..<upper
            }
        }
        return best
    }
}
