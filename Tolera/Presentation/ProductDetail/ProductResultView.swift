import SwiftUI
import UIKit

/// Bir ürünün kontrol sonucunu (durum kartı, ürün satırı, "neden" açıklaması, içindekiler)
/// gösteren paylaşılan görünüm. Hem ana arama ekranında hem de alternatif ürün detay
/// ekranında kullanılır.
struct ProductResultView: View {
    let result: ProductCheckResult

    @State private var hiddenInfoSheet: HiddenInfoSheetContent?
    @State private var isIngredientsExpanded = false
    /// Sadece `snippets.isEmpty` dalında (tam metin + `.lineLimit(4)`) gerçekten satır
    /// sınırına takılıp takılmadığını ölçer; `IngredientsTextTruncationMeasurer` doldurur.
    @State private var isCollapsedIngredientsTextTruncated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            productHeader
            statusCard
            details
            disclaimerNote
        }
        .sheet(item: $hiddenInfoSheet) { content in
            VStack(alignment: .leading, spacing: 8) {
                Text("\(capitalizedFirstLetter(content.phrase)) \(content.sentence).")
                    .font(.body)

                Text("Genel bilgidir, ürün etiketini kontrol et.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .presentationDetents([.height(140)])
        }
    }

    private func capitalizedFirstLetter(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    private var statusCard: some View {
        let info = statusInfo
        return HStack(alignment: .center, spacing: 14) {
            Circle()
                .fill(Color.white)
                .frame(width: 56, height: 56)
                .overlay {
                    Image(systemName: info.icon)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(info.color)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(info.title)
                    .font(.title2.bold())
                    .foregroundStyle(info.color)

                if hasAllergenCapsules {
                    allergenCapsules
                } else if let subtitle = info.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(info.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 20))
    }

    private var statusInfo: (icon: String, title: String, subtitle: String?, color: Color) {
        if result.isCosmeticNotSupported {
            return ("questionmark.circle.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }

        if result.isMissingIngredientsHeading {
            return ("questionmark.circle.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }

        switch result.status {
        case .unsafe:
            return ("xmark.octagon.fill", "Uygun değil", ProductResultFormatting.unsafeReasonText(for: result), .red)
        case .caution:
            let names = result.matchedTraces.map(\.displayName).sorted().joined(separator: ", ")
            return ("exclamationmark.triangle.fill", "Dikkat", "Eser miktarda \(names) içerebilir", .orange)
        case .safe:
            return ("checkmark.circle.fill", "Uygun görünüyor", nil, Color(hex: 0x2F7A57))
        case .unknown:
            return ("questionmark.circle.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }
    }

    private var hasAllergenCapsules: Bool {
        !result.matchedAllergens.isEmpty || !result.matchedTraces.isEmpty
    }

    private var allergenCapsules: some View {
        let containsNames = result.matchedAllergens.map(\.displayName).sorted()
        let mayContainNames = result.matchedTraces.map(\.displayName).sorted()

        return FlowLayout(spacing: 6) {
            ForEach(containsNames, id: \.self) { name in
                allergenCapsule(name, tint: .red)
            }
            ForEach(mayContainNames, id: \.self) { name in
                allergenCapsule("\(name) bulunabilir", tint: .orange)
            }
        }
    }

    private func allergenCapsule(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.footnote.bold())
            .foregroundStyle(tint)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(tint.opacity(0.15), in: Capsule())
    }

    private var productHeader: some View {
        HStack(spacing: 12) {
            productThumbnail
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 2) {
                Text(result.product.name)
                    .font(.headline)

                if let brand = result.product.brand {
                    Text(brand)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var productThumbnail: some View {
        ProductThumbnail(
            imageURL: result.product.imageURL,
            source: result.product.barcode.isEmpty ? .photo : .barcode
        )
    }

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !result.detectedFromIngredients.isEmpty {
                Text("İçindekiler listesinden tespit edildi")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            whyExplanationSection

            if let ingredients = result.product.ingredientsText, !ingredients.isEmpty {
                let snippets = highlightSnippets(in: ingredients)
                // Daraltılmış halde zaten tam metin mi gösteriliyor? Öyleyse "Tamamını göster"
                // butonunun hiçbir işlevi olmaz, hiç gösterilmez. Snippet'li dalda bu, snippet'in
                // tek parça olup (birden fazla parça = metnin bir kısmı hiç gösterilmiyor demektir)
                // "…" ile kesilmemiş olmasıyla; snippet'siz dalda ise gerçek satır-sınırı ölçümüyle
                // (`isCollapsedIngredientsTextTruncated`) belirlenir.
                let isCollapsedViewAlreadyComplete = snippets.isEmpty
                    ? !isCollapsedIngredientsTextTruncated
                    : (snippets.count == 1 && !snippets[0].contains("…"))

                VStack(alignment: .leading, spacing: 6) {
                    Text("İçindekiler")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    Group {
                        if isIngredientsExpanded {
                            Text(highlightedIngredientsText(ingredients))
                        } else if snippets.isEmpty {
                            Text(highlightedIngredientsText(ingredients))
                                .lineLimit(4)
                                .background(
                                    IngredientsTextTruncationMeasurer(
                                        text: ingredients,
                                        lineLimit: 4,
                                        isTruncated: $isCollapsedIngredientsTextTruncated
                                    )
                                )
                        } else {
                            Text(highlightedIngredientsText(snippets.joined(separator: "\n")))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    if isIngredientsExpanded || !isCollapsedViewAlreadyComplete {
                        Button(isIngredientsExpanded ? "Daralt" : "Tamamını göster") {
                            isIngredientsExpanded.toggle()
                        }
                        .buttonStyle(.plain)
                        .font(.caption.bold())
                        .foregroundStyle(Color(hex: 0x2F7A57))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var whyExplanationSection: some View {
        let relevantAllergens = result.matchedAllergens.union(result.matchedTraces)
            .sorted(by: { $0.displayName < $1.displayName })
        let customTerms = result.matchedCustomTerms.sorted()

        if !relevantAllergens.isEmpty || !customTerms.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Neden bu sonuç?")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    ForEach(Array(relevantAllergens.enumerated()), id: \.offset) { index, allergen in
                        if index > 0 {
                            Divider().padding(.leading, 46)
                        }
                        whyRow(
                            icon: ProfileView.icon(for: allergen),
                            name: allergen.displayName,
                            reason: result.allergenReasons[allergen] ?? "",
                            // ⓘ, "Neden bu sonuç?" satırındaki (sadece ilk eşleşen kısa ifadeyi
                            // taşıyan) `reason` yerine ürünün TAM içindekiler metninde arar: bu
                            // sayede "çikolatalı krema" gibi başka bir süt ifadesi reason'da ilk
                            // sırada olsa bile, metinde ayrıca geçen "peynir altı suyu tozu" gibi
                            // bir gizli-isim ifadesi atlanmaz.
                            hiddenInfoSourceText: result.product.ingredientsText ?? "",
                            hiddenInfoAllergen: allergen
                        )
                    }

                    ForEach(Array(customTerms.enumerated()), id: \.offset) { index, term in
                        if index > 0 || !relevantAllergens.isEmpty {
                            Divider().padding(.leading, 46)
                        }
                        whyRow(icon: "tag.fill", name: term, reason: "eşleşen kelime", hiddenInfoSourceText: term, hiddenInfoAllergen: nil)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private func whyRow(icon: String, name: String, reason: String, hiddenInfoSourceText: String, hiddenInfoAllergen: Allergen?) -> some View {
        let hiddenInfo = hiddenInfoAllergen.flatMap { HiddenIngredientInfo.match(in: hiddenInfoSourceText, allergen: $0) }

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)

                if !reason.isEmpty {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            if let hiddenInfo {
                Button {
                    hiddenInfoSheet = HiddenInfoSheetContent(phrase: hiddenInfo.phrase, sentence: hiddenInfo.sentence)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                        .foregroundStyle(Color(hex: 0x2F7A57))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ne demek?")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    /// İçindekiler metninde, bu sonucu tetikleyen ifadeleri (mevcut `allergenReasons` ve
    /// `matchedCustomTerms`) kalın + durum rengiyle vurgular. SADECE görünüm: hangi
    /// alerjenin/terimin eşleştiğine dair hiçbir yeni karar üretmez, sadece zaten hesaplanmış
    /// "neden" metnini (ör. "buğday unu") görüntüde arayıp biçimlendirir. Bir ifade metinde
    /// birebir bulunamazsa (ör. "Open Food Facts etiketi" gibi OFF etiketinden gelen, metinde
    /// GEÇMEYEN bir neden) o ifade için hiçbir vurgulama eklenmez.
    private func highlightedIngredientsText(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        let color = statusInfo.color

        for phrase in highlightPhrases where !phrase.isEmpty {
            var searchStart = attributed.startIndex
            while searchStart < attributed.endIndex,
                  let range = attributed[searchStart...].range(of: phrase, options: .caseInsensitive) {
                attributed[range].font = .caption.bold()
                attributed[range].foregroundColor = color
                searchStart = range.upperBound
            }
        }

        return attributed
    }

    private var highlightPhrases: [String] {
        let allergenReasons = result.matchedAllergens.union(result.matchedTraces)
            .compactMap { result.allergenReasons[$0] }
        return allergenReasons + result.matchedCustomTerms
    }

    /// Daraltılmış İçindekiler gösterimi için: `highlightPhrases`'teki (bkz. yukarısı, burada
    /// DEĞİŞTİRİLMEDİ) her bir ifadenin metindeki ilk geçtiği yerin etrafından birkaç kelimelik
    /// bir pencere keser. SADECE gösterim amaçlı; hangi ifadenin eşleştiğine dair yeni bir karar
    /// üretmez. Üst üste binen (aynı aralığı kapsayan) ifadeler için ikinci bir parça eklenmez.
    private func highlightSnippets(in text: String, contextWords: Int = 4) -> [String] {
        var usedRanges: [Range<String.Index>] = []
        var snippets: [String] = []

        for phrase in highlightPhrases where !phrase.isEmpty {
            guard let range = text.range(of: phrase, options: .caseInsensitive) else { continue }
            guard !usedRanges.contains(where: { $0.overlaps(range) }) else { continue }
            usedRanges.append(range)
            snippets.append(contextSnippet(around: range, in: text, contextWords: contextWords))
        }

        return snippets
    }

    /// `range`'in birkaç kelime öncesinden sonrasına kadar olan bölümü, metnin ORİJİNAL
    /// aralığını doğrudan dilimleyerek (kelimelere ayırıp yeniden birleştirmeden) döndürür —
    /// bu sayede "Süt Tozu," gibi noktalamadan önce araya boşluk girmez. Kesilen uçlara sadece
    /// gerçekten daha fazla metin varsa "…" eklenir; metin zaten "." ile bitiyorsa üstüne ikinci
    /// bir "…" eklenip "...." görüntüsü oluşmasın diye sondaki "…" atlanır.
    private func contextSnippet(around range: Range<String.Index>, in text: String, contextWords: Int) -> String {
        let startIndex = wordBoundaryIndex(in: text, movingBackwardFrom: range.lowerBound, wordCount: contextWords)
        let endIndex = wordBoundaryIndex(in: text, movingForwardFrom: range.upperBound, wordCount: contextWords)

        var snippet = String(text[startIndex..<endIndex]).trimmingCharacters(in: .whitespacesAndNewlines)

        if startIndex != text.startIndex {
            snippet = "…" + snippet
        }
        if endIndex != text.endIndex, !snippet.hasSuffix(".") {
            snippet += "…"
        }
        return snippet
    }

    private func wordBoundaryIndex(in text: String, movingBackwardFrom start: String.Index, wordCount: Int) -> String.Index {
        var idx = start
        var remaining = wordCount
        while idx > text.startIndex, remaining > 0 {
            while idx > text.startIndex, text[text.index(before: idx)].isWhitespace {
                idx = text.index(before: idx)
            }
            let wordEnd = idx
            while idx > text.startIndex, !text[text.index(before: idx)].isWhitespace {
                idx = text.index(before: idx)
            }
            guard idx != wordEnd else { break }
            remaining -= 1
        }
        return idx
    }

    private func wordBoundaryIndex(in text: String, movingForwardFrom start: String.Index, wordCount: Int) -> String.Index {
        var idx = start
        var remaining = wordCount
        while idx < text.endIndex, remaining > 0 {
            while idx < text.endIndex, text[idx].isWhitespace {
                idx = text.index(after: idx)
            }
            let wordStart = idx
            while idx < text.endIndex, !text[idx].isWhitespace {
                idx = text.index(after: idx)
            }
            guard idx != wordStart else { break }
            remaining -= 1
        }
        return idx
    }

    private var disclaimerNote: some View {
        Text("Bu sonuç bilgi amaçlıdır. Ciddi alerjin varsa ambalaj etiketini mutlaka kontrol et.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}

/// `text`, verilen genişlikte `.caption` fontuyla `lineLimit` satırdan fazlasına ihtiyaç
/// duyuyor mu diye gerçek metin ölçümüyle (UIKit `boundingRect`, SwiftUI düzen tahmini değil)
/// kontrol eder ve `isTruncated`'ı günceller. SADECE "Tamamını göster" butonunu gösterip
/// göstermeme kararı için; hiçbir alerjen/karar mantığına girmez.
private struct IngredientsTextTruncationMeasurer: View {
    let text: String
    let lineLimit: Int
    @Binding var isTruncated: Bool

    var body: some View {
        GeometryReader { geometry in
            Color.clear
                .onAppear { measure(width: geometry.size.width) }
                .onChange(of: geometry.size.width) { _, newWidth in measure(width: newWidth) }
        }
    }

    private func measure(width: CGFloat) {
        guard width > 0 else { return }
        let uiFont = UIFont.preferredFont(forTextStyle: .caption1)
        let boundingHeight = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: uiFont],
            context: nil
        ).height
        let lineCount = Int((boundingHeight / uiFont.lineHeight).rounded(.up))
        isTruncated = lineCount > lineLimit
    }
}

private struct HiddenInfoSheetContent: Identifiable {
    let id = UUID()
    let phrase: String
    let sentence: String
}
