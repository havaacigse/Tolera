import SwiftUI

/// Değişken genişlikli öğeleri (etiket, rozet vb.) satıra sığdığı kadar yan yana,
/// sığmayınca alt satıra dizen basit bir layout. Her alt görünüme ölçüm/yerleştirme sırasında
/// kendi (tüm satırın) genişliğini EN FAZLA bu kadar olacak şekilde önerir — bu sayede tek
/// başına bir satıra sığmayan (ör. çok uzun bir etiket) bir alt görünüm, kendi içinde
/// (Text ise birden çok satıra) sararak bu layout'un genişliğini asla aşmaz.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x + size.width > width, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        y += rowHeight
        return CGSize(width: width.isFinite ? width : x, height: y)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: maxWidth, height: nil))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
