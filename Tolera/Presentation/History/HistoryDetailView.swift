import SwiftUI

/// Tek bir geçmiş kaydının detayı. YENİ bir analiz yapmaz; `row.result` (satırda zaten
/// güncel profille hesaplanmış `ProductCheckResult`) kullanılır. `row.entry.snapshotStatus`
/// (tarama anının donmuş görüntüsü) bu View'da da hiçbir yerde kullanılmaz — bkz. `HistoryView`.
/// Görünüm `ProductResultView` ile aynıdır (ürün satırı, durum kartı, "Neden bu sonuç?",
/// vurgulu içindekiler); altına sadece tarama bilgisi ve silme eklenir.
struct HistoryDetailView: View {
    let row: HistoryRow
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if row.statusChanged {
                    statusChangedNotice
                }

                ProductResultView(result: row.result)

                scanInfoSection

                deleteButton
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(HistoryFormatting.displayName(for: row.entry))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Bu kayıt silinsin mi?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Sil", role: .destructive) {
                onDelete()
                dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var statusChangedNotice: some View {
        Text("Bu ürün taradığın sırada farklı bir sonuç vermişti. Profilin değiştiği için güncel sonuç gösteriliyor.")
            .font(.footnote)
            .foregroundStyle(.orange)
    }

    private var scanInfoRows: [(label: String, value: String)] {
        var rows: [(label: String, value: String)] = []
        if let barcode = row.entry.barcode, !barcode.isEmpty {
            rows.append(("Barkod", barcode))
        }
        rows.append(("Kaynak", HistoryFormatting.sourceText(for: row.entry.source)))
        rows.append(("Tarih", Self.scanDateText(row.entry.scannedAt)))
        return rows
    }

    private var scanInfoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tarama bilgisi")
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                ForEach(Array(scanInfoRows.enumerated()), id: \.offset) { index, item in
                    if index > 0 {
                        Divider().padding(.leading, 14)
                    }
                    scanInfoRow(label: item.label, value: item.value)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func scanInfoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .foregroundStyle(.primary)
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Text("Bu kaydı sil")
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.red)
        .padding(.top, 8)
    }

    /// İstenen biçim: "6 Ara 2026, 20:02" — sistem dili ne olursa olsun hep Türkçe.
    private static func scanDateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        return formatter.string(from: date)
    }
}
