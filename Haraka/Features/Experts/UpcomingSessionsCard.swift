import SwiftUI

/// The member's upcoming expert sessions, each with a Cancel button · Feature F14 · Owner: Tariq.
///
/// Shown on Find an Expert (every session, with a "2 of 4" count so the booking limit is never a
/// surprise) and on an Expert Profile (only that expert's sessions). Cancelling asks first, then the
/// pill turns into a green "Cancelled" in place and the row folds away. It hides itself when empty.
struct UpcomingSessionsCard: View {
    @Environment(ExpertStore.self) private var store

    let title: LocalizedStringKey
    /// Only this expert's sessions, or every upcoming session when `nil`.
    var expertID: Expert.ID?

    @State private var pendingCancel: Booking?
    /// The session whose Reschedule sheet is open.
    @State private var rescheduling: Booking?
    @State private var cancelling: Booking.ID?
    /// Sessions that were just cancelled. They stay for a moment with a green "Cancelled", then fold away.
    @State private var justCancelled: [Booking] = []
    @State private var failure: BookingError?
    @State private var didFail = false

    private var liveBookings: [Booking] {
        expertID.map { store.upcomingBookings(for: $0) } ?? store.upcomingBookings
    }

    private var rows: [Booking] {
        let live = liveBookings
        let leaving = justCancelled.filter { cancelled in !live.contains { $0.id == cancelled.id } }
        return (live + leaving).sorted { $0.start < $1.start }
    }

    /// Requests an expert declined. Shown on Find an Expert, or on that expert's own profile.
    private var declined: [Booking] {
        store.declinedBookings.filter { expertID == nil || $0.expertID == expertID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            ForEach(declined) { booking in
                declinedNotice(booking)
                    .transition(.opacity)
            }
            sessions
        }
        .harakaAnimation(Motion.standard, value: declined.map(\.id))
        .sheet(item: $rescheduling) { booking in
            if let expert = store.expert(id: booking.expertID) {
                BookSessionSheet(
                    expert: expert,
                    firstDay: store.bookableDays().first ?? .now,
                    rescheduling: booking
                )
            }
        }
    }

    /// Tells the member an expert said no, so a request never just disappears.
    private func declinedNotice(_ booking: Booking) -> some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            Image(symbol: .schedule)
                .foregroundStyle(.igniteStrong)
                .accessibilityHidden(true)
            Text("\(expertName(of: booking)) couldn't take your session on \(booking.start.formatted(date: .abbreviated, time: .shortened)). Choose another time.")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Dismiss") { store.dismissDeclined(booking) }
                .font(.haraka.subheadline)
                .frame(minHeight: Size.minTouchTarget)
                .accessibilityIdentifier("sessions.dismissDeclined")
        }
        .padding(Spacing.cardPadding)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sessions.declined")
    }

    private var sessions: some View {
        Group {
            if !rows.isEmpty {
                HarakaCard {
                    VStack(alignment: .leading, spacing: Spacing.small) {
                        header
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, booking in
                            if index > 0 {
                                Divider()
                            }
                            row(booking, index: index)
                                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            }
        }
        .harakaAnimation(Motion.standard, value: rows.map(\.id))
        .confirmationDialog(
            "Cancel this session?",
            isPresented: Binding(get: { pendingCancel != nil }, set: { if !$0 { pendingCancel = nil } }),
            titleVisibility: .visible,
            presenting: pendingCancel
        ) { booking in
            Button("Cancel Session", role: .destructive) { cancel(booking) }
                .accessibilityIdentifier("sessions.confirmCancel")
            Button("Keep Session", role: .cancel) {}
        } message: { booking in
            Text("\(expertName(of: booking)), \(booking.start.formatted(date: .abbreviated, time: .shortened)). The time becomes free for other members.")
        }
        .alert("Couldn't cancel this session", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text(failure == .alreadyStarted ? "This session has already started." : "Please try again.")
        }
    }

    private var header: some View {
        HStack(spacing: Spacing.small) {
            Image(symbol: .schedule)
                .foregroundStyle(.success)
                .accessibilityHidden(true)
            Text(title)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            // The number of upcoming sessions. With one expert it shows how close the member is to
            // that expert's limit of two; across all experts there is no limit.
            if let expertID {
                let count = store.upcomingBookings(for: expertID).count
                Text("\(count) of \(ExpertStore.maxUpcomingPerExpert)")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel(Text("\(count) of \(ExpertStore.maxUpcomingPerExpert) sessions with this expert"))
                    .accessibilityIdentifier("sessions.count")
            } else {
                let count = store.countingBookings.count
                Text("\(count)")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel(Text("\(count) upcoming sessions"))
                    .accessibilityIdentifier("sessions.count")
            }
        }
    }

    private func row(_ booking: Booking, index: Int) -> some View {
        let isCancelled = justCancelled.contains { $0.id == booking.id }
        return HStack(spacing: Spacing.cardGap) {
            VStack(alignment: .leading, spacing: 2) {
                if expertID == nil {
                    Text(verbatim: expertName(of: booking))
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textPrimary)
                }
                Text(verbatim: booking.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.haraka.subheadline)
                    .foregroundStyle(expertID == nil ? Color.textSecondary : Color.textPrimary)
                Text(booking.mode == .online ? LocalizedStringKey("Online video") : "In person")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                statusLabel(for: booking)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if !isCancelled {
                PillButton("Reschedule") { rescheduling = booking }
                    .allowsHitTesting(cancelling == nil)
                    .accessibilityHint("Opens the times you can move this session to")
                    .accessibilityIdentifier("sessions.reschedule.\(index)")
            }

            ConfirmPillButton("Cancel", confirmedTitle: "Cancelled", style: .neutral, isConfirmed: .constant(isCancelled)) {
                pendingCancel = booking
            }
            .allowsHitTesting(cancelling == nil && !isCancelled)
            .accessibilityHint("Asks before cancelling this session")
            .accessibilityIdentifier("sessions.cancel.\(index)")
        }
        // A container, so the row's identifier doesn't replace the Cancel button's own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sessions.row.\(index)")
    }

    /// "Awaiting confirmation" until the expert accepts, then "Confirmed". Within a day of the start it
    /// also says how long is left, which is the member's in-app reminder.
    @ViewBuilder
    private func statusLabel(for booking: Booking) -> some View {
        let hoursLeft = booking.start.timeIntervalSinceNow / 3600
        if booking.status == .requested {
            Text("Awaiting confirmation")
                .font(.haraka.caption)
                .foregroundStyle(.igniteStrong)
        } else if hoursLeft > 0 && hoursLeft < 24 {
            Text("Confirmed · starts in \(Duration.seconds(booking.start.timeIntervalSinceNow).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))")
                .font(.haraka.caption)
                .foregroundStyle(.success)
        } else {
            Text("Confirmed")
                .font(.haraka.caption)
                .foregroundStyle(.success)
        }
    }

    private func expertName(of booking: Booking) -> String {
        store.expert(id: booking.expertID)?.name ?? String(localized: "Expert")
    }

    private func cancel(_ booking: Booking) {
        guard cancelling == nil else { return }
        cancelling = booking.id
        Task {
            do {
                try await store.cancel(booking)
                cancelling = nil
                justCancelled.append(booking)
                // Let the pill show "Cancelled" for a moment, then the row folds away.
                try? await Task.sleep(for: .seconds(1.2))
                justCancelled.removeAll { $0.id == booking.id }
            } catch {
                cancelling = nil
                failure = error as? BookingError
                didFail = true
            }
        }
    }
}

#Preview("Upcoming Sessions") {
    UpcomingSessionsPreview()
}

/// Books two sample sessions tomorrow so the card has something to show.
private struct UpcomingSessionsPreview: View {
    @State private var store = ExpertStore()

    var body: some View {
        ScrollView {
            UpcomingSessionsCard(title: "Your upcoming sessions")
                .padding(Spacing.screenMargin)
        }
        .background(.appBackground)
        .environment(store)
        .task {
            await store.load()
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now
            for (id, hour) in [("expert-lina", 15), ("expert-yousef", 17)] {
                guard let expert = store.expert(id: id),
                      let start = Calendar.current.date(byAdding: .hour, value: hour, to: tomorrow) else { continue }
                _ = try? await store.book(expert, start: start, mode: .online, note: "")
            }
        }
    }
}
