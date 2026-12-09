import SwiftUI

/// Bir ürünün kontrol sonucunu (durum kartı, ürün satırı, "neden" açıklaması, içindekiler)
/// gösteren paylaşılan görünüm. Hem ana arama ekranında hem de alternatif ürün detay
/// ekranında kullanılır.
struct ProductResultView: View {
    let result: ProductCheckResult

    @State private var hiddenInfoSheet: HiddenInfoSheetContent?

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
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: info.icon)
                .font(.system(size: 28))
                .foregroundStyle(info.color)

            VStack(alignment: .leading, spacing: 2) {
                Text(info.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                if let subtitle = info.subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(info.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
    }

    private var statusInfo: (icon: String, title: String, subtitle: String?, color: Color) {
        if result.isCosmeticNotSupported {
            return ("drop.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }

        if result.isMissingIngredientsHeading {
            return ("questionmark.circle.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }

        switch result.status {
        case .unsafe:
            let names = (result.matchedAllergens.map(\.displayName) + result.matchedCustomTerms)
                .sorted()
                .joined(separator: ", ")
            return ("exclamationmark.octagon.fill", "Uygun değil", "\(names) içeriyor", .red)
        case .caution:
            let names = result.matchedTraces.map(\.displayName).sorted().joined(separator: ", ")
            return ("exclamationmark.triangle.fill", "Dikkat", "Eser miktarda \(names) içerebilir", .orange)
        case .safe:
            return ("checkmark.circle.fill", "Uygun görünüyor", nil, .green)
        case .unknown:
            return ("questionmark.circle.fill", "Emin değiliz", HistoryFormatting.unknownReasonText(for: result), .gray)
        }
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

    @ViewBuilder
    private var productThumbnail: some View {
        if let imageURL = result.product.imageURL {
            AsyncImage(url: imageURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color(.secondarySystemGroupedBackground)
            }
        } else {
            Color(.secondarySystemGroupedBackground)
        }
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
                VStack(alignment: .leading, spacing: 2) {
                    Text("İçindekiler")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text(highlightedIngredientsText(ingredients))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

                if !reason.isEmpty {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

    private var disclaimerNote: some View {
        Text("Bu sonuç bilgi amaçlıdır. Ciddi alerjin varsa ambalaj etiketini mutlaka kontrol et.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}

private struct HiddenInfoSheetContent: Identifiable {
    let id = UUID()
    let phrase: String
    let sentence: String
}
