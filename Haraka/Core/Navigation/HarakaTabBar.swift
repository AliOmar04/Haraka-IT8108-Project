import SwiftUI

// HARAKA's tab bar is the system tab bar. On iOS 26 `TabView` draws it in Liquid Glass by
// itself (floating capsule, translucent highlight, shrinks while you scroll), so the app only
// supplies the tabs and the tint. Each tab keeps its own NavigationStack and state.
//
// The Member `+` (Quick Log) is not a tab, so the system bar can't show it. It floats above the
// bar's trailing end as its own Liquid Glass circle, only on the screens that ask for it
// (`showsFloatingAction()`), so it doesn't cover every screen. Glass is used for this navigation layer
// only; content (cards, lists) stays solid, as Apple's Human Interface Guidelines recommend.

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

/// A role's tab container: a `TabView` (each tab in its own NavigationStack) drawn with the
/// system tab bar, plus an optional floating view (the Member `+`) above the bar's trailing end.
/// The floating view shows only while a screen that asked for it (`showsFloatingAction()`) is on screen.
///
/// The system bar already makes scroll views leave room for it and lets content scroll under the
/// glass, so screens need no extra bottom padding for the bar itself. They only need room for the
/// floating `+`, which `floatingTabBarHeight` reports (0 when there is no `+`). Screens that pin
/// something to the bottom (a map card, a bottom button) read it and add that much padding.
struct HarakaTabScaffold<TabValue: HarakaTab, Root: View, Trailing: View>: View {
    @Binding var selection: TabValue
    @ViewBuilder var root: (TabValue) -> Root
    @ViewBuilder var trailing: Trailing

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// Height of the home-indicator area at the bottom of the screen (0 on devices without one).
    @State private var bottomSafeArea: CGFloat = 0
    /// The screens showing now that hide the bar (see `hidesFloatingTabBar()`), e.g. a chat.
    @State private var screensHidingBar: Set<UUID> = []
    /// The screens showing now that want the floating `+` (see `showsFloatingAction()`).
    @State private var screensShowingTrailing: Set<UUID> = []

    private var isBarHidden: Bool { !screensHidingBar.isEmpty }

    private var hasTrailing: Bool { Trailing.self != EmptyView.self }

    private var isTrailingShown: Bool {
        hasTrailing && !isBarHidden && !screensShowingTrailing.isEmpty
    }

    /// Room the floating `+` takes above whatever it floats over. 0 on screens without it, so
    /// they don't keep empty space at the bottom.
    private var trailingClearance: CGFloat {
        isTrailingShown ? Size.quickLogButton + Spacing.cardGap : 0
    }

    /// How far above the bottom safe area the `+` floats. On iPhone the bar sits at the bottom, so
    /// the `+` clears it; on iPad the system puts the bar at the top, so the `+` sits near the corner.
    private var trailingBottomPadding: CGFloat {
        guard horizontalSizeClass == .compact else { return Spacing.screenMargin }
        return max(0, Size.tabBarHeight + Size.tabBarBottomGap - bottomSafeArea) + Spacing.cardGap
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(TabValue.allCases) { tab in
                Tab(value: tab) {
                    NavigationStack {
                        root(tab)
                    }
                    .toolbar(isBarHidden ? .hidden : .automatic, for: .tabBar)
                } label: {
                    Label {
                        Text(tab.title)
                    } icon: {
                        Image(symbol: tab.symbol)
                    }
                }
                .accessibilityIdentifier(tab.accessibilityIdentifier)
            }
        }
        .tint(Color.selectedItem)
        .environment(\.floatingTabBarHeight, trailingClearance)
        .environment(\.screensHidingTabBar, $screensHidingBar)
        .environment(\.screensShowingFloatingAction, $screensShowingTrailing)
        .onGeometryChange(for: CGFloat.self) { geometry in
            geometry.safeAreaInsets.bottom
        } action: { inset in
            bottomSafeArea = inset
        }
        .overlay(alignment: .bottomTrailing) {
            if isTrailingShown {
                trailing
                    .padding(.trailing, Spacing.screenMargin)
                    .padding(.bottom, trailingBottomPadding)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .harakaAnimation(Motion.quick, value: isTrailingShown)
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

    /// Set by a tab scaffold so a screen can show the floating `+` (`showsFloatingAction()`).
    /// `nil` outside a tab scaffold.
    @Entry var screensShowingFloatingAction: Binding<Set<UUID>>? = nil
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

    /// Shows the floating `+` (Member Quick Log) while this screen is showing. Put it on a tab's
    /// main screen: opening a screen on top of it, or switching tab, hides the `+` again.
    func showsFloatingAction() -> some View {
        modifier(ShowsFloatingActionModifier())
    }
}

private struct ShowsFloatingActionModifier: ViewModifier {
    @Environment(\.screensShowingFloatingAction) private var screensShowingFloatingAction
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { _ = screensShowingFloatingAction?.wrappedValue.insert(id) }
            .onDisappear { _ = screensShowingFloatingAction?.wrappedValue.remove(id) }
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
