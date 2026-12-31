import SwiftUI

/// Screen 10.1 Challenges · Feature F10 · Owner: Khalid.
///
/// The Challenges section of the Community tab: status chips, active challenges with rank and
/// progress, invitations that can be answered in place, and a suggested fair challenge.
/// It is shown inside `CommunityRootView`'s scroll view.
struct ChallengesView: View {
    @Environment(ChallengeStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore

    @State private var filter: ChallengeFilter = .active
    /// The draft being edited on New Challenge, if the sheet is open.
    @State private var newChallenge: NewChallengeRequest?
    @State private var declining: Challenge?
    @State private var accepting: Challenge.ID?
    @State private var errorMessage: LocalizedStringResource?

    /// Tries again what `tracksProgress()` couldn't score, for example without internet. An empty
    /// history that hasn't loaded, or couldn't, must not overwrite the scores with zeros.
    private func recordWorkouts() async {
        guard workoutStore.hasLoaded, !workoutStore.didFailToLoadHistory else { return }
        await store.recordActivity(workoutStore.history)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            if !store.hasLoaded {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.cardGap * 3)
            } else if store.didFailToLoad {
                ContentUnavailableView {
                    Label("Couldn't load your challenges", symbol: .record)
                } actions: {
                    Button("Try Again") {
                        Task { await store.load() }
                    }
                }
            } else {
                filterChips
                content
            }
        }
        .task {
            // Every time the list opens, so an invitation a friend just sent is there.
            await store.load()
            if !workoutStore.hasLoaded {
                await workoutStore.load()
            } else if workoutStore.didFailToLoadHistory {
                await workoutStore.loadHistory()
            }
            await recordWorkouts()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    newChallenge = NewChallengeRequest()
                } label: {
                    Label("New challenge", symbol: .add)
                }
                .accessibilityIdentifier("challenges.create")
            }
        }
        .sheet(item: $newChallenge) { request in
            CreateChallengeView(draft: request.draft) {
                filter = .active
            }
        }
        .confirmationDialog(
            "Decline this invitation?",
            isPresented: Binding(get: { declining != nil }, set: { if !$0 { declining = nil } }),
            titleVisibility: .visible,
            presenting: declining
        ) { challenge in
            Button("Decline Invitation", role: .destructive) {
                run { try await store.decline(challenge) }
            }
            Button("Keep", role: .cancel) {}
        } message: { challenge in
            Text("\(challenge.name) will be removed from your invitations.")
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    // MARK: Filter chips

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(ChallengeFilter.allCases) { chip($0) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ value: ChallengeFilter) -> some View {
        let isSelected = value == filter

        return Button {
            filter = value
        } label: {
            chipTitle(value)
                .font(.haraka.pill)
                .foregroundStyle(isSelected ? Color.textLink : Color.textPrimary)
                .padding(.horizontal, Spacing.cardPadding)
                .frame(minHeight: Size.minTouchTarget)
                .background(isSelected ? Color.igniteTint : Color.surface, in: .capsule)
                .overlay { Capsule().strokeBorder(isSelected ? Color.textLink : Color.border) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("challenges.filter.\(value.rawValue)")
    }

    private func chipTitle(_ value: ChallengeFilter) -> Text {
        switch value {
        case .active:
            return Text("Active")
        case .invites:
            let count = store.challenges(in: .invites).count
            return count > 0 ? Text("Invites (\(count))") : Text("Invites")
        case .completed:
            return Text("Completed")
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        let shown = store.challenges(in: filter)
        switch filter {
        case .active:
            if shown.isEmpty {
                emptyState("No active challenges", "Create one and invite your friends.")
            }
            CardGrid {
                ForEach(shown) { challengeLink($0) }
                // The next invitation can be answered without leaving this list.
                if let invitation = store.challenges(in: .invites).first {
                    invitationCard(invitation)
                }
                suggestionCard
            }
        case .invites:
            if shown.isEmpty {
                emptyState("No invitations", "Invitations from friends appear here.")
            }
            CardGrid {
                ForEach(shown) { invitationCard($0) }
            }
        case .completed:
            if shown.isEmpty {
                emptyState("Nothing completed yet", "Finished challenges appear here.")
            }
            CardGrid {
                ForEach(shown) { challengeLink($0) }
            }
        }
    }

    private func emptyState(_ title: LocalizedStringKey, _ message: LocalizedStringKey) -> some View {
        ContentUnavailableView {
            Label(title, symbol: .record)
        } description: {
            Text(message)
        }
    }

    private func challengeLink(_ challenge: Challenge) -> some View {
        NavigationLink(value: ChallengeRoute.leaderboard(challenge.id)) {
            ChallengeCard(challenge: challenge)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("challenge.card.\(challenge.id)")
    }

    private func invitationCard(_ challenge: Challenge) -> some View {
        let host = String(challenge.hostName.split(separator: " ").first ?? "")

        return VStack(alignment: .leading, spacing: Spacing.cardGap) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Label {
                    Text("\(host) invited you")
                } icon: {
                    Image(symbol: .invitation)
                }
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)

                Text(verbatim: ChallengeFormat.invitation(challenge, now: store.now))
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: Spacing.cardGap) {
                SecondaryButton("Decline") {
                    declining = challenge
                }
                .accessibilityIdentifier("invite.decline.\(challenge.id)")

                PrimaryButton("Accept", isLoading: accepting == challenge.id) {
                    accepting = challenge.id
                    run {
                        defer { accepting = nil }
                        try await store.accept(challenge)
                    }
                }
                .accessibilityIdentifier("invite.accept.\(challenge.id)")
            }
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        // Dashed: not one of your challenges until you accept.
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.border, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
    }

    @ViewBuilder
    private var suggestionCard: some View {
        let friends = store.suggestedFriends()
        if !friends.isEmpty {
            Button {
                var draft = ChallengeDraft()
                draft.name = String(localized: "10K steps weekend")
                draft.duration = .threeDays
                draft.friendIDs = Set(friends.map(\.id))
                newChallenge = NewChallengeRequest(draft: draft)
            } label: {
                HarakaCard {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: .aiPlan)
                            .font(.title3)
                            .foregroundStyle(.ai)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Suggested for you")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            suggestionText(friends)
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("challenges.suggestion")
        }
    }

    private func suggestionText(_ friends: [Friend]) -> Text {
        if friends.count == 1, let friend = friends.first {
            return Text("“10K steps weekend” with \(friend.name)")
        }
        // The level is only known for the sample friends.
        return friends.allSatisfy { $0.averageDailySteps != nil }
            ? Text("“10K steps weekend” with \(friends.count) friends at your level")
            : Text("“10K steps weekend” with \(friends.count) of your friends")
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch {
                errorMessage = error as? ChallengeError == .notFound
                    ? "The host cancelled this challenge."
                    : "Please try again."
            }
        }
    }
}

/// Opens New Challenge, optionally already filled in from a suggestion.
private struct NewChallengeRequest: Identifiable {
    let id = UUID()
    var draft = ChallengeDraft()
}

/// An accepted challenge: type, time left, the member's rank and progress, and who is in it.
private struct ChallengeCard: View {
    @Environment(ChallengeStore.self) private var store
    let challenge: Challenge

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    Image(symbol: challenge.kind.isTeam ? .water : .record)
                        .foregroundStyle(challenge.kind.isTeam ? Color.lagoonStrong : Color.textPrimary)
                        .accessibilityHidden(true)
                    Text(verbatim: ChallengeFormat.cardTitle(challenge))
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ChallengeBadge(text: badgeText)
                }

                Text(verbatim: summary)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                if let progress {
                    ChallengeProgressBar(value: progress)
                }

                if !challenge.kind.isTeam {
                    HStack(spacing: Spacing.small) {
                        HStack(spacing: -10) {
                            ForEach(challenge.participants.prefix(4)) { _ in
                                AvatarCircle(size: 30)
                                    .overlay { Circle().strokeBorder(Color.surface, lineWidth: 2) }
                            }
                        }
                        Text(verbatim: ChallengeFormat.names(in: challenge, excluding: store.member.id))
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
            }
        }
    }

    private var badgeText: Text {
        if challenge.kind.isTeam && challenge.phase(at: store.now) != .ended {
            return Text("Team")
        }
        return Text(verbatim: ChallengeFormat.timeLeft(challenge, now: store.now))
    }

    private var summary: String {
        let now = store.now
        // The badge already says when it starts.
        if challenge.phase(at: now) == .upcoming {
            return String(localized: "Waiting to start · \(challenge.durationDays) days")
        }
        if challenge.kind.isTeam {
            let met = challenge.teamDaysMet(at: now)
            let done = String(localized: "\(met) of \(challenge.durationDays) days")
            let goal = challenge.habitGoal.map { String(localized: "Group goal: \($0)") }
                ?? String(localized: "Team streak")
            return "\(goal) · \(done)"
        }
        guard let mine = store.myStanding(in: challenge) else { return "" }
        // With no scores everyone would be #1.
        guard challenge.hasScores else {
            return challenge.phase(at: now) == .ended ? String(localized: "Nobody scored") : String(localized: "No scores yet")
        }
        let count = challenge.acceptedParticipants.count
        let score = ChallengeFormat.score(mine.score, challenge.kind)
        return challenge.phase(at: now) == .ended
            ? String(localized: "You finished #\(mine.rank) of \(count) · \(score)")
            : String(localized: "You are #\(mine.rank) of \(count) · \(score)")
    }

    /// Team: days done. Competition: the member's score against the leader's.
    private var progress: Double? {
        let now = store.now
        guard challenge.phase(at: now) == .active else { return nil }
        if challenge.kind.isTeam {
            return Double(challenge.teamDaysMet(at: now)) / Double(max(challenge.durationDays, 1))
        }
        let standings = challenge.standings(.overall, at: now)
        guard let leader = standings.first, leader.score > 0,
              let mine = standings.first(where: { $0.id == store.member.id }) else { return 0 }
        return Double(mine.score) / Double(leader.score)
    }
}
