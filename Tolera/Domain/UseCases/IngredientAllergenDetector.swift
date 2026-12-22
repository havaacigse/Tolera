import Foundation
import NaturalLanguage

/// İçindekiler metnini analiz edip alerjenleri "gerçek içerik" (contains) ve
/// "eser miktar" (mayContain) olarak ayıran kural tabanlı, deterministik dedektör.
/// Anahtar kelime/istisna/izinli kelime listeleri için bkz. `AllergenKeywords`.
struct IngredientAllergenDetector {
    private struct PartDetection {
        let contains: Set<Allergen>
        let mayContain: Set<Allergen>
        /// Her alerjen için onu tetikleyen metin parçası (ör. .gluten → "buğday unu").
        let reasons: [Allergen: String]
    }

    /// Bir cümle parçasının başlangıç ifadesine göre ikiye bölünmüş hali
    /// (ör. "eser miktarda X" → öncesi/sonrası).
    private enum PartKind {
        case leadingMarker(before: String, after: String)
        case remainder(String)
    }

    // NLLanguageRecognizer çok kısa metinlerde (tek kelime, "mayonez" gibi) güvenilir
    // değildir; bu uzunluğun altındaki metinler NLLanguageRecognizer yerine bilinen
    // kelime kontrolünden geçer (bkz. `hasKnownWord`).
    private let minimumLengthForLanguageDetection = 20

    // Latin dışı alfabeler: uzunluktan bağımsız olarak doğrudan "anlaşılamadı" sayılır.
    private static let nonLatinScriptRanges: [ClosedRange<UInt32>] = [
        0x0370...0x03FF,   // Yunan
        0x0400...0x04FF,   // Kiril
        0x0500...0x052F,   // Kiril eki
        0x0590...0x05FF,   // İbranice
        0x0600...0x06FF,   // Arapça
        0x0750...0x077F,   // Arapça eki
        0x3040...0x309F,   // Hiragana
        0x30A0...0x30FF,   // Katakana
        0x4E00...0x9FFF,   // CJK (Çince/Japonca/Korece ideogramları)
        0xAC00...0xD7A3    // Hangul
    ]

    /// "hindistan ceviz" kökü + ardından gelen (varsa) Türkçe ek harfleri, kelimenin sonuna
    /// kadar — bkz. `applyExceptionsAndSpecialPhrases`.
    private static let coconutInflectedFormRegex = try? NSRegularExpression(pattern: "\\bhindistan\\s+ceviz\\p{L}*")

    private static func removingCoconutInflectedForm(from text: String) -> String {
        guard let regex = coconutInflectedFormRegex else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
    }

    /// "kekik" (kekik baharatı) kökü + ardından gelen (varsa) Türkçe ek harfleri, kelimenin
    /// sonuna kadar — bkz. `applyExceptionsAndSpecialPhrases`. "[kğ]" ikisi de aranır çünkü
    /// ünlüyle başlayan ek geldiğinde Türkçe ünsüz yumuşaması oluşur ("kekik" + "i" → "kekiği",
    /// k→ğ); literal "kekik" string'i bu yumuşamış hali atlıyordu ("izmir kekiği" gibi gerçek
    /// bir yanlış alarmdan sonra eklendi). "keki" (4 harf, 5. harf yok) hiç eşleşmez, böylece
    /// tek başına "kek"/"keki"/"kekli" gluten anahtar kelimesi olarak kalmaya devam eder.
    private static let kekikInflectedFormRegex = try? NSRegularExpression(pattern: "\\bkeki[kğ]\\p{L}*")

    private static func removingKekikInflectedForm(from text: String) -> String {
        guard let regex = kekikInflectedFormRegex else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
    }

    // MARK: - Ana akış

    /// Sırasıyla: (1) normalize, (2-3) parçalara bölüp anahtar kelimelerle eşleştirme,
    /// (4) birleştirme, (5) dil kontrolü — ama SADECE hiç alerjen bulunamadıysa.
    /// Temkinli ilke: dil kontrolü sadece "hiçbir şey bulunamadı" sonucunu "safe" yerine
    /// "unknown" yapmak içindir; alerjen zaten eşleştiyse (ör. kısa, marka adı ağırlıklı bir
    /// OCR metninde NLLanguageRecognizer'ın metni yanlış dil sanması gibi durumlarda) bu
    /// sonucu asla ezmez. Gerçek cihazda "BİRŞAH YOĞURT..." gibi metinlerde yaşanan bir
    /// hatadan sonra bu sıralamaya geçildi.
    func detect(in text: String) -> IngredientDetectionResult {
        let normalizedText = normalize(text)

        let parts = splitIntoParts(normalizedText)
        let partDetections = parts.map(classifyAndMatch)
        let combined = combine(partDetections)

        guard combined.contains.isEmpty, combined.mayContain.isEmpty else {
            return combined
        }

        guard isSupportedLanguage(normalizedText) else {
            return IngredientDetectionResult(contains: [], mayContain: [], isUnrecognizedLanguage: true, reasons: [:])
        }

        return combined
    }

    /// Ham OCR metninin HER YERİNDE (içindekiler listesi penceresinin dışında da) geçen
    /// alerjen uyarı cümlelerini tarar. `IngredientsSectionExtractor`, "içindekiler...besin
    /// değerleri" aralığının dışında kalan metni kestiği için `detect(in:)` bu kısmı hiç
    /// görmez — ama gerçek etiketlerde "Alerjen uyarısı: X içerebilir" ya da "X ve Y işlenen
    /// tesiste üretilmiştir" gibi uyarılar içindekiler listesinden ÖNCE veya besin tablosundan
    /// SONRA yazılabiliyor. Bu, ayrı bir tarama gerektirir (kesilmemiş tam metin üzerinde).
    /// Temkinli ilke: çapraz bulaşma/ihtimal ifadesi (`warningSentenceTraceStrengthPhrases`)
    /// varsa eser miktar; yoksa (sadece "içerir"/"alerjen" gibi daha kesin/belirsiz bir
    /// tetikleyici varsa) içerik sayılır — belirsizlikte her zaman daha temkinli seçilir.
    ///
    /// Tetikleyici arama CÜMLE SEVİYESİNDE yapılır (virgülle bölünmez): "Fındık, badem, süt
    /// ve susam içerebilir." gibi bir listede fiil sonda olsa da liste TAMAMINI kapsar — eğer
    /// tetikleyici her virgülle ayrılmış ifadeye ayrı ayrı arasaydı, fiili taşımayan ilk
    /// ifadeler (fındık, badem) atlanırdı (gerçek bir kaçırma riski, test edilip bulundu).
    /// Olumsuzlama ("içermez") ise SADECE virgülle ayrılmış kendi ifadesini etkiler: "Gluten
    /// içermez, fındık içerebilir." cümlesinde gluten hariç tutulur ama fındık uyarısı etkilenmez
    /// — bu yüzden olumsuzlama kontrolü ayrıca ifade (clause) seviyesinde yapılır. Mevcut
    /// dedektörün istisna/özel ifade ayıklaması (`applyExceptionsAndSpecialPhrases`) her
    /// ifadeye uygulanır ki "hindistan cevizi" gibi istisnalar ve "glutensiz X" çapraz bulaşma
    /// kuralı burada da tutarlı çalışsın.
    func detectWarningSentences(in text: String) -> IngredientDetectionResult {
        let normalizedText = normalize(text)
        let sentences = splitIntoParts(normalizedText)

        var contains: Set<Allergen> = []
        var mayContain: Set<Allergen> = []
        var reasons: [Allergen: String] = [:]

        for sentence in sentences {
            let hasTraceStrengthPhrase = AllergenKeywords.warningSentenceTraceStrengthPhrases.contains {
                TurkishWordMatcher.matchesWordStart(keyword: $0, in: sentence)
            }
            let hasAdditionalTrigger = AllergenKeywords.warningSentenceAdditionalTriggerPhrases.contains {
                TurkishWordMatcher.matchesWordStart(keyword: $0, in: sentence)
            }
            guard hasTraceStrengthPhrase || hasAdditionalTrigger else { continue }

            for clause in sentence.components(separatedBy: ",") {
                let (cleanedClause, forcedTrace, forcedTraceReasons) = applyExceptionsAndSpecialPhrases(to: clause)

                let isNegated = AllergenKeywords.warningSentenceNegationPhrases.contains {
                    TurkishWordMatcher.matchesWordStart(keyword: $0, in: cleanedClause)
                }
                guard !isNegated else { continue }

                let reasonText = "Etiketin başka bir yerinde: \(clause.trimmingCharacters(in: .whitespaces))"

                let allergensInClause = findAllergens(in: cleanedClause)
                if !allergensInClause.isEmpty {
                    if hasTraceStrengthPhrase {
                        mayContain.formUnion(allergensInClause)
                    } else {
                        contains.formUnion(allergensInClause)
                    }
                    for allergen in allergensInClause where reasons[allergen] == nil {
                        reasons[allergen] = reasonText
                    }
                }

                if !forcedTrace.isEmpty {
                    mayContain.formUnion(forcedTrace)
                    for allergen in forcedTrace where reasons[allergen] == nil {
                        reasons[allergen] = forcedTraceReasons[allergen] ?? reasonText
                    }
                }
            }
        }

        mayContain.subtract(contains)
        return IngredientDetectionResult(contains: contains, mayContain: mayContain, isUnrecognizedLanguage: false, reasons: reasons)
    }

    // MARK: - 1. Normalize

    /// Metni Türkçe kurallarına göre küçük harfe çevirir (İ→i, I→ı doğru çalışsın).
    /// Böylece büyük/küçük harf farkı anahtar kelime eşleşmesini etkilemez.
    private func normalize(_ text: String) -> String {
        TurkishWordMatcher.normalize(text)
    }

    // MARK: - 2. Dil kontrolü

    /// Boş metin iyimser olarak desteklenmiş sayılır (ayrı bir use case kuralıyla ele alınır).
    /// Latin dışı alfabe (Kiril, Arapça vb.) içeren metin uzunluktan bağımsız desteklenmez,
    /// çünkü anahtar kelimelerimizin hiçbiri o alfabede yazılamaz. Kısa Latin-alfabeli
    /// metinlerde NLLanguageRecognizer güvenilir olmadığından (ör. "mayonez" tek kelime)
    /// en az bir bilinen kelime aranır; yeterince uzun metinde NLLanguageRecognizer kullanılır.
    private func isSupportedLanguage(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        guard !containsNonLatinScript(trimmed) else { return false }

        guard trimmed.count >= minimumLengthForLanguageDetection else {
            return hasKnownWord(in: trimmed)
        }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        guard let language = recognizer.dominantLanguage else { return true }

        return language == .turkish
    }

    /// Metinde Kiril/Arapça/İbranice/Yunanca/CJK/Hangul aralığında bir karakter var mı
    /// kontrol eder. Script düzeyinde kontrol, kısa metinlerde dahi çok güvenilirdir.
    private func containsNonLatinScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            Self.nonLatinScriptRanges.contains { $0.contains(scalar.value) }
        }
    }

    /// Kısa metin için: en az bir kelime bir alerjen anahtar kelimesi ya da yaygın bir
    /// içerik kelimesi (su, şeker, water, sugar vb.) olmalı; yoksa muhtemelen başka bir dil.
    private func hasKnownWord(in text: String) -> Bool {
        let words = tokenize(text)
        guard !words.isEmpty else { return false }

        let knownWords = AllergenKeywords.keywordsByAllergen.values.flatMap { $0 }
            + AllergenKeywords.pistachioPhrases.flatMap { $0.components(separatedBy: " ") }
            + AllergenKeywords.commonGenericIngredientWords

        return words.contains { word in
            knownWords.contains { TurkishWordMatcher.matchesWordStart(keyword: $0, in: word) }
        }
    }

    // MARK: - 3. Parçalara bölme

    /// Metni cümle/ifade parçalarına böler (. ; ve satır sonu). Her parça ayrı
    /// değerlendirilir ki bir cümledeki "eser miktar" ifadesi diğer cümleyi etkilemesin.
    private func splitIntoParts(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ".;\n"))
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    // MARK: - 4 ve 5. Parça sınıflandırma + anahtar kelime eşleşmesi

    /// Bir parçayı temizleyip (istisnalar, özel ifadeler) içerik/eser miktar olarak
    /// sınıflandırır ve o sınıflandırmaya göre anahtar kelime eşleşmesi yapar.
    private func classifyAndMatch(part: String) -> PartDetection {
        let (cleanedPart, forcedTrace, forcedTraceReasons) = applyExceptionsAndSpecialPhrases(to: part)
        let detection = classifyAndFindAllergens(in: cleanedPart)

        var reasons = detection.reasons
        for (allergen, reason) in forcedTraceReasons where reasons[allergen] == nil {
            reasons[allergen] = reason
        }

        return PartDetection(
            contains: detection.contains,
            mayContain: detection.mayContain.union(forcedTrace),
            reasons: reasons
        )
    }

    /// İstisnaları ve özel ifadeleri temizler ki aşağıdaki anahtar kelime araması
    /// bunlardan yanlışlıkla etkilenmesin:
    /// - Bitkisel sütler ("badem sütü" → "badem"): süt alerjeni değildir.
    /// - İstisna kelimeler ("eggplant", "kekik" vb.): başka bir anahtar kelimenin öneki.
    /// - "laktozsuz": SADECE bu kelime silinir ("laktoz" anahtar kelimesinin içinde önek
    ///   olarak yanlışlıkla eşleşmesin diye); geri kalan metin (ör. "laktozsuz süt"teki
    ///   "süt") normal şekilde içerik olarak yakalanmaya devam eder.
    /// - "glutensiz yulaf/buğday": çapraz bulaşma riski olduğu için ayrıca işaretlenip
    ///   (forcedTrace, kendi ifadesi "neden" olarak saklanır) metinden silinir ki aşağıda
    ///   tekrar "içerik" olarak yakalanmasın.
    /// - "gluten içermez/içermiyor": sadece kendisi silinir, başka gluten kaynağı etkilenmez.
    private func applyExceptionsAndSpecialPhrases(to part: String) -> (cleaned: String, forcedTrace: Set<Allergen>, forcedTraceReasons: [Allergen: String]) {
        var normalized = part

        for plantMilk in AllergenKeywords.plantMilks {
            normalized = normalized.replacingOccurrences(of: plantMilk.phrase, with: plantMilk.replacement)
        }

        for exception in AllergenKeywords.exceptions {
            normalized = normalized.replacingOccurrences(of: exception, with: " ")
        }

        // "hindistan cevizi" (coconut) istisnası çekimli hallerde de uygulanmalı ("hindistan
        // cevizli", "hindistan cevizinden" gibi) — aksi halde "ceviz" (sert kabuklu) anahtar
        // kelimesi bu çekimli hallerde yanlışlıkla eşleşirdi (gerçek bir yanlış alarmdan sonra
        // eklendi). "hindistan ceviz" kökünden sonra gelen TÜM harfler (Türkçe ek, kelimenin
        // sonuna kadar) tek seferde silinir; tek başına ya da başka bir kelimedeki "ceviz"
        // ("cevizli" gibi) bundan ASLA etkilenmez çünkü "hindistan" öneki aranır.
        normalized = Self.removingCoconutInflectedForm(from: normalized)

        // "kekik" (baharat) istisnası çekimli hallerde de uygulanmalı ("kekiği" gibi) — aksi
        // halde "kek" (gluten) anahtar kelimesi bu çekimli hallerde yanlışlıkla eşleşirdi
        // (gerçek bir yanlış alarmdan sonra eklendi). Bkz. `removingKekikInflectedForm`.
        normalized = Self.removingKekikInflectedForm(from: normalized)

        // "Laktozsuz" kelimesinin KENDİSİ silinir; metnin geri kalanı (ör. "laktozsuz
        // süt"teki "süt") aşağıdaki normal anahtar kelime taramasından değişmeden geçer.
        for word in AllergenKeywords.standaloneFreeFromClaimWords {
            normalized = normalized.replacingOccurrences(of: word, with: " ")
        }

        var forcedTrace: Set<Allergen> = []
        var forcedTraceReasons: [Allergen: String] = [:]
        for phrase in AllergenKeywords.glutenFreeCrossContaminationPhrases where TurkishWordMatcher.matchesWordStart(keyword: phrase, in: normalized) {
            forcedTrace.insert(.gluten)
            forcedTraceReasons[.gluten] = phrase
        }
        for phrase in AllergenKeywords.glutenFreeCrossContaminationPhrases {
            normalized = normalized.replacingOccurrences(of: phrase, with: " ")
        }

        for phrase in AllergenKeywords.glutenNegationPhrases {
            normalized = normalized.replacingOccurrences(of: phrase, with: " ")
        }

        // "Ayçiçek/ayçiçeği" kaynaklı lesitin/E322 soya değildir; aşağıdaki kaynaksız
        // lesitin/E322 kuralına hiç girmesin diye önce tamamen silinir.
        for phrase in AllergenKeywords.sunflowerSourcedLecithinPhrases {
            normalized = normalized.replacingOccurrences(of: phrase, with: " ")
        }

        // Kalan (kaynağı belirtilmeyen) lesitin/E322: soya için her zaman eser miktar
        // (mayContain) — "soya lesitini"/"soya lesitini (E322)" zaten "soya" anahtar
        // kelimesiyle içerik (contains) olarak yakalanıyor; buradaki eser miktar eklemesi
        // de olsa `combine()`'daki "mayContain.subtract(contains)" kuralı içerik sonucunu
        // korur (CLAUDE.md: contains > mayContain). Eşleşen ifade metinden silinir ki eser
        // miktar cümlesi belirsizlik kontrolünde (`hasUnaccountedWord`) "bilinmeyen kelime"
        // sayılmasın. İlk eşleşen ifadenin nedeni korunur (`where ... == nil`).
        for keyword in AllergenKeywords.unspecifiedSourceLecithinKeywords
        where TurkishWordMatcher.matchesWordStart(keyword: keyword, in: normalized) {
            forcedTrace.insert(.soybeans)
            if forcedTraceReasons[.soybeans] == nil {
                forcedTraceReasons[.soybeans] = keyword
            }
            normalized = normalized.replacingOccurrences(of: keyword, with: " ")
        }

        // Kaynağı/içeriği belirtilmeyen çikolata: kelimenin hemen ardından (boşluk hariç)
        // kendi içeriğini açan bir parantez/köşeli parantez YOKSA ve bir aroma ifadesi
        // DEĞİLSE, süt için her zaman eser miktar (mayContain) — asla içerik. Süt zaten başka
        // bir ifadeyle (ör. "sütlü") içerik (contains) ise `combine()`'daki
        // "mayContain.subtract(contains)" kuralı içerik sonucunu korur (CLAUDE.md: contains >
        // mayContain). İçeriği parantezle verilmiş bir çikolata ("çikolata [şeker, kakao
        // yağı...]") bu kurala girmez; mevcut tarama o içeriğe normal şekilde bakar.
        if let keyword = unspecifiedChocolateKeyword(in: normalized) {
            forcedTrace.insert(.milk)
            if forcedTraceReasons[.milk] == nil {
                forcedTraceReasons[.milk] = keyword
            }
        }

        // Kaynağı/içeriği belirtilmemiş "kuruyemiş": kelimenin hemen ardından (boşluk hariç)
        // kendi içeriğini açan bir parantez/köşeli parantez YOKSA, hem sert kabuklu yemiş hem
        // yer fıstığı için her zaman eser miktar (mayContain) — asla içerik, fiil ne olursa
        // olsun (çikolata→süt kuralıyla aynı mantık). Ürün ayrıca açıkça fındık/fıstık
        // içeriyorsa `combine()`'daki "mayContain.subtract(contains)" kuralı içerik sonucunu
        // korur (CLAUDE.md: contains > mayContain). İçeriği parantezle verilmiş bir kuruyemiş
        // ("kuruyemiş (fındık, badem)") bu kurala girmez; mevcut tarama o içeriğe normal bakar.
        if let keyword = unspecifiedNutsTermKeyword(in: normalized) {
            forcedTrace.insert(.nuts)
            forcedTrace.insert(.peanuts)
            if forcedTraceReasons[.nuts] == nil {
                forcedTraceReasons[.nuts] = keyword
            }
            if forcedTraceReasons[.peanuts] == nil {
                forcedTraceReasons[.peanuts] = keyword
            }
        }

        // Kaynağı belirtilmemiş tam kelime "un": gluten için her zaman eser miktar
        // (mayContain) — asla içerik. Tam kelime eşleşmesi (`matchesWholeWord`) kullanılır,
        // kelime başı DEĞİL — aksi halde "mısır unu"/"pirinç unu" gibi ekli kelimeler de
        // yanlışlıkla eşleşirdi. Ürün ayrıca "buğday unu" gibi açıkça gluten içeriyorsa
        // `combine()`'daki "mayContain.subtract(contains)" kuralı içerik sonucunu korur.
        if AllergenKeywords.genericFlourTerms.contains(where: {
            TurkishWordMatcher.matchesWholeWord(keyword: $0, in: normalized)
        }) {
            forcedTrace.insert(.gluten)
            if forcedTraceReasons[.gluten] == nil {
                forcedTraceReasons[.gluten] = "un"
            }
        }

        return (normalized, forcedTrace, forcedTraceReasons)
    }

    /// `text` içinde kaynağı/içeriği belirtilmeyen bir "çikolata" geçişi varsa eşleşen anahtar
    /// kelimeyi döndürür (yoksa nil). Her geçiş için: kelime başı eşleşmesi mi (önceki
    /// karakter harf değilse), hemen ardından (baştaki boşluklar atlanarak) "(" veya "["
    /// geliyorsa (içerik parantezle açılmış) veya "aroma" ile başlıyorsa (gerçek içerik değil)
    /// bu geçiş kurala girmez.
    private func unspecifiedChocolateKeyword(in text: String) -> String? {
        for keyword in AllergenKeywords.unspecifiedChocolateWords {
            var searchRange = text.startIndex..<text.endIndex
            while let found = text.range(of: keyword, range: searchRange) {
                let precededByLetter = found.lowerBound > text.startIndex
                    && text[text.index(before: found.lowerBound)].isLetter
                if !precededByLetter {
                    let rest = text[found.upperBound...].drop { $0 == " " }
                    let isFlavoring = AllergenKeywords.chocolateFlavoringWords.contains { rest.hasPrefix($0) }
                    let hasOwnBreakdown = rest.first == "(" || rest.first == "["
                    if !isFlavoring && !hasOwnBreakdown {
                        return keyword
                    }
                }
                searchRange = found.upperBound..<text.endIndex
            }
        }
        return nil
    }

    /// `text` içinde içeriği belirtilmemiş bir "kuruyemiş" geçişi varsa eşleşen anahtar
    /// kelimeyi döndürür (yoksa nil). Her geçiş için: kelime başı eşleşmesi mi (önceki
    /// karakter harf değilse) ve hemen ardından (baştaki boşluklar atlanarak) "(" veya "["
    /// GELMİYORSA (içerik parantezle açılmamış) bu geçiş kurala girer.
    private func unspecifiedNutsTermKeyword(in text: String) -> String? {
        for keyword in AllergenKeywords.genericNutsTerms {
            var searchRange = text.startIndex..<text.endIndex
            while let found = text.range(of: keyword, range: searchRange) {
                let precededByLetter = found.lowerBound > text.startIndex
                    && text[text.index(before: found.lowerBound)].isLetter
                if !precededByLetter {
                    let rest = text[found.upperBound...].drop { $0 == " " }
                    let hasOwnBreakdown = rest.first == "(" || rest.first == "["
                    if !hasOwnBreakdown {
                        return keyword
                    }
                }
                searchRange = found.upperBound..<text.endIndex
            }
        }
        return nil
    }

    /// Temizlenmiş parçayı sınıflandırır: başlangıç ifadesi varsa öncesi/sonrasına göre,
    /// yoksa fiil (içerebilir/bulunabilir) ve belirsizlik durumuna göre contains/mayContain
    /// olarak ayırıp anahtar kelimeleri bulur. Temkinli ilke: belirsizlikte hep contains.
    private func classifyAndFindAllergens(in part: String) -> PartDetection {
        let clauses = part.components(separatedBy: ",")
        let facilityClauseIndices = clauses.indices.filter { isFacilityTraceClause(clauses[$0]) }

        guard !facilityClauseIndices.isEmpty else {
            return classifyWithoutFacilityRule(part)
        }

        // Tesis/hat çapraz bulaşma ifadesi ("aynı hatta/tesiste üretilmektedir" vb.): SADECE bu
        // ifadeyi taşıyan VİRGÜLLE AYRILMIŞ bölümdeki alerjenler eser miktar (mayContain) sayılır.
        // Aynı parçadaki DİĞER virgüllü bölümler ("süt tozu" gibi) bundan etkilenmez, eski kuralla
        // (contains öncelikli) değerlendirilir — yoksa "Şeker, süt tozu, kakao, fındık işlenen
        // tesiste üretilmiştir" gibi tek parçalık OFF metinlerinde süt tozu da yanlışlıkla eser
        // miktar sayılırdı. `hasUnaccountedWord` belirsizlik kontrolü facility bölümünde
        // UYGULANMAZ — ifadenin kendisi zaten yeterince açık bir çapraz bulaşma sinyalidir.
        var mayContain: Set<Allergen> = []
        var facilityReasons: [Allergen: String] = [:]
        for index in facilityClauseIndices {
            let clauseAllergens = findAllergens(in: clauses[index])
            mayContain.formUnion(clauseAllergens)
            for (allergen, reason) in reasons(forAllergensIn: clauses[index], allergens: clauseAllergens)
            where facilityReasons[allergen] == nil {
                facilityReasons[allergen] = reason
            }
        }

        let remainderText = clauses.indices.filter { !facilityClauseIndices.contains($0) }
            .map { clauses[$0] }
            .joined(separator: ",")
        let remainderDetection = remainderText.trimmingCharacters(in: .whitespaces).isEmpty
            ? PartDetection(contains: [], mayContain: [], reasons: [:])
            : classifyWithoutFacilityRule(remainderText)

        var mergedReasons = remainderDetection.reasons
        for (allergen, reason) in facilityReasons where mergedReasons[allergen] == nil {
            mergedReasons[allergen] = reason
        }

        return PartDetection(
            contains: remainderDetection.contains,
            mayContain: remainderDetection.mayContain.union(mayContain),
            reasons: mergedReasons
        )
    }

    /// Bir virgüllü bölüm bir tesis/hat çapraz bulaşma ifadesi taşıyor mu ve bu ifadeyi
    /// geçersiz kılacak bir içerik beyanı ("içerir"/"içermektedir") İÇERMİYOR mu kontrol eder.
    private func isFacilityTraceClause(_ clause: String) -> Bool {
        guard hasFacilityTracePhrase(in: clause) else { return false }
        return !AllergenKeywords.facilityTraceOverridePhrases.contains {
            TurkishWordMatcher.matchesWordStart(keyword: $0, in: clause)
        }
    }

    /// Facility (tesis/hat) kuralı hiç devreye girmeden, mevcut (eski) sınıflandırma: başlangıç
    /// ifadesi varsa öncesi/sonrasına göre, yoksa fiil (içerebilir/bulunabilir) ve belirsizlik
    /// durumuna göre contains/mayContain olarak ayırıp anahtar kelimeleri bulur. Temkinli ilke:
    /// belirsizlikte hep contains.
    private func classifyWithoutFacilityRule(_ part: String) -> PartDetection {
        switch classifyPartKind(part) {
        case let .leadingMarker(before, after):
            // "eser miktarda"/"may contain" bir BAŞLANGIÇ ifadesidir: öncesi contains, sonrası mayContain.
            let containsAllergens = findAllergens(in: before)
            let mayContainAllergens = findAllergens(in: after)
            let reasons = reasons(forAllergensIn: before, allergens: containsAllergens)
                .merging(reasons(forAllergensIn: after, allergens: mayContainAllergens)) { current, _ in current }
            return PartDetection(contains: containsAllergens, mayContain: mayContainAllergens, reasons: reasons)

        case let .remainder(text):
            let allergens = findAllergens(in: text)
            let hasTrailingTrigger = AllergenKeywords.trailingTriggerPhrases.contains {
                TurkishWordMatcher.matchesWordStart(keyword: $0, in: text)
            }
            let reasons = reasons(forAllergensIn: text, allergens: allergens)

            guard hasTrailingTrigger, !allergens.isEmpty else {
                // Fiil yok ya da hiç alerjen bulunamadı: varsayılan olarak içerik sayılır.
                return PartDetection(contains: allergens, mayContain: [], reasons: reasons)
            }

            if hasUnaccountedWord(in: text) {
                // Alerjen ya da izinli kelime olmayan bir kelime var: hangisi eser miktar
                // belirsiz, temkinli ilke gereği hepsi içerik sayılır.
                return PartDetection(contains: allergens, mayContain: [], reasons: reasons)
            }

            // Parça sadece alerjenlerden ve izinli bağlaç/kategori kelimelerinden oluşuyor: hepsi eser miktar.
            return PartDetection(contains: [], mayContain: allergens, reasons: reasons)
        }
    }

    /// Parçada "eser miktarda"/"may contain" başlangıç ifadesi var mı bakar; varsa onun
    /// konumundan ikiye böler, yoksa parçanın tamamını döndürür.
    private func classifyPartKind(_ part: String) -> PartKind {
        guard let markerRange = firstLeadingMarkerRange(in: part) else {
            return .remainder(part)
        }
        let before = String(part[part.startIndex..<markerRange.lowerBound])
        let after = String(part[markerRange.upperBound...])
        return .leadingMarker(before: before, after: after)
    }

    /// Parçada bir tesis/hat çapraz bulaşma ifadesi (`AllergenKeywords.facilityTracePhrases`) var mı bakar.
    private func hasFacilityTracePhrase(in text: String) -> Bool {
        AllergenKeywords.facilityTracePhrases.contains {
            TurkishWordMatcher.matchesWordStart(keyword: $0, in: text)
        }
    }

    /// Metindeki en erken başlayan "eser miktarda"/"may contain" ifadesinin konumunu bulur.
    private func firstLeadingMarkerRange(in text: String) -> Range<String.Index>? {
        var earliest: Range<String.Index>?
        for marker in AllergenKeywords.leadingTraceMarkers {
            guard let range = text.range(of: marker) else { continue }
            if earliest == nil || range.lowerBound < earliest!.lowerBound {
                earliest = range
            }
        }
        return earliest
    }

    /// Parçadaki her kelimenin; eşleşen bir alerjen anahtar kelimesinin parçası mı, yoksa
    /// izinli bir bağlaç/kategori kelimesi mi olduğunu kontrol eder. Biri bile değilse
    /// metin belirsiz sayılır. Çok kelimeli anahtar kelimelerin ("sert kabuklu meyve" gibi)
    /// tek tek kelimeleri de bu sayede karşılanmış sayılır.
    private func hasUnaccountedWord(in text: String) -> Bool {
        let words = tokenize(text)
        let consumedWords = matchedAllergenKeywords(in: text).flatMap { $0.components(separatedBy: " ") }

        for word in words {
            let isConsumed = consumedWords.contains { TurkishWordMatcher.matchesWordStart(keyword: $0, in: word) }
            if isConsumed { continue }

            let isConnector = AllergenKeywords.traceSentenceAllowedConnectorWords.contains {
                TurkishWordMatcher.matchesWholeWord(keyword: $0, in: word)
            }
            if isConnector { continue }

            let isCategoryWord = AllergenKeywords.traceSentenceAllowedCategoryWords.contains {
                TurkishWordMatcher.matchesWordStart(keyword: $0, in: word)
            }
            if isCategoryWord { continue }

            return true
        }
        return false
    }

    /// Metinde eşleşen tüm alerjen anahtar kelimelerini (çok kelimeli olanlar dahil) döndürür.
    private func matchedAllergenKeywords(in text: String) -> [String] {
        var matched: [String] = []
        for phrase in AllergenKeywords.pistachioPhrases where TurkishWordMatcher.matchesWordStart(keyword: phrase, in: text) {
            matched.append(phrase)
        }
        for keywords in AllergenKeywords.keywordsByAllergen.values {
            for keyword in keywords where TurkishWordMatcher.matchesWordStart(keyword: keyword, in: text) {
                matched.append(keyword)
            }
        }
        return matched
    }

    /// Verilen alerjenler için "neden" metnini bulur: metni virgülle ayrılmış öğelere böler,
    /// her alerjeni tetikleyen öğeyi (ör. "buğday unu, şeker" → .gluten için "buğday unu")
    /// döndürür. Virgülle ayrılmış bir öğe bulunamazsa (ör. tek öğelik parça) metnin
    /// tamamı kırpılarak kullanılır. İki rakam arasındaki virgül ("% 3,3 yağlı inek sütü"
    /// gibi ondalık bir sayı) bölüm sınırı SAYILMAZ — gerçek bir yanlış kesmeden sonra eklendi.
    private func reasons(forAllergensIn text: String, allergens: Set<Allergen>) -> [Allergen: String] {
        guard !allergens.isEmpty else { return [:] }

        let items = splittingOnCommaExceptBetweenDigits(text)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let fallback = text.trimmingCharacters(in: .whitespacesAndNewlines)

        var result: [Allergen: String] = [:]
        for allergen in allergens {
            result[allergen] = items.first { matchesKeyword(for: allergen, in: $0) } ?? fallback
        }
        return result
    }

    /// `text.components(separatedBy: ",")` ile aynı, tek farkla: hem önünde hem ardında bir
    /// rakam olan virgül ("3,3" gibi ondalık bir sayının içindeki virgül) bölüm noktası
    /// sayılmaz, olduğu gibi (çıktıdaki ilgili öğenin içinde) korunur.
    private func splittingOnCommaExceptBetweenDigits(_ text: String) -> [String] {
        let characters = Array(text)
        var items: [String] = []
        var current = ""
        for index in characters.indices {
            let character = characters[index]
            let isDecimalComma = character == ","
                && index > characters.startIndex && characters[index - 1].isNumber
                && index + 1 < characters.endIndex && characters[index + 1].isNumber
            if character == ",", !isDecimalComma {
                items.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        items.append(current)
        return items
    }

    /// Bir metin parçasının belirli bir alerjenin anahtar kelimelerinden (Antep fıstığı
    /// özel durumu dahil) birini içerip içermediğini kontrol eder.
    private func matchesKeyword(for allergen: Allergen, in text: String) -> Bool {
        if allergen == .nuts, AllergenKeywords.pistachioPhrases.contains(where: { TurkishWordMatcher.matchesWordStart(keyword: $0, in: text) }) {
            return true
        }
        guard let keywords = AllergenKeywords.keywordsByAllergen[allergen] else { return false }
        let searchText = searchText(for: allergen, in: text)
        return keywords.contains { TurkishWordMatcher.matchesWordStart(keyword: $0, in: searchText) }
    }

    /// Bir alerjen için taranacak metin: kabuklu deniz ürünü için `crustaceanOnlyExceptions`
    /// ("sert kabuklu") silinir ki "sert kabuklular" içindeki "kabuklular" eşleşmesin.
    /// Diğer alerjenler metni olduğu gibi görür (ör. sert kabuklu yemiş "sert kabuklu"yu yakalar).
    private func searchText(for allergen: Allergen, in text: String) -> String {
        guard allergen == .crustaceans else { return text }
        return AllergenKeywords.crustaceanOnlyExceptions.reduce(text) { $0.replacingOccurrences(of: $1, with: " ") }
    }

    /// Ham anahtar kelime araması: önce Antep fıstığı özel durumu (nuts, bare "fıstık"
    /// ile çakışmasın diye önce ayıklanıp silinir), sonra sözlükteki tüm anahtar kelimeler.
    /// Silme, eşleşmeyle aynı kuralı kullanır (`removingWordStartMatches`) ki "antep fistik" gibi
    /// Türkçe karaktersiz yazımlar da silinsin ve "fıstık" (yer fıstığı) olarak yeniden yakalanmasın.
    /// Silinmiş (katlanmış) metin sadece bu fonksiyon içindeki anahtar kelime aramasında kullanılır;
    /// dışarıya yalnızca bulunan alerjen kümesi döner.
    private func findAllergens(in text: String) -> Set<Allergen> {
        var normalized = text
        var found: Set<Allergen> = []

        for phrase in AllergenKeywords.pistachioPhrases where TurkishWordMatcher.matchesWordStart(keyword: phrase, in: normalized) {
            found.insert(.nuts)
        }
        for phrase in AllergenKeywords.pistachioPhrases {
            normalized = TurkishWordMatcher.removingWordStartMatches(of: phrase, in: normalized)
        }

        for (allergen, keywords) in AllergenKeywords.keywordsByAllergen {
            // Kabuklu deniz ürünü istisnaları ("kabuklu antep", "kabuklu fındık" ...) "antep"/"fındık"
            // gibi kelimelere dayanıyor; bunlar normalized'da pistachio silme adımıyla zaten
            // kaldırılmış olabilir (ör. "antep fıstığı"). Bu yüzden crustaceans için istisna
            // ayıklaması ORİJİNAL text üzerinde yapılır, diğer alerjenler normalized'ı kullanır.
            let base = allergen == .crustaceans ? text : normalized
            let searchText = searchText(for: allergen, in: base)
            if keywords.contains(where: { TurkishWordMatcher.matchesWordStart(keyword: $0, in: searchText) }) {
                found.insert(allergen)
            }
        }

        return found
    }

    /// Metni kelimelere ayırır. Rakamlar da kelime karakteri sayılır ki "e220" gibi
    /// alfasayısal kodlar "e" ve "220"ye bölünüp kaybolmasın.
    private func tokenize(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }

    // MARK: - 6. Birleştirme (temkinli ilke)

    /// Tüm parçaların sonuçlarını birleştirir. Aynı alerjen hem içerikte hem eser
    /// miktarda geçerse içerik kazanır (CLAUDE.md: contains > mayContain > yok).
    /// Bir alerjen birden fazla parçada geçiyorsa metinde önce rastlanan neden kullanılır.
    private func combine(_ detections: [PartDetection]) -> IngredientDetectionResult {
        var contains: Set<Allergen> = []
        var mayContain: Set<Allergen> = []
        var reasons: [Allergen: String] = [:]

        for detection in detections {
            contains.formUnion(detection.contains)
            mayContain.formUnion(detection.mayContain)
            for (allergen, reason) in detection.reasons where reasons[allergen] == nil {
                reasons[allergen] = reason
            }
        }

        mayContain.subtract(contains)

        return IngredientDetectionResult(contains: contains, mayContain: mayContain, isUnrecognizedLanguage: false, reasons: reasons)
    }
}
