import SwiftUI

/// Gym Operating Hours · Feature F15 (moderation and platform upkeep) · Owner: Tariq.
///
/// The admin sets when each gym opens and closes on every weekday, or marks a day as closed. A coach
/// who works from a gym can only be booked while the gym is open, so a change here changes the
/// coach's availability and the times members see at once. Uses the same 8 AM to 9 PM hour grid as
/// booking.
struct GymHoursView: View {
    @Environment(ExpertStore.self) private var store
    @State private var didFail = false

    var body: some View {
        List {
            if store.gyms.isEmpty {
                ContentUnavailableView {
                    Label("No gyms yet", symbol: .schedule)
                } description: {
                    Text("Gyms that coaches work from will show up here.")
                }
                .accessibilityIdentifier("gym.empty")
            }
            ForEach(store.gyms) { gym in
                Section {
                    ForEach(1...7, id: \.self) { weekday in
                        dayRow(gym: gym, weekday: weekday)
                    }
                } header: {
                    Text(verbatim: gym.name)
                } footer: {
                    Text("Coaches at this gym can only be booked while it is open. Their own working hours apply as well.")
                }
            }
        }
        .clearsFloatingTabBar()
        .navigationTitle("Gym hours")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .alert("Couldn't save the hours", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Please try again.")
        }
    }

    /// One weekday: a switch for open or closed, and from and to hours when open.
    private func dayRow(gym: Gym, weekday: Int) -> some View {
        let range = gym.openingHours[weekday]
        let name = Calendar.current.weekdaySymbols[weekday - 1]
        return VStack(alignment: .leading, spacing: Spacing.small) {
            Toggle(isOn: Binding(
                get: { range != nil },
                set: { isOpen in save(isOpen ? HourRange(open: ExpertStore.bookableHours.lowerBound, close: ExpertStore.bookableHours.upperBound + 1) : nil, gym: gym, weekday: weekday) }
            )) {
                Text(verbatim: name)
            }
            .accessibilityIdentifier("gym.\(gym.id).open.\(weekday)")

            if let range {
                HStack {
                    hourPicker("Opens", selection: range.open, hours: Array(ExpertStore.bookableHours.lowerBound..<range.close),
                               id: "gym.\(gym.id).from.\(weekday)") {
                        save(HourRange(open: $0, close: range.close), gym: gym, weekday: weekday)
                    }
                    Spacer()
                    hourPicker("Closes", selection: range.close, hours: Array((range.open + 1)...(ExpertStore.bookableHours.upperBound + 1)),
                               id: "gym.\(gym.id).to.\(weekday)") {
                        save(HourRange(open: range.open, close: $0), gym: gym, weekday: weekday)
                    }
                }
            } else {
                Text("Closed")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
        }
    }

    private func hourPicker(_ title: LocalizedStringKey, selection: Int, hours: [Int], id: String, onChange: @escaping (Int) -> Void) -> some View {
        Picker(title, selection: Binding(get: { selection }, set: onChange)) {
            ForEach(hours, id: \.self) { hour in
                Text(verbatim: hourLabel(hour)).tag(hour)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier(id)
    }

    private func save(_ range: HourRange?, gym: Gym, weekday: Int) {
        Task {
            do {
                try await store.setGymHours(range, weekday: weekday, for: gym.id)
            } catch {
                didFail = true
            }
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

#Preview("Gym hours") {
    NavigationStack {
        GymHoursView()
    }
    .environment(ExpertStore())
}
