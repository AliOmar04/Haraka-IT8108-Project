import SwiftUI

/// The expert's availability controls on the Schedule tab · Feature F14 · Owner: Tariq.
///
/// Three layers, from broad to narrow: working hours for each weekday (or a day off), hours switched
/// off on every working day, and single times blocked on one date. The gym's opening hours, when the
/// expert works from a gym, are shown but set elsewhere, and limit these hours further.
struct ExpertAvailabilityCard: View {
    @Environment(ExpertStore.self) private var store

    let expertID: Expert.ID

    @State private var weekday = Calendar.current.component(.weekday, from: .now)
    @State private var blockDayIndex = 0
    @State private var failure = false

    private var expert: Expert? { store.allExperts.first { $0.id == expertID } }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            workingHoursCard
            hoursCard
            blockCard
        }
        .alert("Couldn't save that", isPresented: $failure) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    // MARK: Working hours per weekday

    private var workingHoursCard: some View {
        let range = expert?.workingHours[weekday]
        let symbols = Calendar.current.weekdaySymbols
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("My working days")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Choose a day, then set when you work. Members can only book you inside these hours.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.small) {
                        ForEach(1...7, id: \.self) { day in
                            SelectableChip(Text(verbatim: String(symbols[day - 1].prefix(3))), isSelected: weekday == day) {
                                weekday = day
                            }
                            .accessibilityIdentifier("schedule.weekday.\(day)")
                        }
                    }
                }
                .scrollIndicators(.hidden)

                Toggle(isOn: Binding(
                    get: { range != nil },
                    set: { isWorking in save(isWorking ? HourRange(open: 8, close: 21) : nil) }
                )) {
                    Text("Working on \(symbols[weekday - 1])")
                        .font(.haraka.body)
                        .foregroundStyle(.textPrimary)
                }
                .accessibilityIdentifier("schedule.working")

                if let range {
                    HStack(spacing: Spacing.cardGap) {
                        hourPicker("From", selection: range.open, in: ExpertStore.bookableHours.lowerBound..<range.close, id: "schedule.open") {
                            save(HourRange(open: $0, close: range.close))
                        }
                        hourPicker("To", selection: range.close, in: (range.open + 1)...(ExpertStore.bookableHours.upperBound + 1), id: "schedule.close") {
                            save(HourRange(open: range.open, close: $0))
                        }
                    }
                }

                if let expert, let gym = store.gym(for: expert) {
                    let gymHours = gym.openingHours[weekday]
                    Label {
                        if let gymHours {
                            Text("\(gym.name) is open \(hourLabel(gymHours.open)) – \(hourLabel(gymHours.close)). You can only be booked while the gym is open.")
                        } else {
                            Text("\(gym.name) is closed on \(symbols[weekday - 1]), so you can't be booked.")
                        }
                    } icon: {
                        Image(symbol: .schedule)
                            .accessibilityHidden(true)
                    }
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .accessibilityIdentifier("schedule.gymHours")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.workingHours")
    }

    private func hourPicker(_ title: LocalizedStringKey, selection: Int, in hours: some RandomAccessCollection<Int> & Sendable, id: String, onChange: @escaping (Int) -> Void) -> some View {
        Picker(title, selection: Binding(get: { selection }, set: onChange)) {
            ForEach(Array(hours), id: \.self) { hour in
                Text(verbatim: hourLabel(hour)).tag(hour)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier(id)
    }

    private func save(_ range: HourRange?) {
        Task {
            do {
                try await store.setWorkingHours(range, weekday: weekday, for: expertID)
            } catch {
                failure = true
            }
        }
    }

    // MARK: Hours switched off every day

    private var hoursCard: some View {
        let open = Set(store.availableHours(for: expertID))
        let booked = store.bookedHours(for: expertID)
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("My available hours")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Members can book the hours that are on. Tap an hour to turn it off or on every day. An hour with a session is marked Booked and opens again if the session is cancelled.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                hourGrid { hour in
                    let isBooked = booked.contains(hour)
                    let isOn = open.contains(hour) && !isBooked
                    SelectableChip(isBooked ? Text("\(Image(systemName: "lock.fill")) \(hourLabel(hour))") : Text(verbatim: hourLabel(hour)), isSelected: isOn) {
                        toggle(hour, to: !isOn)
                    }
                    .disabled(isBooked)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityValue(isBooked ? Text("Booked") : Text(isOn ? "Available" : "Closed"))
                    .accessibilityIdentifier("schedule.hour.\(hour)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.availability")
    }

    private func toggle(_ hour: Int, to isAvailable: Bool) {
        Task {
            do {
                try await store.setAvailable(isAvailable, hour: hour, for: expertID)
            } catch {
                failure = true
            }
        }
    }

    // MARK: One time on one date

    private var blockCard: some View {
        let days = store.bookableDays()
        let day = days.indices.contains(blockDayIndex) ? days[blockDayIndex] : days.first
        return HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Block a single time")
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Make one time on one date unavailable, for example for an appointment. Your usual hours stay the same.")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.small) {
                        ForEach(Array(days.enumerated()), id: \.offset) { index, candidate in
                            SelectableChip(Text(candidate.formatted(.dateTime.weekday(.abbreviated).day())), isSelected: index == blockDayIndex) {
                                blockDayIndex = index
                            }
                            .accessibilityIdentifier("schedule.blockDay.\(index)")
                        }
                    }
                }
                .scrollIndicators(.hidden)

                if let day, let expert {
                    hourGrid { hour in
                        blockChip(hour: hour, day: day, expert: expert)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.block")
    }

    @ViewBuilder
    private func blockChip(hour: Int, day: Date, expert: Expert) -> some View {
        let calendar = Calendar.current
        if let start = calendar.date(byAdding: .hour, value: hour, to: calendar.startOfDay(for: day)) {
            let hasSession = store.upcomingBookings(for: expertID).contains { $0.start == start }
            let isBlocked = expert.unavailableSlots.contains(start)
            SelectableChip(
                hasSession ? Text("\(Image(systemName: "lock.fill")) \(hourLabel(hour))") : Text(verbatim: hourLabel(hour)),
                isSelected: isBlocked
            ) {
                Task {
                    do {
                        try await store.setSlotUnavailable(!isBlocked, at: start, for: expertID)
                    } catch {
                        failure = true
                    }
                }
            }
            .disabled(hasSession)
            .accessibilityValue(hasSession ? Text("Booked") : Text(isBlocked ? "Blocked" : "Open"))
            .accessibilityIdentifier("schedule.block.\(hour)")
        }
    }

    /// The bookable hours as rows of three chips. A plain grid, not a lazy one, so every chip is built
    /// (and reachable by VoiceOver and UI tests) even when it is scrolled off screen.
    private func hourGrid(@ViewBuilder chip: @escaping (Int) -> some View) -> some View {
        let hours = Array(ExpertStore.bookableHours)
        return Grid(horizontalSpacing: Spacing.small, verticalSpacing: Spacing.small) {
            ForEach(Array(stride(from: 0, to: hours.count, by: 3)), id: \.self) { row in
                GridRow {
                    ForEach(hours[row..<min(row + 3, hours.count)], id: \.self) { hour in
                        chip(hour)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

#Preview("Availability") {
    ScrollView {
        ExpertAvailabilityCard(expertID: ExpertStore.demoCoachID)
            .screenMargins()
    }
    .environment(ExpertStore())
}
