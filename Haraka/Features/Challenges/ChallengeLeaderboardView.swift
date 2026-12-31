import Accessibility
import Charts
import SwiftUI

/// Screen 10.3 Challenge Leaderboard · Feature F10 · Owner: Khalid.
///
/// A live leaderboard for one challenge: the member's row is highlighted, a chart shows what
/// they did each day, a toast says when their rank changes, and anyone can send a cheer.
struct ChallengeLeaderboardView: View {
    @Environment(ChallengeStore.self) private var store
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.floatingTabBarHeight) private var tabBarHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let challengeID: Challenge.ID

    @State private var scope: LeaderboardScope = .overall
    @State private var didSendCheer = false
    @State private var isShowingCheerToast = false
    @State private var didFailToCheer = false
    @State private var isEnteringSteps = false
    @State private var stepsText = ""
    @State private var isLogging = false
    @State private var isSendingCheer = false
    @State private var didFailToLog = false
    @State private var isConfirmingLeave = false
    @State private var isLeaving = false
    @State private var didFailToLeave = false

    var body: some View {
        if let challenge = store.challenge(id: challengeID) {
            content(challenge)
        } else {
            ContentUnavailableView {
                Label("Challenge not found", symbol: .record)
            } description: {
                Text("It may have been removed.")
            }
        }
    }

    private func content(_ challenge: Challenge) -> some View {
        let phase = challenge.phase(at: store.now)

        return ScrollView {
            // iPhone: one column, as in the prototype. iPad: standings left, chart right.
            AdaptiveColumns {
                infoCard(challenge)

                if phase == .active {
                    Picker("Totals", selection: $scope) {
                        ForEach(LeaderboardScope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("leaderboard.scope")
                }

                standingsList(challenge, scope: phase == .active ? scope : .overall)
            } trailing: {
                if phase != .upcoming {
                    DailyScoresChart(challenge: challenge, memberID: store.member.id, now: store.now)
                }
                // Scrolls with the content, as in the prototype, to keep the bottom bar small.
                if phase == .active {
                    SecondaryButton(didSendCheer ? "Cheer sent" : "Send a Cheer", symbol: .cheer) {
                        sendCheer(challenge)
                    }
                    .disabled(didSendCheer)
                    .accessibilityIdentifier("leaderboard.cheer")
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .background(.appBackground)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: Spacing.small) {
                if let message = toastMessage(challenge) {
                    ChallengeToast(symbol: isShowingCheerToast ? .cheer : .record, message: message)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
                if store.canLogToday(challenge) {
                    logButton(challenge)
                }
            }
            .frame(maxWidth: Size.controlMaxWidth)
            .screenMargins()
            // Sits above the floating tab bar, which this screen is pushed under.
            .padding(.bottom, tabBarHeight + Spacing.small)
            // Solid behind the log button, so the list doesn't show through it when it's faded
            // ("Done for Today"). Without a button the bar stays clear.
            .frame(maxWidth: .infinity)
            .background {
                if store.canLogToday(challenge) {
                    Color.appBackground.ignoresSafeArea()
                }
            }
            .animation(.smooth(duration: 0.2), value: store.rankChange)
            .animation(.smooth(duration: 0.2), value: isShowingCheerToast)
        }
        .navigationTitle(challenge.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: ChallengeRoute.chat(.challenge(id: challenge.id, name: challenge.name))) {
                    Label("Challenge chat", symbol: .messages)
                }
                .accessibilityIdentifier("leaderboard.chat")
            }
            if store.canLeave(challenge) {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            isConfirmingLeave = true
                        } label: {
                            if store.isHost(of: challenge) {
                                Label("Cancel Challenge", symbol: .close)
                            } else {
                                Label("Leave Challenge", symbol: .signOut)
                            }
                        }
                        .accessibilityIdentifier("leaderboard.leave")
                    } label: {
                        Label("More options", symbol: .more)
                    }
                    .disabled(isLeaving)
                    .accessibilityIdentifier("leaderboard.menu")
                }
            }
        }
        .modifier(LeaveChallengeDialog(
            isHost: store.isHost(of: challenge), isConfirming: $isConfirmingLeave, didFail: $didFailToLeave
        ) {
            leave(challenge)
        })
        // A rank message left unread must not reappear on a later visit.
        .onDisappear {
            if store.rankChange?.challengeID == challengeID { store.clearRankChange() }
        }
        // Listens for new scores only while this screen is showing.
        .task { await store.observe(challengeID) }
        // Each toast hides itself after a few seconds.
        .task(id: store.rankChange) {
            guard let change = store.rankChange, change.challengeID == challengeID else { return }
            AccessibilityNotification.Announcement(ChallengeFormat.rankChange(change, kind: challenge.kind)).post()
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { store.clearRankChange() }
        }
        .task(id: isShowingCheerToast) {
            guard isShowingCheerToast else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { isShowingCheerToast = false }
        }
        .sensoryFeedback(.success, trigger: didSendCheer)
        .alert("Today's steps", isPresented: $isEnteringSteps) {
            TextField("Steps", text: $stepsText)
                .keyboardType(.numberPad)
            Button("Save") {
                if let steps = ChallengeFormat.steps(from: stepsText) {
                    log(steps, in: challenge)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter your total steps for today, up to \(ChallengeStore.maxDailySteps.formatted()).")
        }
        .alert("Couldn't save today's progress", isPresented: $didFailToLog) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
        .alert("Couldn't send your cheer", isPresented: $didFailToCheer) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Parts

    /// The screen's one primary action, for challenges the member records by hand.
    @ViewBuilder
    private func logButton(_ challenge: Challenge) -> some View {
        if challenge.kind == .habit {
            let isDone = store.todayScore(in: challenge) > 0
            PrimaryButton(isDone ? "Done for Today" : "I Did It Today", symbol: .done, isLoading: isLogging, isSuccess: isDone, successTitle: "Done for Today") {
                log(1, in: challenge)
            }
            .disabled(isDone)
            .accessibilityIdentifier("leaderboard.log")
        } else {
            PrimaryButton("Log Today's Steps", symbol: .outdoorRun, isLoading: isLogging) {
                let today = store.todayScore(in: challenge)
                stepsText = today > 0 ? String(today) : ""
                isEnteringSteps = true
            }
            .accessibilityIdentifier("leaderboard.log")
        }
    }

    private func log(_ value: Int, in challenge: Challenge) {
        guard !isLogging else { return }
        isLogging = true
        Task {
            defer { isLogging = false }
            do {
                try await store.logToday(value, in: challenge)
            } catch {
                didFailToLog = true
            }
        }
    }

    /// Cancels the member's own challenge, or leaves someone else's, and its chat with it.
    private func leave(_ challenge: Challenge) {
        guard !isLeaving else { return }
        isLeaving = true
        Task {
            do {
                let isHost = store.isHost(of: challenge)
                if isHost {
                    try await store.cancel(challenge)
                } else {
                    try await store.leave(challenge)
                }
                dismiss()
                // The chat of a sample challenge is shared by everyone who has the sample.
                await chatStore.leaveChallengeChat(challengeID: challenge.id, isOver: isHost && challenge.isShared)
            } catch {
                isLeaving = false
                didFailToLeave = true
            }
        }
    }

    private func infoCard(_ challenge: Challenge) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(verbatim: ChallengeFormat.headline(challenge))
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ChallengeBadge(text: Text(verbatim: ChallengeFormat.timeLeft(challenge, now: store.now)))
            }
            Text(verbatim: details(challenge))
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
        }
        .padding(Spacing.cardPadding)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func details(_ challenge: Challenge) -> String {
        let stakes = challenge.stakes.map { String(localized: "Stakes: \($0)") }
        let group = challenge.invitedGroupName.map { String(localized: "\($0) invited") }
        let goal = challenge.habitGoal.map { String(localized: "Daily goal: \($0)") }
        return [goal, ChallengeFormat.ends(challenge, now: store.now), stakes, group]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private func standingsList(_ challenge: Challenge, scope: LeaderboardScope) -> some View {
        let standings = challenge.standings(scope, at: store.now)
        // With no scores everyone would be #1.
        let hasScores = standings.contains { $0.score > 0 }

        return HarakaCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(standings) { standing in
                    row(
                        // Team challenges are won together, so they show no rank.
                        rank: challenge.kind.isTeam ? nil : hasScores ? standing.rank.formatted() : "–",
                        name: standing.participant.name,
                        value: standing.score.formatted(),
                        spokenValue: ChallengeFormat.score(standing.score, challenge.kind),
                        isMe: standing.id == store.member.id
                    )
                    Divider()
                }
                ForEach(challenge.pendingParticipants) { participant in
                    row(
                        rank: challenge.kind.isTeam ? nil : "–",
                        name: participant.name,
                        value: String(localized: "Invited"),
                        spokenValue: String(localized: "Invited"),
                        isMe: participant.id == store.member.id
                    )
                    Divider()
                }
            }
            .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private func row(rank: String?, name: String, value: String, spokenValue: String, isMe: Bool) -> some View {
        let shownName = isMe ? String(localized: "You") : name
        let spoken = [rank, shownName, spokenValue].compactMap { $0 }.joined(separator: ", ")

        return HStack(spacing: Spacing.cardGap) {
            if let rank {
                Text(verbatim: rank)
                    .font(.haraka.headline)
                    .monospacedDigit()
                    .frame(minWidth: 24, alignment: .leading)
            }
            AvatarCircle()
            Text(verbatim: shownName)
                .font(isMe ? .haraka.headline : .haraka.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: value)
                .font(.haraka.headline)
                .monospacedDigit()
        }
        .foregroundStyle(isMe ? Color.textLink : Color.textPrimary)
        .padding(.horizontal, Spacing.cardPadding)
        .padding(.vertical, Spacing.small)
        .background(isMe ? Color.igniteTint : Color.clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier(isMe ? "leaderboard.row.me" : "leaderboard.row")
    }

    private func toastMessage(_ challenge: Challenge) -> String? {
        if isShowingCheerToast {
            return String(localized: "Cheer sent to everyone")
        }
        guard let change = store.rankChange, change.challengeID == challenge.id else { return nil }
        return ChallengeFormat.rankChange(change, kind: challenge.kind)
    }

    private func sendCheer(_ challenge: Challenge) {
        // One cheer, however often the button is tapped while it is sending.
        guard !isSendingCheer else { return }
        isSendingCheer = true
        Task {
            defer { isSendingCheer = false }
            do {
                try await store.sendCheer(to: challenge)
                didSendCheer = true
                isShowingCheerToast = true
                AccessibilityNotification.Announcement(String(localized: "Cheer sent to everyone")).post()
            } catch {
                didFailToCheer = true
            }
        }
    }
}

/// "Leave this challenge?", or "Cancel this challenge?" for its host, and the alert when it fails.
private struct LeaveChallengeDialog: ViewModifier {
    let isHost: Bool
    @Binding var isConfirming: Bool
    @Binding var didFail: Bool
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                isHost ? Text("Cancel this challenge?") : Text("Leave this challenge?"),
                isPresented: $isConfirming, titleVisibility: .visible
            ) {
                if isHost {
                    Button("Cancel Challenge", role: .destructive, action: onConfirm)
                    Button("Keep Challenge", role: .cancel) {}
                } else {
                    Button("Leave Challenge", role: .destructive, action: onConfirm)
                    Button("Stay", role: .cancel) {}
                }
            } message: {
                if isHost {
                    Text("It ends for everyone, and the scores are deleted.")
                } else {
                    Text("Your scores are removed. The others keep playing.")
                }
            }
            .alert("Couldn't save the change", isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Please try again.")
            }
    }
}

/// The member's score on each day of the challenge, with today emphasised.
private struct DailyScoresChart: View {
    let challenge: Challenge
    let memberID: String
    let now: Date

    private struct Day: Identifiable {
        let id: Int
        let date: Date
        let score: Int
    }

    private var days: [Day] {
        let me = challenge.participant(id: memberID)
        return (0..<challenge.elapsedDays(at: now)).map { index in
            Day(
                id: index,
                date: challenge.date(ofDay: index),
                score: me?.score(onDay: index) ?? 0
            )
        }
    }

    private var title: LocalizedStringKey {
        switch challenge.kind {
        case .steps: "Your daily steps"
        case .activeMinutes: "Your daily active minutes"
        case .workouts: "Your daily workouts"
        case .habit: "Days you met the goal"
        }
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    Text(title)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    (challenge.durationDays == 7 && challenge.phase(at: now) == .active ? Text("This week") : Text("\(challenge.durationDays) days"))
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }

                Chart(days) { day in
                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Score", day.score)
                    )
                    .foregroundStyle(isToday(day.date) ? Color.primaryAction : Color.igniteBase)
                    .cornerRadius(4)
                    .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month()))
                    .accessibilityValue(ChallengeFormat.score(day.score, challenge.kind))
                }
                // The whole challenge, so days still to come show as empty space.
                .chartXScale(domain: challenge.startDate...challenge.endDate())
                .chartXAxis {
                    // One letter per day for short challenges; one date per week for long ones.
                    if challenge.durationDays <= 14 {
                        AxisMarks(values: .stride(by: .day)) { _ in
                            AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                        }
                    } else {
                        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                            AxisValueLabel(format: .dateTime.day())
                        }
                    }
                }
                .chartYAxis(.hidden)
                .frame(height: 120)
            }
        }
    }

    private func isToday(_ date: Date) -> Bool {
        Calendar.current.isDate(date, inSameDayAs: now)
    }
}

extension PreviewStores {
    static func challenges() -> ChallengeStore {
        let store = ChallengeStore()
        Task { await store.load() }
        return store
    }
}

#Preview("Leaderboard") {
    NavigationStack {
        ChallengeLeaderboardView(challengeID: SampleChallenges.stepsBattleID)
    }
    .environment(PreviewStores.challenges())
    .environment(ChatStore())
}

#Preview("Leaderboard — Dark") {
    NavigationStack {
        ChallengeLeaderboardView(challengeID: SampleChallenges.stepsBattleID)
    }
    .environment(PreviewStores.challenges())
    .environment(ChatStore())
    .preferredColorScheme(.dark)
}
