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

    var body: some View {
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
            // On Find an Expert the count shows how close the member is to the booking limit.
            if expertID == nil {
                Text("\(store.upcomingBookings.count) of \(ExpertStore.maxUpcomingBookings)")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                    .contentTransition(.numericText())
                    .accessibilityLabel(Text("\(store.upcomingBookings.count) of \(ExpertStore.maxUpcomingBookings) sessions booked"))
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
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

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
                try? await store.book(expert, start: start, mode: .online, note: "")
            }
        }
    }
}
