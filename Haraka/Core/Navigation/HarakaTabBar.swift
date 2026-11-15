import SwiftUI

// HARAKA's custom tab bar. The native iPhone tab bar fits at most five items, so it cannot
// show the Member `+` beside five tabs; the team chose a custom bar for every role so all
// four look like the mockups. `TabView` still hosts the tabs (each keeps its own
// NavigationStack and state); only the system bar is hidden and replaced by `HarakaTabBar`.

/// A tab that can appear in `HarakaTabBar`. Each role's tab enum conforms to this.
protocol HarakaTab: Hashable, CaseIterable, Identifiable where AllCases == [Self] {
    var title: LocalizedStringResource { get }
    /// Outline SF Symbol name.
    var systemImage: String { get }
    /// UI-test identifier, e.g. "tab.member.home".
    var accessibilityIdentifier: String { get }
}

extension HarakaTab {
    var id: Self { self }
}

/// Floating pill tab bar: Ignite Tint capsule behind the selected tab, Slate for the others.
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
        .background(.surface, in: .capsule)
        .overlay {
            Capsule().strokeBorder(.border)
        }
        .shadow(color: .ink.opacity(0.08), radius: 16, y: 6)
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
                Image(systemName: tab.systemImage)
                    .font(.title3)
                    .frame(height: iconHeight)
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.haraka.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.primaryAction : Color.textSecondary)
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
struct HarakaBottomBar<TabValue: HarakaTab, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Spacing.small) {
            HarakaTabBar(selection: $selection)
            trailing
        }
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
/// with `HarakaBottomBar` stacked below it. Stacking — rather than overlaying — makes every
/// screen's content end above the bar, so nothing is hidden behind it.
struct HarakaTabScaffold<TabValue: HarakaTab, Root: View, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var root: (TabValue) -> Root
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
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
