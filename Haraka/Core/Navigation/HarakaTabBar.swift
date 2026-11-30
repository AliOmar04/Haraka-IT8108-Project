import SwiftUI

// HARAKA's custom tab bar. The native iPhone tab bar fits at most five items, so it cannot
// show the Member `+` beside five tabs; the team chose a custom bar for every role so all
// four look like the mockups. `TabView` still hosts the tabs (each keeps its own
// NavigationStack and state); only the system bar is hidden and replaced by `HarakaTabBar`.
//
// The bar and the `+` use iOS 26 Liquid Glass (`glassEffect`), like the native tab bar: the
// prototype's floating pill and circle keep their shape, colours and position, but screen
// content now scrolls underneath them. Glass is used for this navigation layer only; content
// (cards, lists) stays solid, as Apple's Human Interface Guidelines recommend.

/// A tab that can appear in `HarakaTabBar`. Each role's tab enum conforms to this.
protocol HarakaTab: Hashable, CaseIterable, Identifiable where AllCases == [Self] {
    var title: LocalizedStringResource { get }
    /// Symbol shown in the tab bar.
    var symbol: AppSymbol { get }
    /// UI-test identifier, e.g. "tab.member.home".
    var accessibilityIdentifier: String { get }
}

extension HarakaTab {
    var id: Self { self }
}

/// Floating Liquid Glass pill: Ignite Tint capsule behind the selected tab, Text Secondary
/// for the others. The glass draws its own edge highlight and shadow, so there is no border.
struct HarakaTabBar<TabValue: HarakaTab>: View {
    @Binding var selection: TabValue

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TabValue.allCases) { tab in
                TabBarButton(tab: tab, isSelected: tab == selection) {
                    selection = tab
                }
            }
        }
        .padding(Spacing.xSmall)
        .frame(minHeight: Size.tabBarHeight)
        // `.interactive()` makes the glass react to touches (it flexes and brightens under the finger).
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

private struct TabBarButton<TabValue: HarakaTab>: View {
    let tab: TabValue
    let isSelected: Bool
    let action: () -> Void

    /// Same icon slot height for every tab so the labels line up.
    @ScaledMetric(relativeTo: .title3) private var iconHeight: CGFloat = 26

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(symbol: tab.symbol)
                    .font(.title3)
                    .frame(height: iconHeight)
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.haraka.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.selectedItem : Color.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    Capsule().fill(.igniteTint)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(tab.accessibilityIdentifier)
        // Tab bars don't grow with Dynamic Type; long-press shows the enlarged item instead.
        .accessibilityShowsLargeContentViewer()
    }
}

/// The bottom bar area: `HarakaTabBar` plus an optional trailing view (the Member `+`),
/// inset from the screen edges. Capped at a moderate Dynamic Type size, like the system bar.
/// On iPad it keeps a phone-like width, centred, instead of stretching across the screen.
struct HarakaBottomBar<TabValue: HarakaTab, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var trailing: Trailing

    var body: some View {
        // One container for all the glass shapes in the bar, so the pill and the `+` are
        // rendered together: they share the same light and shadow, and blend into each other
        // when they come within `spacing` of one another.
        GlassEffectContainer(spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                HarakaTabBar(selection: $selection)
                trailing
            }
        }
        .frame(maxWidth: Size.tabBarMaxWidth)
        .padding(.horizontal, Spacing.screenMargin)
        .padding(.bottom, Spacing.xSmall)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

extension HarakaBottomBar where Trailing == EmptyView {
    init(selection: Binding<TabValue>) {
        self.init(selection: selection) { EmptyView() }
    }
}

/// A role's tab container: a `TabView` (each tab in its own NavigationStack, system bar hidden)
/// with `HarakaBottomBar` floating over the bottom edge.
///
/// `safeAreaBar` (iOS 26) does two things. It shrinks every tab's safe area by the bar's height,
/// so the last row of a list still comes to rest *above* the bar and nothing is hidden. And
/// scrolling content passes *underneath* the glass, with the same soft scroll-edge effect the
/// system tab bar uses.
struct HarakaTabScaffold<TabValue: HarakaTab, Root: View, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var root: (TabValue) -> Root
    @ViewBuilder var trailing: Trailing

    var body: some View {
        TabView(selection: $selection) {
            ForEach(TabValue.allCases) { tab in
                Tab(value: tab) {
                    NavigationStack {
                        root(tab)
                    }
                    .toolbar(.hidden, for: .tabBar)
                }
            }
        }
        .safeAreaBar(edge: .bottom) {
            HarakaBottomBar(selection: $selection) {
                trailing
            }
        }
        .background(.appBackground)
    }
}

extension HarakaTabScaffold where Trailing == EmptyView {
    init(selection: Binding<TabValue>, @ViewBuilder root: @escaping (TabValue) -> Root) {
        self.init(selection: selection, root: root) { EmptyView() }
    }
}
