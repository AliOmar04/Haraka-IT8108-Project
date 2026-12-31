import SwiftUI

/// Coach › Clients tab root — Screen 13.1 Coach Dashboard · Feature F13 · Owner: Tariq.
///
/// The coach's home: workload at a glance, a "Needs attention" list that turns client data into
/// tasks (review a workout, nudge an inactive client, approve an AI plan), the next session with
/// a one-tap Join, and a link to the program library.
struct CoachDashboardRootView: View {
    @Environment(CoachStore.self) private var store
    @Environment(AppState.self) private var appState
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The dashboard shows the most urgent tasks; "See all" shows the rest.
    private let attentionLimit = 3

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                content
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .clearsFloatingTabBar()
        // Pull down for clients' newly sent workouts and bookings.
        .refreshable { await store.load() }
        .background(.appBackground)
        .navigationTitle("Clients")
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.large)
        .task {
            // Every time, so a plan or workout that arrived since the last visit is here.
            await store.load()
        }
        .coachDestinations()
    }

    /// "Fitness Coach · Coach Sara M." confirms the user is in the Coach workspace.
    private var subtitle: Text {
        if let name = appState.currentUser?.name {
            Text("Fitness Coach · Coach \(name)")
        } else {
            Text("Fitness Coach")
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
                Label("Couldn't load your clients", symbol: .people)
            } actions: {
                Button("Try Again") {
                    Task { await store.load() }
                }
            }
        } else {
            stats

            // iPhone: one column, as in the prototype. iPad: tasks on the left, the next session
            // and programs on the right.
            AdaptiveColumns {
                attention
            } trailing: {
                if let session = store.nextSession {
                    NextSessionCard(session: session, clientName: store.client(id: session.clientID)?.name ?? "")
                } else {
                    HarakaCard {
                        Text("No more sessions today")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }

                NavigationLink(value: CoachRoute.programs) {
                    ProgramsLinkCard(programCount: store.programs.count, enrolledCount: store.enrolledClientCount)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("coach.programsLink")
                if sizeClass == .regular { laterSessions }
            }

            if sizeClass == .regular { clientList }
        }
    }

    /// iPad: today's sessions after the next one.
    @ViewBuilder
    private var laterSessions: some View {
        let next = store.nextSession
        let later = store.sessionsToday.filter { session in
            next.map { session.start > $0.start } ?? false
        }
        if !later.isEmpty {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    Text("Later today")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    ForEach(later) { session in
                        HStack(spacing: Spacing.cardGap) {
                            Text(verbatim: store.client(id: session.clientID)?.name ?? "")
                                .foregroundStyle(.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(session.start, format: .dateTime.hour().minute()) · \(session.minutes) min")
                                .foregroundStyle(.textSecondary)
                        }
                        .font(.haraka.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .accessibilityIdentifier("coach.laterSessions")
        }
    }

    /// iPad: everyone the coach trains, with their goal and program.
    @ViewBuilder
    private var clientList: some View {
        if !store.clients.isEmpty {
            SectionHeader("Your clients")
                .padding(.top, Spacing.small)
            CardGrid {
                ForEach(store.clients) { client in
                    HarakaCard {
                        HStack(spacing: Spacing.cardGap) {
                            ClientAvatar()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: client.name)
                                    .font(.haraka.headline)
                                    .foregroundStyle(.textPrimary)
                                Text(verbatim: client.goal)
                                    .font(.haraka.subheadline)
                                    .foregroundStyle(.textSecondary)
                                if let program = store.program(for: client.id) {
                                    Text(verbatim: program.name)
                                        .font(.haraka.subheadline)
                                        .foregroundStyle(.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("coach.client.\(client.id)")
                }
            }
        }
    }

    /// Active clients, items to review and sessions today. Stacked at accessibility text sizes so
    /// the numbers stay readable.
    @ViewBuilder
    private var stats: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Spacing.tileGap) {
                statTiles
            }
            .accessibilityIdentifier("coach.stats")
        } else {
            HStack(spacing: Spacing.tileGap) {
                statTiles
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("coach.stats")
        }
    }

    @ViewBuilder
    private var statTiles: some View {
        StatTile(symbol: .people, tint: .indigoStrong, label: "Active clients", value: "\(store.activeClientCount)")
        StatTile(symbol: .review, tint: .indigoStrong, label: "To review", value: "\(store.toReviewCount)")
        StatTile(symbol: .schedule, tint: .indigoStrong, label: "Sessions today", value: "\(store.sessionsToday.count)")
    }

    @ViewBuilder
    private var attention: some View {
        let items = store.attentionItems
        if items.count > attentionLimit {
            // A value link like the Review links inside the list, so a Review tapped on the
            // full list opens the workout instead of going back to this list.
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text("Needs attention")
                    .font(.haraka.title)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                NavigationLink("See all", value: CoachRoute.attention)
                    .font(.haraka.body)
                    .foregroundStyle(.textLink)
                    .buttonStyle(.plain)
                    .frame(minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
                    .accessibilityIdentifier("coach.seeAll")
            }
        } else {
            SectionHeader("Needs attention")
        }

        if items.isEmpty {
            AllCaughtUp()
        } else {
            AttentionList(items: Array(items.prefix(attentionLimit)))
        }
    }
}

#Preview("Coach Dashboard") {
    NavigationStack {
        CoachDashboardRootView()
    }
    .environment(CoachStore())
    .environment(AppState.previewCoach)
}

#Preview("Coach Dashboard — Dark") {
    NavigationStack {
        CoachDashboardRootView()
    }
    .environment(CoachStore())
    .environment(AppState.previewCoach)
    .preferredColorScheme(.dark)
}

extension AppState {
    /// An app state signed in as the sample coach (Sara M.), for previews.
    static var previewCoach: AppState {
        let state = AppState()
        Task { try? await state.signIn(as: .coach) }
        return state
    }
}
