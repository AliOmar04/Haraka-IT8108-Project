import SwiftUI

// Building blocks of Screen 13.1 Coach Dashboard.

/// The "Needs attention" list inside one card, with each row's action.
struct AttentionList: View {
    @Environment(CoachStore.self) private var store
    let items: [AttentionItem]

    /// Clients nudged a moment ago. Their pill shows a green "Nudged" before their task leaves the list.
    @State private var justNudged: Set<Client.ID> = []
    /// Tasks the store has already dropped but that stay for a moment, so the green "Nudged" can be seen.
    @State private var lingering: [(index: Int, item: AttentionItem)] = []
    @State private var errorMessage: LocalizedStringResource?

    /// The store's tasks, plus any that are still showing their "Nudged" confirmation.
    private var rows: [AttentionItem] {
        var result = items
        for entry in lingering where !result.contains(where: { $0.id == entry.item.id }) {
            result.insert(entry.item, at: min(entry.index, result.count))
        }
        return result
    }

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                ForEach(rows) { item in
                    AttentionRow(item: item, isNudged: justNudged.contains(item.client.id)) {
                        nudge(item)
                    }
                    // The finished task folds away and the ones below close the gap.
                    .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                }
            }
            .harakaAnimation(Motion.standard, value: rows.map(\.id))
        }
        .alert(
            "Couldn't send the nudge",
            isPresented: Binding { errorMessage != nil } set: { if !$0 { errorMessage = nil } }
        ) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    private func nudge(_ item: AttentionItem) {
        guard !justNudged.contains(item.client.id) else { return }
        let index = items.firstIndex { $0.id == item.id } ?? 0
        Task {
            do {
                try await store.nudge(item.client.id)
                // The store drops the task at once. Keep the row a moment, now green ("Nudged"),
                // so the coach sees that it worked, then let it fold away.
                lingering.append((index, item))
                justNudged.insert(item.client.id)
                try? await Task.sleep(for: .seconds(1.2))
                lingering.removeAll { $0.item.id == item.id }
            } catch {
                errorMessage = "Please try again."
            }
        }
    }
}

/// One task: who it is about, what happened, and one action.
private struct AttentionRow: View {
    let item: AttentionItem
    /// True once this client's nudge was sent, so the pill shows the green "Nudged".
    let isNudged: Bool
    let nudge: () -> Void

    var body: some View {
        HStack(spacing: Spacing.cardGap) {
            ClientAvatar(symbol: item.kind == .aiPlan ? .aiPlan : .profile, isRounded: item.kind == .aiPlan)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.client.name)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                detail
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            action
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var detail: some View {
        switch item.kind {
        case .reviewWorkout:
            if item.hasFormVideo {
                Text("Uploaded a form-check video · \(item.detail)")
            } else {
                Text("Completed \(item.detail)")
            }
        case .missedWorkouts(let count):
            Text("Missed ^[\(count) workouts](inflect: true) this week")
        case .aiPlan:
            Text("AI plan sent for your review")
        }
    }

    @ViewBuilder
    private var action: some View {
        switch item.kind {
        case .reviewWorkout(let workoutID):
            NavigationLink(value: CoachRoute.workoutReview(workoutID)) {
                Text("Review")
            }
            .buttonStyle(PillButtonStyle(style: .neutral))
            .accessibilityLabel("Review \(item.client.name)'s workout")
            .accessibilityIdentifier("coach.attention.\(item.client.id)")
        case .missedWorkouts:
            ConfirmPillButton("Nudge", confirmedTitle: "Nudged", isConfirmed: .constant(isNudged), action: nudge)
                .accessibilityLabel("Nudge \(item.client.name)")
                .accessibilityIdentifier("coach.attention.\(item.client.id)")
        case .aiPlan:
            NavigationLink(value: CoachRoute.aiPlan(clientName: item.client.name)) {
                Text("Review")
            }
            .buttonStyle(PillButtonStyle(style: .neutral))
            .accessibilityLabel("Review \(item.client.name)'s AI plan")
            .accessibilityIdentifier("coach.attention.\(item.client.id)")
        }
    }
}

/// A client's avatar: a person (or the Haraka AI sparkle) on an Indigo Tint circle.
/// Grows with Dynamic Type so the symbol never spills out of its circle.
struct ClientAvatar: View {
    var symbol: AppSymbol = .profile
    /// A rounded square instead of a circle (used for AI items, as in the mockup).
    var isRounded = false

    @ScaledMetric(relativeTo: .headline) private var size = Size.iconCircle

    var body: some View {
        Image(symbol: symbol)
            .font(.haraka.headline)
            .foregroundStyle(.indigoStrong)
            .frame(width: size, height: size)
            .background(.indigoTint, in: isRounded ? AnyShape(.rect(cornerRadius: Radius.small, style: .continuous)) : AnyShape(.circle))
            .accessibilityHidden(true)
    }
}

/// The upcoming session, with Join for online video sessions.
struct NextSessionCard: View {
    let session: CoachSession
    let clientName: String
    let join: () -> Void

    var body: some View {
        HarakaCard {
            HStack(alignment: .top, spacing: Spacing.cardGap) {
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Label {
                        Text("Next session · \(startText)")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                    } icon: {
                        Image(symbol: session.mode == .online ? .video : .schedule)
                            .foregroundStyle(.indigoStrong)
                    }
                    Text("\(clientName) · \(modeText) · \(session.minutes) min")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if session.mode == .online {
                    PillButton("Join", action: join)
                        .accessibilityLabel("Join the session with \(clientName)")
                        .accessibilityIdentifier("coach.nextSession.join")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach.nextSession")
    }

    private var startText: String {
        if Calendar.current.isDateInToday(session.start) {
            session.start.formatted(date: .omitted, time: .shortened)
        } else {
            session.start.formatted(.dateTime.weekday(.wide).hour().minute())
        }
    }

    private var modeText: LocalizedStringResource {
        switch session.mode {
        case .online: "Online video"
        case .inPerson: "In person"
        }
    }
}

/// "My programs": opens the program library.
struct ProgramsLinkCard: View {
    let programCount: Int
    let enrolledCount: Int

    var body: some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                Image(symbol: .programs)
                    .font(.title3)
                    .foregroundStyle(.textPrimary)
                    .frame(minWidth: 32)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("My programs")
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text("^[\(programCount) programs](inflect: true) · ^[\(enrolledCount) clients](inflect: true) enrolled")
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
}

/// Every "Needs attention" item (the dashboard's "See all").
struct AttentionListView: View {
    @Environment(CoachStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if store.attentionItems.isEmpty {
                    AllCaughtUp()
                } else {
                    AttentionList(items: store.attentionItems)
                }
            }
            .frame(maxWidth: Size.controlMaxWidth, alignment: .leading)
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Needs attention")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shown when nothing needs the coach's attention.
struct AllCaughtUp: View {
    var body: some View {
        HarakaCard {
            Label {
                Text("You're all caught up. New reviews and missed workouts will appear here.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            } icon: {
                Image(symbol: .done)
                    .foregroundStyle(.success)
            }
        }
        .accessibilityIdentifier("coach.allCaughtUp")
    }
}
