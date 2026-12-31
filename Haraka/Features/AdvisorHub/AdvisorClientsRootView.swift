import Charts
import SwiftUI

/// Advisor Clients (Screen 8.1): the members who chose this advisor, from Nutrition → Choose an Advisor.
struct AdvisorClientsRootView: View {
    @Environment(AdvisorHubStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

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
            case .new: return client.isNew()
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
                if !store.hasLoaded {
                    ProgressView().frame(maxWidth: .infinity)
                } else if store.didFailToLoad {
                    Text("Couldn't load your clients").foregroundStyle(.textSecondary)
                    Button("Try Again") { Task { await store.load() } }
                } else if store.clients.isEmpty {
                    Text("No clients yet. Members choose you in Nutrition → Choose an Advisor.").foregroundStyle(.textSecondary)
                } else if clients.isEmpty {
                    Text("No matching clients").foregroundStyle(.textSecondary)
                }

                ForEach(clients) { client in
                    NavigationLink {
                        AdvisorClientReviewView(client: client)
                    } label: {
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(client.name).font(.haraka.headline)
                            Text(client.goalText).foregroundStyle(.textSecondary)
                            if store.needsReview(client) {
                                Text("Needs review").font(.haraka.caption).foregroundStyle(.textLink)
                            } else if client.isNew() {
                                Text("New client").font(.haraka.caption).foregroundStyle(.textSecondary)
                            }
                            if sizeClass == .regular, client.sharesMeals {
                                ClientWeekPreview(client: client)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle("Clients")
        .clearsFloatingTabBar()
        .searchable(text: $query, prompt: "Find a client")
        // Each time the tab opens, because a member can choose this advisor at any moment.
        .task { await store.load() }
        .refreshable { await store.load() }
    }
}

/// Calories of the last seven days against the client's own target.
private struct CaloriesWeekChart: View {
    let diary: ClientDiary

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let dates = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }

        Chart {
            ForEach(dates, id: \.self) { date in
                BarMark(x: .value("Date", date, unit: .day),
                        y: .value("Calories", diary.calories(on: date)))
                    .foregroundStyle(Color.igniteStrong)
            }
            RuleMark(y: .value("Daily target", diary.targets.calories))
                .lineStyle(StrokeStyle(dash: [5, 4]))
                .foregroundStyle(Color.textSecondary)
        }
        .chartXAxis {
            // Seven full dates don't fit on an iPhone, so show the weekday only.
            AxisMarks(values: .stride(by: .day)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
            }
        }
    }
}

/// iPad: the client's week in the list, so the advisor sees how each client is doing before opening
/// one. Nothing is shown for a client who logged no meals, or if the meals can't be loaded.
private struct ClientWeekPreview: View {
    let client: AdvisorClient
    @Environment(AdvisorHubStore.self) private var store
    @State private var diary: ClientDiary?

    var body: some View {
        // Not a Group: an empty one never appears, so its task wouldn't run.
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if let diary, !diary.entries.isEmpty {
                Text("Calories this week")
                    .font(.haraka.subheadline).foregroundStyle(.textSecondary)
                    .padding(.top, Spacing.small)
                CaloriesWeekChart(diary: diary)
                    .chartHeight(Size.advisorChartHeight)
            }
        }
        .allowsHitTesting(false)
        .task(id: client.id) { diary = try? await store.diary(for: client) }
    }
}

private struct AdvisorClientReviewView: View {
    @Environment(\.expertVerification) private var verification
    let client: AdvisorClient
    @Environment(AdvisorHubStore.self) private var store

    /// The client's week, or `nil` until it has loaded.
    @State private var diary: ClientDiary?
    @State private var diaryFailed = false
    @State private var message = ""
    /// Names the next message, so sending it again after a failure can't send it twice.
    @State private var messageID = UUID()
    @State private var isSending = false
    @State private var sendFailed = false
    /// True for a moment after feedback is sent, so the button itself says "Sent".
    @State private var didSendFeedback = false

    private var note: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            Section("Client goal") { Text(client.goalText) }
            if !client.sharesMeals {
                Section("Meals") {
                    Text("\(client.name) turned off sharing in Privacy, so their meals are hidden. You can still send feedback and plans.")
                        .foregroundStyle(.textSecondary)
                }
            } else if let diary {
                week(diary)
            } else if diaryFailed {
                Section("Meals") {
                    Text("Couldn't load the meals").foregroundStyle(.textSecondary)
                    Button("Try Again") { Task { await loadDiary() } }
                }
            } else {
                Section("Meals") { ProgressView().frame(maxWidth: .infinity) }
            }
            Section("Feedback") {
                TextField("Write feedback", text: $message, axis: .vertical)
                PrimaryButton("Send Feedback", isLoading: isSending, isSuccess: didSendFeedback, successTitle: "Sent") { send() }
                .disabled(note.isEmpty)
                if let latest = store.feedback(for: client.id).first {
                    LabeledContent("Latest feedback", value: latest.text)
                }
            }
            Section {
                NavigationLink("Create Meal Plan") {
                    AdvisorMealPlanBuilder(client: client)
                }
                .disabled(!verification.isVerified)
            }
        }
        .tint(.primaryAction)
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .navigationTitle(client.name)
        .clearsFloatingTabBar()
        .task { await loadDiary() }
        .refreshable { await loadDiary() }
        .alert("Couldn't send the feedback", isPresented: $sendFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your connection and try again.")
        }
    }

    /// The last seven days: calories against the client's own target, and the latest foods.
    @ViewBuilder
    private func week(_ diary: ClientDiary) -> some View {
        Section("Calories this week") {
            CaloriesWeekChart(diary: diary)
            .chartHeight(Size.advisorChartHeight)
            Text("Daily target · \(diary.targets.calories, format: .number) kcal")
                .font(.haraka.caption)
        }
        Section("Recent meal logs") {
            if diary.entries.isEmpty { Text("No meals logged this week").foregroundStyle(.textSecondary) }
            ForEach(diary.entries.reversed().prefix(10)) { entry in
                VStack(alignment: .leading) {
                    Text(entry.serving.food.name)
                    Text("\(entry.date, format: .dateTime.day().month()) · \(Text(entry.slot.title)) · \(entry.serving.values.calories, format: .number.precision(.fractionLength(0))) kcal")
                        .font(.haraka.caption)
                        .foregroundStyle(.textSecondary)
                }
            }
        }
    }

    private func loadDiary() async {
        guard client.sharesMeals else { return }
        do {
            diary = try await store.diary(for: client)
            diaryFailed = false
        } catch {
            diaryFailed = true
        }
    }

    private func send() {
        let note = note
        isSending = true
        Task {
            do {
                try await store.sendFeedback(note, to: client, id: messageID)
            } catch {
                isSending = false
                sendFailed = true
                return
            }
            isSending = false
            messageID = UUID()
            message = ""
            // The button shows "Sent" for a moment, then goes back.
            didSendFeedback = true
            try? await Task.sleep(for: .seconds(1.4))
            didSendFeedback = false
        }
    }
}

#Preview("Advisor Clients") {
    NavigationStack { AdvisorClientsRootView() }
        .environment(AdvisorHubStore())
}

#Preview("Client Nutrition Review — Dark") {
    NavigationStack { AdvisorClientReviewView(client: AdvisorClient.samples[0]) }
        .environment(AdvisorHubStore())
        .preferredColorScheme(.dark)
}
