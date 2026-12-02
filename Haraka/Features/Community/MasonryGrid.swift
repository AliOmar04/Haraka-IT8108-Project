import SwiftUI

/// Cards in as many columns as fit (one on iPhone, two or more on iPad), where each card goes into
/// the column that is currently shortest, like the feeds of other apps. Short cards don't leave
/// gaps beside tall ones, and the feed still reads roughly newest to oldest.
///
/// `CardGrid` puts cards in rows, so a short card leaves empty space beside a tall one. It is also
/// a `LazyVGrid`, which guesses the height of rows it hasn't built yet. A feed has few enough cards
/// to build them all, so this layout measures exactly.
///
///     MasonryGrid {
///         ForEach(posts) { PostCard(post: $0) }
///     }
struct MasonryGrid: Layout {
    /// Narrowest a card may get before the grid drops a column. Same as `CardGrid`.
    var minimumCardWidth: CGFloat = CardGrid<EmptyView>.minimumCardWidth
    var spacing: CGFloat = Spacing.cardGap

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = usableWidth(proposal)
        let placed = place(subviews, width: width)
        return CGSize(width: width, height: placed.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = place(subviews, width: bounds.width)
        let proposal = ProposedViewSize(width: placed.columnWidth, height: nil)

        for (index, origin) in placed.origins.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                anchor: .topLeading,
                proposal: proposal
            )
        }
    }

    // MARK: Measuring

    private struct Placement {
        var origins: [CGPoint]
        var columnWidth: CGFloat
        var height: CGFloat
    }

    private func usableWidth(_ proposal: ProposedViewSize) -> CGFloat {
        guard let width = proposal.width, width.isFinite else { return minimumCardWidth }
        return width
    }

    private func columnCount(for width: CGFloat) -> Int {
        max(1, Int((width + spacing) / (minimumCardWidth + spacing)))
    }

    /// Puts each card at the top of the shortest column.
    private func place(_ subviews: Subviews, width: CGFloat) -> Placement {
        let count = columnCount(for: width)
        let columnWidth = (width - spacing * CGFloat(count - 1)) / CGFloat(count)
        let proposal = ProposedViewSize(width: columnWidth, height: nil)

        var columnHeights = Array(repeating: CGFloat.zero, count: count)
        var origins: [CGPoint] = []
        for subview in subviews {
            // The first of the shortest columns, so equal columns fill left to right.
            let column = columnHeights.indices.min { columnHeights[$0] < columnHeights[$1] } ?? 0
            origins.append(CGPoint(x: CGFloat(column) * (columnWidth + spacing), y: columnHeights[column]))
            columnHeights[column] += subview.sizeThatFits(proposal).height + spacing
        }
        let tallest = columnHeights.max() ?? 0
        return Placement(origins: origins, columnWidth: columnWidth, height: max(tallest - spacing, 0))
    }
}

#Preview("MasonryGrid") {
    ScrollView {
        MasonryGrid {
            ForEach(0..<6) { index in
                HarakaCard {
                    Text(verbatim: String(repeating: "Card \(index) ", count: 3 + (index % 3) * 8))
                }
            }
        }
        .screenMargins()
    }
    .background(.appBackground)
}
