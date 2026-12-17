import SwiftUI

/// Screen 14.3 Book Session · Feature F14 · Owner: Tariq.
///
/// A sheet for booking one session: the member picks the session type, a day and a free time slot, can add
/// a note for the expert, checks the summary and confirms. Unavailable slots are shown dashed and disabled.
struct BookSessionSheet: View {
    @Environment(ExpertStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let expert: Expert

    @State private var mode: CoachSession.Mode
    @State private var day: Date
    @State private var start: Date?
    @State private var note = ""
    @State private var isSaving = false
    /// The "it worked" card shown after booking, which then closes the sheet.
    @State private var completion: CompletionMessage?
    @State private var failure: BookingError?
    @State private var didFail = false

    init(expert: Expert, firstDay: Date) {
        self.expert = expert
        _mode = State(initialValue: expert.modes.sorted { $0.rawValue < $1.rawValue }.first ?? .online)
        _day = State(initialValue: firstDay)
    }

    private var slots: [TimeSlot] {
        store.timeSlots(for: expert, on: day)
    }

    private var canConfirm: Bool {
        start != nil && !isSaving
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    if expert.modes.count > 1 {
                        sessionTypePicker
                    }
                    dateStrip
                    timeGrid
                    noteField
                    summary
                }
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .background(.appBackground)
            .navigationTitle("Book Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("book.cancel")
                }
            }
            .safeAreaBar(edge: .bottom) {
                PrimaryButton("Confirm Booking") { confirm() }
                    .disabled(!canConfirm)
                    .frame(maxWidth: Size.controlMaxWidth)
                    .screenMargins()
                    .padding(.top, Spacing.small)
                    .padding(.bottom, Spacing.small)
                    .accessibilityIdentifier("book.confirm")
            }
            .harakaCompletion($completion) { dismiss() }
            .alert("Couldn't book this session", isPresented: $didFail) {
                Button("OK") {}
            } message: {
                Text(failure == .modeNotOffered
                     ? "This expert doesn't offer that session type."
                     : "This time is no longer available. Please choose another.")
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
        guard let start else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let booking = try await store.book(expert, start: start, mode: mode, note: note)
                let when = booking.start.formatted(date: .abbreviated, time: .shortened)
                let kind = booking.mode == .online ? "Online video" : "In person"
                completion = CompletionMessage("Booking confirmed", detail: "\(expert.name) · \(when) · \(kind)")
            } catch let error as BookingError {
                failure = error
                didFail = true
            } catch {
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
