import SwiftUI

/// Screen 14.3 Book Session · Feature F14 · Owner: Tariq.
///
/// A sheet for booking one session: the member picks the session type, a day and a free time slot, can add
/// a note for the expert, checks the summary and confirms. Unavailable slots are shown dashed and disabled.
struct BookSessionSheet: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let expert: Expert
    /// The session being moved when the member taps Reschedule, or nil when booking a new one.
    var rescheduling: Booking?

    @State private var mode: CoachSession.Mode
    @State private var day: Date
    @State private var start: Date?
    @State private var note = ""
    @State private var isSaving = false
    /// True once the booking is saved. The Confirm button turns green and says "Booked", then the sheet closes.
    @State private var isBooked = false
    @State private var failure: BookingError?
    @State private var didFail = false

    init(expert: Expert, firstDay: Date, rescheduling: Booking? = nil) {
        self.expert = expert
        self.rescheduling = rescheduling
        _mode = State(initialValue: rescheduling?.mode ?? expert.modes.sorted { $0.rawValue < $1.rawValue }.first ?? .online)
        _day = State(initialValue: firstDay)
    }

    private var slots: [TimeSlot] {
        store.timeSlots(for: expert, on: day, excluding: rescheduling?.id)
    }

    private var canConfirm: Bool {
        start != nil && !isSaving && !isBooked && !isAtLimit
    }

    /// Why this expert can't be booked at all right now (two hours already booked with them, or two
    /// other experts already booked). Once this booking is saved the rules may start to apply, but then
    /// the button is showing "Booked", so it doesn't count.
    private var blockReason: BookingError? {
        isBooked ? nil : store.blockingReason(for: expert, excluding: rescheduling?.id)
    }

    private var isAtLimit: Bool { blockReason != nil }

    /// The one session the member already has with this expert, when a second hour can still be added.
    private var firstSession: Booking? {
        guard !isBooked, !isAtLimit else { return nil }
        return store.upcomingBookings(for: expert.id, excluding: rescheduling?.id).first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    if expert.modes.count > 1 && rescheduling == nil {
                        sessionTypePicker
                    }
                    dateStrip
                    timeGrid
                    if rescheduling == nil {
                        noteField
                    }
                    if isAtLimit {
                        limitNote
                    } else if let firstSession {
                        backToBackNote(firstSession)
                    }
                    summary
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle(rescheduling == nil ? "Book Session" : "Reschedule Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("book.cancel")
                }
            }
            .safeAreaBar(edge: .bottom) {
                PrimaryButton(
                    rescheduling == nil ? "Confirm Booking" : "Confirm New Time",
                    isLoading: isSaving,
                    isSuccess: isBooked,
                    successTitle: rescheduling == nil ? "Booked" : "Rescheduled"
                ) { confirm() }
                    // The button shows its own spinner and "Booked" state, so it is only greyed out
                    // while no time is chosen or the member is at the booking limit.
                    .disabled(start == nil || isAtLimit)
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, Spacing.small)
                    .accessibilityIdentifier("book.confirm")
            }
            .alert("Couldn't book this session", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                switch failure {
                case .modeNotOffered:
                    Text("This expert doesn't offer that session type.")
                case .expertLimitReached:
                    Text("You already have \(ExpertStore.maxSessionsPerExpert) sessions with \(expert.name). Cancel one to book another.")
                case .tooManyExperts:
                    Text("You already have sessions with \(ExpertStore.maxExperts) other experts. Cancel one to book \(expert.name).")
                case .notBackToBack:
                    Text("A second session with \(expert.name) must be the hour right before or after the first.")
                default:
                    Text("This time is no longer available. Please choose another.")
                }
            }
        }
    }

    // MARK: Sections

    private var sessionTypePicker: some View {
        Picker("Session type", selection: $mode) {
            ForEach(expert.modes.sorted { $0.rawValue < $1.rawValue }, id: \.self) { mode in
                Text(mode == .online ? "Online video" : "In person").tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("book.mode")
    }

    /// Seven days starting today.
    private var dateStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(Array(store.bookableDays().enumerated()), id: \.offset) { index, candidate in
                    SelectableChip(Text(candidate.formatted(.dateTime.weekday(.abbreviated).day())), isSelected: Calendar.current.isDate(candidate, inSameDayAs: day)) {
                        day = candidate
                        start = nil
                    }
                    .accessibilityIdentifier("book.day.\(index)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("book.days")
    }

    /// Hourly slots. Busy or past hours are dashed and cannot be chosen.
    private var timeGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Spacing.small)], spacing: Spacing.small) {
            ForEach(slots) { slot in
                slotButton(slot)
            }
        }
        .accessibilityIdentifier("book.slots")
    }

    private func slotButton(_ slot: TimeSlot) -> some View {
        let isSelected = start == slot.start
        let label = slot.start.formatted(date: .omitted, time: .shortened)
        return Button {
            start = slot.start
        } label: {
            Text(verbatim: label)
                .font(.haraka.pill)
                .foregroundStyle(isSelected ? Color.white : (slot.isAvailable ? Color.textPrimary : Color.textSecondary))
                .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight * 0.75)
                .background(isSelected ? Color.primaryAction : Color.clear, in: .capsule)
                .overlay {
                    Capsule()
                        .strokeBorder(
                            slot.isAvailable ? Color.border : Color.textSecondary.opacity(0.5),
                            style: StrokeStyle(lineWidth: 1, dash: slot.isAvailable ? [] : [4, 3])
                        )
                }
                .opacity(slot.isAvailable ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!slot.isAvailable)
        .accessibilityLabel(slot.isAvailable ? label : "\(label), unavailable")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("book.slot.\(Calendar.current.component(.hour, from: slot.start))")
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Note for \(expert.name) (optional)")
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
            TextField("For example, an injury or a goal", text: $note, axis: .vertical)
                .lineLimit(2...4)
                .font(.haraka.body)
                .padding(Spacing.cardPadding)
                .background(.surface, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(.border)
                }
                .accessibilityIdentifier("book.note")
        }
    }

    /// Explains why Confirm is unavailable before the member tries it.
    private var limitNote: some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            Image(symbol: .schedule)
                .foregroundStyle(.igniteStrong)
                .accessibilityHidden(true)
            Text(blockReason == .expertLimitReached
                ? "You already have \(ExpertStore.maxSessionsPerExpert) sessions with \(expert.name), the most for one expert. Cancel one in Find an Expert to book another."
                : "You already have sessions with \(ExpertStore.maxExperts) other experts, the most at once. Cancel one in Find an Expert to book \(expert.name).")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardPadding)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("book.limit")
    }

    /// Explains why only the hours next to the first session can be chosen.
    private func backToBackNote(_ first: Booking) -> some View {
        HStack(alignment: .top, spacing: Spacing.small) {
            Image(symbol: .schedule)
                .foregroundStyle(.igniteStrong)
                .accessibilityHidden(true)
            Text("You can book \(ExpertStore.maxSessionsPerExpert) hours in a row. Your second hour with \(expert.name) must be right before or after \(first.start.formatted(date: .abbreviated, time: .shortened)).")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Spacing.cardPadding)
        .background(.igniteTint, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("book.backToBack")
    }

    private var summary: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text("Summary")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                if let start {
                    Text(verbatim: "\(mode == .online ? "Online video" : "In person") · 60 min")
                    Text(verbatim: start.formatted(date: .complete, time: .shortened))
                } else {
                    Text("Choose a time to see the summary.")
                }
                Text(verbatim: "Total: \(expert.pricePerSession) BD")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
            }
            .font(.haraka.subheadline)
            .foregroundStyle(.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("book.summary")
    }

    // MARK: Actions

    private func confirm() {
        guard let start, canConfirm else { return }
        isSaving = true
        Task {
            do {
                if let rescheduling {
                    try await store.reschedule(rescheduling, to: start)
                } else {
                    try await store.book(expert, start: start, mode: mode, note: note)
                }
                isSaving = false
                isBooked = true
                // Let the button show "Booked" for a moment, then close the sheet.
                try? await Task.sleep(for: .seconds(1.1))
                dismiss()
            } catch let error as BookingError {
                isSaving = false
                failure = error
                didFail = true
            } catch {
                isSaving = false
                failure = .slotUnavailable
                didFail = true
            }
        }
    }
}

#Preview("Book Session") {
    BookSessionPreview()
}

private struct BookSessionPreview: View {
    @State private var store = ExpertStore()

    var body: some View {
        Color.clear
            .sheet(isPresented: .constant(true)) {
                BookSessionSheet(expert: SampleExperts.all[0], firstDay: Calendar.current.startOfDay(for: .now))
                    .environment(store)
            }
            .task { await store.load() }
    }
}
