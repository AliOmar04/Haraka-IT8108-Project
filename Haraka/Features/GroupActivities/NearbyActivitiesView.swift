import MapKit
import SwiftUI

/// Screen 5.1 Nearby Activities Map · Feature F5 · Owner: Mohammed.
///
/// A MapKit map of group walks, runs, rides and classes near the member. Category chips filter
/// the pins (including Women-only), the search bar moves the map to an area, and tapping a pin
/// shows a preview card with a one-tap Join, so the member doesn't need to leave the map.
struct NearbyActivitiesView: View {
    @Environment(GroupActivityStore.self) private var store
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var locator = LocationProvider()
    @State private var filter: ActivityFilter = .all
    @State private var selectedID: GroupActivity.ID?
    @State private var position: MapCameraPosition = .region(Self.manama)
    @State private var searchText = ""
    @State private var searchFailed = false

    /// Where the map starts: central Manama, about 9 km across, so nearby activities are far
    /// enough apart to tap (zoomed out to all of Bahrain, pins a few hundred metres apart overlap).
    static let manama = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 26.236, longitude: 50.585),
        latitudinalMeters: 9000,
        longitudinalMeters: 9000
    )

    /// Where place search looks: all of Bahrain.
    static let bahrain = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 26.07, longitude: 50.55),
        span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.4)
    )

    /// The area that shows all these activities with some room around them. It is never smaller than
    /// about 4 km, so a single activity still has streets and place names around it.
    static func region(showing activities: [GroupActivity]) -> MKCoordinateRegion {
        let latitudes = activities.map(\.location.latitude)
        let longitudes = activities.map(\.location.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return manama }
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: MKCoordinateSpan(
                latitudeDelta: max((north - south) * 1.5, 0.04),
                longitudeDelta: max((east - west) * 1.5, 0.04)
            )
        )
    }

    private var visibleActivities: [GroupActivity] {
        store.activities(matching: filter)
    }

    private var selectedActivity: GroupActivity? {
        selectedID.flatMap { id in visibleActivities.first { $0.id == id } }
    }

    var body: some View {
        // The map fills the whole screen behind everything. The preview card sits in a layout
        // layer on top and leaves room for the floating tab bar (a map doesn't scroll, so it
        // doesn't get that room automatically).
        VStack {
            Spacer(minLength: 0)
            if let activity = selectedActivity {
                ActivityPreviewCard(activity: activity, from: locator.location)
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.bottom, tabBarHeight + Spacing.small)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if store.didFailToLoad {
                loadFailedCard
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.bottom, tabBarHeight + Spacing.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            map
        }
        .navigationTitle("Group Activities")
        .navigationBarTitleDisplayMode(.inline)
        .alert("No place found", isPresented: $searchFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try another area, for example Seef, Riffa or Muharraq.")
        }
        .navigationDestination(for: ActivityDetailsRoute.self) { route in
            ActivityDetailsView(activityID: route.id)
        }
        .onChange(of: filter) {
            // Close the preview if its activity is filtered out.
            if selectedActivity == nil { selectedID = nil }
            // Show every matching activity, or go back to the nearby view for "All".
            withAnimation {
                position = .region(filter == .all ? Self.manama : Self.region(showing: visibleActivities))
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .task {
            await locator.requestLocation()
        }
    }

    /// Shown instead of the pins when the activities couldn't be loaded (for example no internet).
    private var loadFailedCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Couldn't load activities")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text("Check your internet connection and try again.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                PillButton("Try Again") {
                    Task { await store.load() }
                }
                .accessibilityIdentifier("activity.retry")
            }
        }
    }

    private var map: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(visibleActivities) { activity in
                Annotation(activity.title, coordinate: activity.location.coordinate, anchor: .bottom) {
                    ActivityPin(type: activity.type, isSelected: activity.id == selectedID) {
                        withAnimation(.snappy) { selectedID = activity.id }
                    }
                    .accessibilityLabel(Text("\(activity.title), \(activity.place)"))
                    .accessibilityIdentifier("activity.pin.\(activity.id)")
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                AreaSearchField(text: $searchText) {
                    Task { await searchArea() }
                }
                .padding(.top, Spacing.cardGap)
                FilterChips(selection: $filter)
                if locator.isDenied {
                    LocationOffNotice(text: "Location is off. Distances are from central Manama.")
                        .frame(maxWidth: Size.controlMaxWidth)
                        .screenMargins()
                }
            }
        }
    }

    /// Moves the map to the area the member searched for, using Apple's place search.
    private func searchArea() async {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = Self.bahrain
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let place = response.mapItems.first else {
                searchFailed = true
                return
            }
            withAnimation {
                position = .region(MKCoordinateRegion(
                    center: place.location.coordinate,
                    latitudinalMeters: 4000,
                    longitudinalMeters: 4000
                ))
            }
        } catch {
            searchFailed = true
        }
    }
}

/// Opens Screen 5.2 for one activity.
struct ActivityDetailsRoute: Hashable {
    let id: GroupActivity.ID
}

/// A map pin: the activity's icon in a circle. The selected pin is filled orange.
private struct ActivityPin: View {
    let type: ActivityType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(symbol: type.symbol)
                .font(.haraka.headline)
                .foregroundStyle(isSelected ? Color.textOnAction : Color.igniteStrong)
                .frame(width: Size.iconCircle, height: Size.iconCircle)
                .background(isSelected ? Color.primaryAction : Color.surface, in: .circle)
                .overlay {
                    Circle().strokeBorder(Color.primaryAction, lineWidth: 2)
                }
                .scaleEffect(isSelected ? 1.15 : 1)
                .frame(minWidth: Size.minTouchTarget, minHeight: Size.minTouchTarget)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Search box floating over the map, in Liquid Glass like the filter chips. Searching moves the map.
private struct AreaSearchField: View {
    @Binding var text: String
    let onSearch: () -> Void

    var body: some View {
        HStack(spacing: Spacing.small) {
            Image(symbol: .search)
                .foregroundStyle(.textSecondary)
                .accessibilityHidden(true)
            TextField("Search area, e.g. Seef, Riffa", text: $text)
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .submitLabel(.search)
                .onSubmit(onSearch)
                .autocorrectionDisabled()
                .accessibilityIdentifier("activity.search")
        }
        .padding(.horizontal, Spacing.cardPadding)
        .frame(minHeight: Size.minTouchTarget)
        .glassEffect(.regular, in: .capsule)
        .screenMargins()
    }
}

/// The category chips, floating over the top of the map in Liquid Glass (they are controls,
/// not content). The selected chip is tinted orange.
private struct FilterChips: View {
    @Binding var selection: ActivityFilter

    var body: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: Spacing.small) {
                HStack(spacing: Spacing.small) {
                    ForEach(ActivityFilter.allCases) { filter in
                        chip(filter)
                    }
                }
                .padding(.vertical, Spacing.xSmall)
            }
            .screenMargins()
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, Spacing.xSmall)
    }

    private func chip(_ filter: ActivityFilter) -> some View {
        let isSelected = filter == selection
        return Button {
            selection = filter
        } label: {
            Text(filter.title)
                .font(.haraka.pill)
                .foregroundStyle(isSelected ? Color.textOnAction : Color.textPrimary)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.minTouchTarget)
                .glassEffect(
                    isSelected ? .regular.tint(.primaryAction).interactive() : .regular.interactive(),
                    in: .capsule
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("activity.filter.\(filter.identifier)")
    }
}

#Preview("Nearby Activities") {
    NavigationStack {
        NearbyActivitiesView()
    }
    .environment(GroupActivityStore())
}

#Preview("Nearby Activities — Dark") {
    NavigationStack {
        NearbyActivitiesView()
    }
    .environment(GroupActivityStore())
    .preferredColorScheme(.dark)
}
