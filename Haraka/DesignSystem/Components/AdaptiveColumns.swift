import SwiftUI

/// Two columns side by side when there is room, one column when there isn't.
///
/// It follows the horizontal size class rather than the device: an iPad in full screen is
/// `.regular` (two columns), while an iPhone, or an iPad app shown narrow in Split View, is
/// `.compact` (one column, leading content first). So a screen built with it adapts to
/// whatever space it gets. At accessibility text sizes it always uses one column: two columns of
/// very large text leave too little width and cut words off.
///
///     AdaptiveColumns {
///         SummaryHeader()
///         StatsRow()
///     } trailing: {
///         EffortPicker()
///         NotesField()
///     }
struct AdaptiveColumns<Leading: View, Trailing: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    private let leading: Leading
    private let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        if sizeClass == .regular && !typeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: Spacing.columnGap) {
                column { leading }
                column { trailing }
            }
        } else {
            column {
                leading
                trailing
            }
        }
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// A list of cards that becomes a grid when there is room: one column on iPhone, two or three
/// on iPad, depending on the width. Uses `LazyVGrid`, so long lists stay fast.
///
///     CardGrid {
///         ForEach(workouts) { WorkoutRow(plan: $0) }
///     }
struct CardGrid<Content: View>: View {
    /// Narrowest a card may get before the grid drops a column.
    static var minimumCardWidth: CGFloat { 320 }

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: Self.minimumCardWidth), spacing: Spacing.cardGap, alignment: .top)],
            spacing: Spacing.cardGap
        ) {
            content
        }
    }
}

extension View {
    /// Standard horizontal margins for a screen's content: 16 pt on iPhone, 20 pt on iPad so the
    /// content lines up with the large navigation title.
    func screenMargins() -> some View {
        modifier(ScreenMargins())
    }

    /// iPad: keeps a single column of cards or a form at a comfortable width, centred. Put it
    /// before `screenMargins()`. For screens with a small, centred title: a large title sits at
    /// the leading edge, so a centred column wouldn't line up with it. iPhone: no change.
    func readableColumn() -> some View {
        modifier(ReadableColumn())
    }

    /// The same as `readableColumn()`, for a `List` or `Form`. iPhone: no change.
    func readableListWidth() -> some View {
        modifier(ReadableListWidth())
    }

    /// iPad: a scroll view whose content is shorter than the screen shows it in the middle
    /// instead of at the top. iPhone: no change.
    func centersShortContent() -> some View {
        modifier(CentersShortContent())
    }

    /// The height of a chart or a small map: `compact` on iPhone, taller on iPad where there is room.
    func chartHeight(_ compact: CGFloat) -> some View {
        modifier(ChartHeight(compact: compact))
    }
}

private struct ReadableColumn: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: sizeClass == .regular ? Size.readableMaxWidth : nil, alignment: .leading)
            .frame(maxWidth: sizeClass == .regular ? .infinity : nil)
    }
}

private struct ReadableListWidth: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0

    /// `nil` keeps the list's own margins.
    private var margin: CGFloat? {
        let spare = (width - Size.readableMaxWidth) / 2
        return sizeClass == .regular && spare > Spacing.screenMarginRegular ? spare : nil
    }

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct CentersShortContent: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.defaultScrollAnchor(sizeClass == .regular ? .center : .top, for: .alignment)
    }
}

private struct ChartHeight: ViewModifier {
    let compact: CGFloat
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.frame(height: sizeClass == .regular ? compact * Size.chartScaleRegular : compact)
    }
}

private struct ScreenMargins: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, sizeClass == .regular ? Spacing.screenMarginRegular : Spacing.screenMargin)
    }
}

#Preview("AdaptiveColumns — iPhone") {
    ScrollView {
        AdaptiveColumns {
            HarakaCard { Text(verbatim: "Leading 1") }
            HarakaCard { Text(verbatim: "Leading 2") }
        } trailing: {
            HarakaCard { Text(verbatim: "Trailing 1") }
        }
        .screenMargins()
    }
    .background(.appBackground)
}

#Preview("AdaptiveColumns — iPad", traits: .fixedLayout(width: 1032, height: 700)) {
    ScrollView {
        AdaptiveColumns {
            HarakaCard { Text(verbatim: "Leading 1") }
            HarakaCard { Text(verbatim: "Leading 2") }
        } trailing: {
            HarakaCard { Text(verbatim: "Trailing 1") }
        }
        .screenMargins()
    }
    .background(.appBackground)
    .environment(\.horizontalSizeClass, .regular)
}
