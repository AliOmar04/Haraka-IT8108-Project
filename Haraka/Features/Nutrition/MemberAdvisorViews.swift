import SwiftUI

/// The advisors a member can share their diary with. Choosing one is what gives that advisor access.
struct ChooseAdvisorView: View {
    @Environment(MemberAdvisorStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var phase: Phase = .loading
    @State private var query = ""
    @State private var chosen: NutritionAdvisor?
    @State private var isSaving = false
    @State private var saveFailed = false

    private enum Phase { case loading, loaded, failed }

    private var matches: [NutritionAdvisor] {
        store.advisors.filter { query.isEmpty || $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        List {
            switch phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity)
            case .failed:
                ContentUnavailableView {
                    Label("Couldn't load the advisors", symbol: .people)
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            case .loaded:
                Section {
                    if matches.isEmpty { Text("No advisors found").foregroundStyle(.textSecondary) }
                    ForEach(matches) { advisor in
                        Button { chosen = advisor } label: { row(advisor) }
                            .disabled(isSaving)
                            .accessibilityIdentifier("advisor.choose.\(advisor.id)")
                    }
                } footer: {
                    Text("Your advisor sees your goals, targets and logged meals, and can send you feedback and meal plans. You can stop sharing at any time.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("Choose an Advisor")
        .searchable(text: $query, prompt: "Find an advisor")
        .task { await load() }
        .alert(
            "Share your diary?",
            isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            presenting: chosen
        ) { advisor in
            Button("Share") { choose(advisor) }
            Button("Cancel", role: .cancel) {}
        } message: { advisor in
            Text("\(advisor.name) will see your goals, targets and logged meals.")
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func row(_ advisor: NutritionAdvisor) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(advisor.name).font(.haraka.headline).foregroundStyle(.textPrimary)
            if advisor.isVerified {
                Label("Verified", symbol: .verify).font(.haraka.caption).foregroundStyle(.textSecondary)
            } else {
                Text("Not verified yet").font(.haraka.caption).foregroundStyle(.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private func load() async {
        phase = .loading
        do {
            try await store.loadAdvisors()
            phase = .loaded
        } catch {
            phase = .failed
        }
    }

    private func choose(_ advisor: NutritionAdvisor) {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.choose(advisor)
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}

/// What the member's advisor sent: feedback, and the assigned plans by day and meal.
struct AdvisorUpdatesView: View {
    @Environment(MemberAdvisorStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var confirmsLeaving = false
    @State private var saveFailed = false

    var body: some View {
        List {
            if store.didFailToLoad {
                Section {
                    Text("Couldn't check for new updates.").foregroundStyle(.textSecondary)
                    Button("Try Again") { Task { await store.load() } }
                }
            }
            Section("Feedback") {
                if store.updates.feedback.isEmpty { Text("No feedback yet").foregroundStyle(.textSecondary) }
                ForEach(store.updates.feedback) { note in
                    VStack(alignment: .leading) {
                        Text(note.text)
                        Text(note.date, style: .date).font(.haraka.caption).foregroundStyle(.textSecondary)
                    }
                }
            }
            if store.updates.plans.isEmpty {
                Section("Meal Plans") { Text("No meal plans yet").foregroundStyle(.textSecondary) }
            }
            ForEach(store.updates.plans) { plan in
                Section(plan.name) {
                    LabeledContent("Duration") { Text("^[\(plan.weeks) weeks](inflect: true)") }
                    LabeledContent("Dates") {
                        Text(verbatim: "\(plan.startDate.formatted(.dateTime.day().month())) – \(plan.endDate.formatted(.dateTime.day().month()))")
                    }
                    LabeledContent("Progress") { progress(of: plan) }
                }
                ForEach(plan.scheduledDays, id: \.self) { day in
                    Section("\(plan.name) · Day \(day + 1)") { meals(of: plan, on: day) }
                }
            }
            if let advisor = store.advisor {
                Section {
                    Button("Stop Sharing with \(advisor.name)", role: .destructive) { confirmsLeaving = true }
                        .accessibilityIdentifier("advisor.stopSharing")
                        .confirmationDialog("Stop sharing your diary?", isPresented: $confirmsLeaving, titleVisibility: .visible) {
                            Button("Stop Sharing", role: .destructive) { leave() }
                        } message: {
                            Text("\(advisor.name) can no longer see your meals, and their plans and feedback are hidden here.")
                        }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("Advisor Updates")
        .task { await store.load() }
        .refreshable { await store.load() }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func progress(of plan: AdvisorMealPlan) -> Text {
        switch plan.progress() {
        case .upcoming: Text("Not started")
        case .week(let week): Text("Week \(week) of \(plan.weeks)")
        case .finished: Text("Finished")
        }
    }

    private func meals(of plan: AdvisorMealPlan, on day: Int) -> some View {
        ForEach(AdvisorMealPlan.mealOrder) { meal in
            let items = plan.items(on: day, in: meal)
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(meal.title).font(.headline)
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(item.serving.food.name)
                            Text("\(item.serving.count, format: .number) × \(item.serving.food.portion)")
                                .font(.haraka.caption)
                                .foregroundStyle(.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private func leave() {
        Task {
            do {
                try await store.leaveAdvisor()
                dismiss()
            } catch {
                saveFailed = true
            }
        }
    }
}

#Preview("Choose an Advisor") {
    NavigationStack { ChooseAdvisorView() }
        .environment(MemberAdvisorStore())
}

#Preview("Advisor Updates — Dark") {
    NavigationStack { AdvisorUpdatesView() }
        .environment(MemberAdvisorStore())
        .preferredColorScheme(.dark)
}
