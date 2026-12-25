import Charts
import SwiftUI

struct AdvisorClientsRootView: View {
    let store: AdvisorHubStore

    @State private var query = ""
    @State private var filter: Filter = .all

    private enum Filter: String, CaseIterable {
        case all = "All"
        case review = "Needs Review"
        case new = "New"
    }

    private var clients: [AdvisorClient] {
        store.clients.filter { client in
            guard query.isEmpty || client.name.localizedStandardContains(query) else { return false }
            switch filter {
            case .all: return true
            case .review: return store.needsReview(client)
            case .new: return client.isNew
            }
        }
    }

    var body: some View {
        List {
            Section("Nutrition Advisor") {
                LabeledContent("Active clients", value: store.clients.count.formatted())
                LabeledContent("Needs review", value: store.clients.filter { store.needsReview($0) }.count.formatted())
            }
            Section {
                Picker("Filter clients", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if clients.isEmpty { Text("No matching clients").foregroundStyle(.textSecondary) }

                ForEach(clients) { client in
                    NavigationLink {
                        AdvisorClientReviewView(client: client, store: store)
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(client.name).font(.haraka.headline)
                            Text(client.goal).foregroundStyle(.textSecondary)
                            if store.needsReview(client) {
                                Text("Needs review").font(.haraka.caption).foregroundStyle(.textLink)
                            } else if client.isNew {
                                Text("New client").font(.haraka.caption).foregroundStyle(.textSecondary)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Clients")
        .searchable(text: $query, prompt: "Find a client")
    }
}

private struct AdvisorClientReviewView: View {
    let client: AdvisorClient
    let store: AdvisorHubStore

    @State private var message = ""
    @State private var selectedCues: Set<String> = []
    /// True for a moment after feedback is sent, so the button itself says "Sent".
    @State private var didSendFeedback = false

    private let cues = [
        String(localized: "Good progress"),
        String(localized: "Plan meals ahead"),
        String(localized: "Review portion sizes"),
    ]

    var body: some View {
        let diary = store.diary(for: client)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let dates = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let entries = dates.reversed().flatMap { diary.entries(on: $0).reversed() }

        List {
            Section("Client goal") { Text(client.goal) }
            Section("Calories this week") {
                Chart {
                    ForEach(dates, id: \.self) { date in
                        BarMark(x: .value("Date", date, unit: .day),
                                y: .value("Calories", diary.totals(on: date).calories))
                            .foregroundStyle(Color.igniteStrong)
                    }
                    RuleMark(y: .value("Daily target", diary.targets.calories))
                        .lineStyle(StrokeStyle(dash: [5, 4]))
                        .foregroundStyle(Color.textSecondary)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) }
                .frame(height: Size.advisorChartHeight)
                Text("Daily target · \(diary.targets.calories, format: .number) kcal")
                    .font(.haraka.caption)
            }
            Section("Recent meal logs") {
                if entries.isEmpty { Text("No meals logged this week").foregroundStyle(.textSecondary) }
                ForEach(entries.prefix(10)) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.serving.food.name)
                        Text("\(entry.date, format: .dateTime.day().month()) · \(Text(entry.slot.title)) · \(entry.serving.values.calories, format: .number.precision(.fractionLength(0))) kcal")
                            .font(.haraka.caption)
                            .foregroundStyle(.textSecondary)
                    }
                }
            }
            Section("Feedback") {
                ForEach(cues, id: \.self) { cue in
                    Toggle(cue, isOn: Binding(
                        get: { selectedCues.contains(cue) },
                        set: { selected in
                            if selected { selectedCues.insert(cue) } else { selectedCues.remove(cue) }
                        }
                    ))
                }
                TextField("Write feedback", text: $message, axis: .vertical)
                PrimaryButton("Send Feedback", isSuccess: didSendFeedback, successTitle: "Sent") {
                    let note = message.trimmingCharacters(in: .whitespacesAndNewlines)
                    let parts = cues.filter { selectedCues.contains($0) } + (note.isEmpty ? [] : [note])
                    store.sendFeedback(parts.joined(separator: "\n"), to: client)
                    selectedCues.removeAll()
                    message = ""
                    // The button shows "Sent" for a moment, then goes back.
                    didSendFeedback = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.4))
                        didSendFeedback = false
                    }
                }
                .disabled(selectedCues.isEmpty && message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let latest = store.feedback(for: client.id).first {
                    LabeledContent("Latest feedback", value: latest.text)
                }
            }
            Section {
                NavigationLink("Create Meal Plan") {
                    AdvisorMealPlanBuilder(store: store, client: client)
                }
            }
        }
        .tint(.primaryAction)
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle(client.name)
    }
}

#Preview("Advisor Clients") {
    NavigationStack {
        AdvisorClientsRootView(store: AdvisorHubStore(service: MockSnapshotService()))
    }
}

#Preview("Client Nutrition Review — Dark") {
    let service = MockSnapshotService()
    let store = AdvisorHubStore(service: service)
    let client = AdvisorClient.samples[0]
    NavigationStack {
        AdvisorClientReviewView(client: client, store: store)
    }
    .preferredColorScheme(.dark)
}
