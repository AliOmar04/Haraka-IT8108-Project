import SwiftUI

// HARAKA's custom tab bar. The native iPhone tab bar fits at most five items, so it cannot
// show the Member `+` beside five tabs; the team chose a custom bar for every role so all
// four look like the mockups. `TabView` still hosts the tabs (each keeps its own
// NavigationStack and state); only the system bar is hidden and replaced by `HarakaTabBar`.
//
// The bar and the `+` use iOS 26 Liquid Glass (`glassEffect`) and copy the system tab bar's
// measurements: 62 pt tall, 21 pt above the bottom of the screen, filled icons with 11 pt
// labels, and a translucent highlight that slides to the selected tab. The prototype's
// floating pill, orange selected tab and orange `+` are kept. Glass is used for this
// navigation layer only; content (cards, lists) stays solid, as Apple's Human Interface
// Guidelines recommend.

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

/// Floating Liquid Glass pill. The selected tab is orange on a translucent orange highlight;
/// the others use Text Primary, like the system tab bar. The glass draws its own edge
/// highlight and shadow, so there is no border.
struct HarakaTabBar<TabValue: HarakaTab>: View {
    @Binding var selection: TabValue

    /// Lets the highlight move smoothly from the old tab to the new one.
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TabValue.allCases) { tab in
                TabBarButton(tab: tab, isSelected: tab == selection, highlight: highlight) {
                    selection = tab
                }
            }
        }
        // Only the highlight slides; the screen itself still switches instantly (Design Document).
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: selection)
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
    let highlight: Namespace.ID
    let action: () -> Void

    /// Same icon slot height for every tab so the labels line up.
    @ScaledMetric(relativeTo: .title2) private var iconHeight: CGFloat = 28

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(symbol: tab.symbol)
                    .symbolVariant(.fill)
                    .font(.title2)
                    .frame(height: iconHeight)
                    // The icon of the tab you just opened bounces.
                    .symbolEffect(.bounce, options: .nonRepeating, value: isSelected)
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.haraka.tabLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.selectedItem : Color.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xSmall)
            // Fill the bar's height (62 pt minus its 4 pt padding) so the highlight has the
            // same 4 pt inset all round as the system tab bar's.
            .frame(minHeight: Size.tabBarHeight - Spacing.xSmall * 2)
            .background {
                if isSelected {
                    // Translucent, so the glass still shows through (unlike a solid fill).
                    Capsule()
                        .fill(Color.selectedItem.opacity(0.14))
                        .matchedGeometryEffect(id: "highlight", in: highlight)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        // A light selection tick when a tab becomes the selected one.
        .sensoryFeedback(.selection, trigger: isSelected) { _, selected in selected }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(tab.accessibilityIdentifier)
        // Tab bars don't grow with Dynamic Type; long-press shows the enlarged item instead.
        .accessibilityShowsLargeContentViewer()
    }
}

/// The bottom bar area: `HarakaTabBar` plus an optional floating view (the Member `+`) above
/// its trailing end, inset from the screen edges. Capped at a moderate Dynamic Type size, like the system bar.
/// On iPad it keeps a phone-like width, centred, instead of stretching across the screen.
struct HarakaBottomBar<TabValue: HarakaTab, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var trailing: Trailing

    var body: some View {
        // One container for all the glass shapes in the bar, so the pill and the `+` are
        // rendered together: they share the same light and shadow, and blend into each other
        // when they come within `spacing` of one another.
        GlassEffectContainer(spacing: Spacing.small) {
            // The pill takes the whole width and the `+` sits in its own row above its trailing
            // end, `cardGap` clear of the pill, so the two glass shapes stay separate at rest.
            // The row is part of the bar area (not an overlay), so touches on the `+` reach it.
            VStack(alignment: .trailing, spacing: Spacing.cardGap) {
                trailing
                HarakaTabBar(selection: $selection)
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
/// `safeAreaBar` (iOS 26) makes scroll views inside every tab leave room for the bar, so the
/// last row of a list still comes to rest *above* the bar, while scrolling content passes
/// *underneath* the glass with the same soft scroll-edge effect the system tab bar uses.
///
/// Screens that don't scroll (e.g. a full-screen map) don't get that room automatically, because
/// SwiftUI safe areas stop at the NavigationStack. Those screens read `floatingTabBarHeight`
/// from the environment and leave that much space at the bottom themselves.
struct HarakaTabScaffold<TabValue: HarakaTab, Root: View, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var root: (TabValue) -> Root
    @ViewBuilder var trailing: Trailing

    /// Height of the home-indicator area at the bottom of the screen (0 on devices without one).
    @State private var bottomSafeArea: CGFloat = 0
    /// Measured height of the bar (it can grow a little with Dynamic Type).
    @State private var barHeight: CGFloat = Size.tabBarHeight
    /// The screens showing now that hide the bar (see `hidesFloatingTabBar()`), e.g. a chat.
    @State private var screensHidingBar: Set<UUID> = []

    private var isBarHidden: Bool { !screensHidingBar.isEmpty }

    /// How far the bar reaches above the bottom safe area (home indicator).
    private var heightAboveSafeArea: CGFloat {
        max(0, barHeight - max(0, bottomSafeArea + Spacing.xSmall - Size.tabBarBottomGap))
    }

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
        .environment(\.floatingTabBarHeight, isBarHidden ? 0 : heightAboveSafeArea)
        .environment(\.screensHidingTabBar, $screensHidingBar)
        .safeAreaBar(edge: .bottom) {
            if !isBarHidden {
                HarakaBottomBar(selection: $selection) {
                    trailing
                }
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.size.height
                } action: { height in
                    barHeight = height
                }
                // `safeAreaBar` places the bar above the home-indicator area. The system tab bar sits
                // lower, partly inside that area, 21 pt from the bottom of the screen, so move it down.
                .offset(y: max(0, bottomSafeArea + Spacing.xSmall - Size.tabBarBottomGap))
            }
        }
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.safeAreaInsets.bottom
        } action: { inset in
            bottomSafeArea = inset
        }
        .background(.appBackground)
    }
}

extension EnvironmentValues {
    /// How much of the screen the floating tab bar covers above the bottom safe area, or 0 outside
    /// a tab scaffold. Screens pushed inside a tab add this as bottom padding to anything pinned to
    /// the bottom (a map card, a bottom button), so it isn't hidden behind the bar. Screens shown
    /// as a sheet or full screen cover the tab bar, so they must not add it.
    @Entry var floatingTabBarHeight: CGFloat = 0

    /// Set by a tab scaffold so a pushed screen can hide the floating tab bar (`hidesFloatingTabBar()`).
    /// `nil` outside a tab scaffold.
    @Entry var screensHidingTabBar: Binding<Set<UUID>>? = nil
}

extension View {
    /// Lets a scroll view inside a tab scroll far enough that its last row rests above the floating
    /// tab bar, instead of under it. Does nothing outside a tab scaffold or while the bar is hidden.
    func clearsFloatingTabBar() -> some View {
        modifier(ClearsFloatingTabBarModifier())
    }

    /// Hides the floating tab bar while this screen is showing. For a screen with its own bar at
    /// the bottom, such as the message bar of a chat, which the tab bar would sit on top of.
    func hidesFloatingTabBar() -> some View {
        modifier(HidesFloatingTabBarModifier())
    }
}

private struct HidesFloatingTabBarModifier: ViewModifier {
    @Environment(\.screensHidingTabBar) private var screensHidingTabBar
    /// Each screen adds and removes only itself. When one of these screens opens another (the AI chat
    /// opens the week plan), the first one disappears last, and must not bring the bar back.
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { _ = screensHidingTabBar?.wrappedValue.insert(id) }
            .onDisappear { _ = screensHidingTabBar?.wrappedValue.remove(id) }
    }
}

extension HarakaTabScaffold where Trailing == EmptyView {
    init(selection: Binding<TabValue>, @ViewBuilder root: @escaping (TabValue) -> Root) {
        self.init(selection: selection, root: root) { EmptyView() }
    }
}

private struct ClearsFloatingTabBarModifier: ViewModifier {
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    func body(content: Content) -> some View {
        content.contentMargins(.bottom, tabBarHeight, for: .scrollContent)
    }
}
