import SwiftUI

/// Member › Train tab root — Screen 4.1 Train Hub · Feature F4 · Owner: Mohammed.
///
/// The central place for exercise. A search bar and a For You / Library / History control
/// organise the content. Starting any workout opens Active Workout (4.2) full screen.
struct TrainRootView: View {
    @Environment(WorkoutStore.self) private var store

    @State private var segment: TrainSegment = .forYou
    @State private var searchText = ""
    /// The workout shown in the full-screen Active Workout flow, if one is running.
    @State private var activeWorkout: WorkoutPlan?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if searchText.isEmpty {
                    Picker("Section", selection: $segment) {
                        ForEach(TrainSegment.allCases) { segment in
                            Text(segment.title).tag(segment)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("train.segment")

                    content
                } else {
                    TrainSearchResults(query: searchText, start: start)
                }
            }
            .padding(.horizontal, Spacing.screenMargin)
            .padding(.bottom, Spacing.cardGap)
            .frame(maxWidth: Size.readableContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(.appBackground)
        .navigationTitle("Train")
        .navigationBarTitleDisplayMode(.large)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .automatic),
            prompt: "Workouts, exercises, programs"
        )
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .navigationDestination(for: TrainDestination.self) { destination in
            destination.screen
        }
        .fullScreenCover(item: $activeWorkout) { plan in
            ActiveWorkoutFlow(plan: plan)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.cardGap * 3)
        } else if store.didFailToLoad {
            ContentUnavailableView {
                Label("Couldn't load your workouts", symbol: .train)
            } actions: {
                Button("Try Again") {
                    Task { await store.load() }
                }
            }
        } else {
            switch segment {
            case .forYou: ForYouSection(start: start)
            case .library: LibrarySection(start: start)
            case .history: HistorySection()
            }
        }
    }

    private func start(_ plan: WorkoutPlan) {
        activeWorkout = plan
    }
}

/// The For You / Library / History control.
enum TrainSegment: String, CaseIterable, Identifiable {
    case forYou
    case library
    case history

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .forYou: "For You"
        case .library: "Library"
        case .history: "History"
        }
    }
}

/// Screens pushed from the Train Hub that belong to other features.
enum TrainDestination: Hashable {
    /// Screen 5.1 Nearby Activities map (Feature 5).
    case groupActivities
    /// Screen 14.1 Find an Expert (Feature 14).
    case findExpert

    @ViewBuilder
    var screen: some View {
        switch self {
        case .groupActivities:
            PlaceholderScreen(title: "Group Activities", screen: "5.1 Nearby Map", feature: "F5", owner: "Mohammed")
        case .findExpert:
            PlaceholderScreen(title: "Find an Expert", screen: "14.1 Find an Expert", feature: "F14", owner: "Tariq")
        }
    }
}

#Preview("Train Hub") {
    NavigationStack {
        TrainRootView()
    }
    .environment(WorkoutStore())
}

#Preview("Train Hub — Dark") {
    NavigationStack {
        TrainRootView()
    }
    .environment(WorkoutStore())
    .preferredColorScheme(.dark)
}
