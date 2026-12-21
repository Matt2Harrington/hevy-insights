import SwiftUI

/// Lays panels out in as many equal columns as the width allows, placing each panel in
/// whichever column is shortest so far.
///
/// One column on a phone-width window, two on a wide one such as an open iPhone Duo. Because
/// this is a layout and not a switch between two view trees, panels keep their identity and
/// state when the window changes size.
struct BalancedColumns: Layout {
    var minimumColumnWidth: CGFloat = 320
    var maximumColumns = 2
    /// Space between columns.
    var spacing: CGFloat = Theme.columnGap
    /// Space between one panel and the next below it.
    var rowSpacing: CGFloat = Theme.gap

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? minimumColumnWidth
        return CGSize(width: width, height: arrange(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrange(width: bounds.width, subviews: subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                // Propose no height, exactly as when measuring. A fixed height makes a stack
                // split it evenly among its children, which truncates wrapped text.
                proposal: ProposedViewSize(width: frame.width, height: nil)
            )
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        guard width.isFinite, width > 0, !subviews.isEmpty else { return ([], 0) }
        let fitting = Int((width + spacing) / (minimumColumnWidth + spacing))
        let count = max(1, min(maximumColumns, subviews.count, fitting))
        let columnWidth = (width - spacing * CGFloat(count - 1)) / CGFloat(count)

        var heights = [CGFloat](repeating: 0, count: count)
        var frames: [CGRect] = []
        for subview in subviews {
            let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0
            let size = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil))
            let y = heights[column] == 0 ? 0 : heights[column] + rowSpacing
            frames.append(
                CGRect(x: CGFloat(column) * (columnWidth + spacing), y: y, width: columnWidth, height: size.height)
            )
            heights[column] = y + size.height
        }
        return (frames, heights.max() ?? 0)
    }
}
