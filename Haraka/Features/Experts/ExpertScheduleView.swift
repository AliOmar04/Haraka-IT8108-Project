import SwiftUI

/// Screen 14.4 Expert Schedule · Feature F14 · Owner: Tariq.
///
/// The expert's side of booking, shown on the Schedule tab of the Coach and Advisor roles: new
/// booking requests to accept or decline, the confirmed sessions, and the hours the
/// expert can be booked. Members only see the open hours on the Book Session sheet.
struct ExpertScheduleView: View {
    @Environment(\.expertVerification) private var verification
    @Environment(ExpertStore.self) private var store

    /// The expert whose schedule this is.
    let expertID: Expert.ID

    /// Requests answered a moment ago, with the answer. They stay with a green "Accepted" or
    /// "Declined" for a moment, then the row folds away.
    @State private var answered: [Booking.ID: Bool] = [:]
    @State private var answeredBookings: [Booking] = []
    @State private var isAnswering = false
    @State private var failure: LocalizedStringKey?
    @State private var sessionToCancel: Booking?

    private var requestRows: [Booking] {
        let live = store.requests(for: expertID)
        let leaving = answeredBookings.filter { gone in !live.contains { $0.id == gone.id } }
        return (live + leaving).sorted { $0.start < $1.start }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if !store.hasLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.cardGap * 3)
                } else {
                    if store.allExperts.contains(where: { $0.id == expertID && !$0.isVerified }) {
                        Text("Members can find and book you once an admin approves your account.")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityIdentifier("schedule.pending")
                    }
                    // iPad: side by side, so a short row isn't stretched over the full width.
                    AdaptiveColumns {
                        requestsCard
                    } trailing: {
                        sessionsCard
                    }
                    // Only a verified expert sets when they can be booked (Feature 15).
                    if !verification.isVerified {
                        VerificationRequiredNote(action: "set your availability")
                    }
                    ExpertAvailabilityCard(expertID: expertID)
                        .disabled(!verification.isVerified)
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.small)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Schedule")
        .navigationBarTitleDisplayMode(.large)
        .task {
            await store.refresh()
        }
        .harakaAnimation(Motion.standard, value: requestRows.map(\.id))
        .confirmationDialog(
            "Cancel this session?",
            isPresented: Binding(get: { sessionToCancel != nil }, set: { if !$0 { sessionToCancel = nil } }),
            titleVisibility: .visible,
            presenting: sessionToCancel
        ) { booking in
            Button("Cancel Session", role: .destructive) { cancel(booking) }
                .accessibilityIdentifier("schedule.confirmCancel")
            Button("Keep", role: .cancel) {}
        } message: { _ in
            Text("The member is told, and the hour opens up again.")
        }
        .alert("Couldn't save that", isPresented: Binding(
            get: { failure != nil },
            set: { if !$0 { failure = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Requests

    private var requestsCard: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Booking requests")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if requestRows.isEmpty {
                    Text("No requests waiting. New bookings from members appear here.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                        .accessibilityIdentifier("schedule.noRequests")
                }
                ForEach(Array(requestRows.enumerated()), id: \.element.id) { index, booking in
                    if index > 0 { Divider() }
                    requestRow(booking, index: index)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func requestRow(_ booking: Booking, index: Int) -> some View {
        let answer = answered[booking.id]
        return VStack(alignment: .leading, spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: booking.start.formatted(date: .complete, time: .shortened))
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                if let member = memberText(for: booking) {
                    member
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textPrimary)
                        .accessibilityIdentifier("schedule.request.member.\(index)")
                }
                Text("In person · \(booking.price) BD")
                    .font(.haraka.caption)
                    .foregroundStyle(.textSecondary)
                if !booking.note.isEmpty {
                    Text(verbatim: booking.note)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textPrimary)
                }
            }
            HStack(spacing: Spacing.small) {
                ConfirmPillButton("Accept", confirmedTitle: "Accepted", isConfirmed: .constant(answer == true)) {
                    respond(to: booking, accept: true)
                }
                .allowsHitTesting(answer == nil && !isAnswering)
                .accessibilityIdentifier("schedule.accept.\(index)")

                ConfirmPillButton("Decline", confirmedTitle: "Declined", style: .neutral, isConfirmed: .constant(answer == false)) {
                    respond(to: booking, accept: false)
                }
                .allowsHitTesting(answer == nil && !isAnswering)
                .accessibilityIdentifier("schedule.decline.\(index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.request.\(index)")
    }

    /// "Sara Ahmed · Female": the member's name and the gender from their profile, whichever is known.
    private func memberText(for booking: Booking) -> Text? {
        let gender = store.memberGender(of: booking)
        switch (booking.memberName.isEmpty, gender) {
        case (true, nil): return nil
        case (false, nil): return Text(verbatim: booking.memberName)
        case (true, let gender?): return Text(gender.title)
        case (false, let gender?): return Text("\(booking.memberName) · \(Text(gender.title))")
        }
    }

    private func respond(to booking: Booking, accept: Bool) {
        guard !isAnswering else { return }
        isAnswering = true
        Task {
            do {
                try await store.respond(to: booking, accept: accept)
                answered[booking.id] = accept
                answeredBookings.append(booking)
                isAnswering = false
                // Let the pill show its answer for a moment, then the row folds away.
                try? await Task.sleep(for: .seconds(1.2))
                answered[booking.id] = nil
                answeredBookings.removeAll { $0.id == booking.id }
            } catch {
                isAnswering = false
                failure = "Please try again."
            }
        }
    }

    // MARK: Confirmed sessions

    private var sessionsCard: some View {
        let sessions = store.confirmedSessions(for: expertID)
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Upcoming sessions")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if sessions.isEmpty {
                    Text("Accepted sessions appear here.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                ForEach(Array(sessions.enumerated()), id: \.element.id) { index, booking in
                    if index > 0 { Divider() }
                    HStack(spacing: Spacing.cardGap) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: booking.start.formatted(date: .abbreviated, time: .shortened))
                                .font(.haraka.subheadline.weight(.semibold))
                                .foregroundStyle(.textPrimary)
                            if let member = memberText(for: booking) {
                                member
                                    .font(.haraka.caption)
                                    .foregroundStyle(.textPrimary)
                                    .accessibilityIdentifier("schedule.session.member.\(index)")
                            }
                            Text("In person")
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("schedule.session.\(index)")
                        PillButton("Cancel", style: .neutral) { sessionToCancel = booking }
                            .accessibilityIdentifier("schedule.cancel.\(index)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func cancel(_ booking: Booking) {
        Task {
            do {
                try await store.cancelAsExpert(booking)
            } catch {
                failure = "Please try again."
            }
        }
    }
}

#Preview("Expert Schedule") {
    NavigationStack {
        ExpertScheduleView(expertID: ExpertStore.demoCoachID)
    }
    .environment(ExpertStore())
}
