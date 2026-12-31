import SwiftUI

/// The coach's side of Screen 2.2 AI Weekly Plan (Feature F2 ★, Owner: Naser): a client's AI plan
/// waiting for the coach's approval, opened from "Needs attention" on the coach dashboard.
///
/// It shows the plan the client sent. A sample client has not sent one, so theirs is made on the
/// phone from their goal.
struct ClientAIPlanView: View {
    @Environment(CoachStore.self) private var store
    let clientID: Client.ID

    @State private var isApproving = false
    @State private var didFail = false

    private var client: Client? { store.client(id: clientID) }
    private var sentPlan: WeeklyPlan? { store.planReview(for: clientID)?.plan }

    private var plan: WeeklyPlan {
        sentPlan ?? WeeklyPlanMaker.plan(for: WeeklyPlanInput(startDate: .now, profile: Self.profile(forGoal: client?.goal ?? "")))
    }

    private var isApproved: Bool { client.map { !$0.hasAIPlanToReview } ?? false }

    var body: some View {
        let plan = self.plan
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if let client, sentPlan == nil {
                    Text("Goal: \(client.goal)")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                PlanReasonCard(plan: plan)
                ForEach(plan.days) { PlanDayCard(day: $0) }
                PlanNutritionCard(plan: plan)

                if let client {
                    PrimaryButton("Approve Plan", isLoading: isApproving, isSuccess: isApproved, successTitle: "Approved") {
                        approve()
                    }
                    .accessibilityIdentifier("clientPlan.approve")

                    NavigationLink(value: CoachRoute.chat(.person(id: client.id, name: client.name))) {
                        Text("Message \(client.name) about changes")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textLink)
                            .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                    }
                }
            }
            .readableColumn()
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("\(client?.name ?? String(localized: "Client"))'s AI plan")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't approve the plan", isPresented: $didFail) {
            Button("OK") {}
        } message: {
            Text("Check your connection and try again.")
        }
    }

    private func approve() {
        guard !isApproving, !isApproved else { return }
        isApproving = true
        Task {
            defer { isApproving = false }
            do { try await store.approveAIPlan(for: clientID) } catch { didFail = true }
        }
    }

    /// The health profile behind a client's goal, e.g. "Run a 10K".
    static func profile(forGoal goal: String) -> HealthProfile {
        let goal = goal.lowercased()
        var profile = HealthProfile(activityLevel: .moderate)
        if goal.contains("run") || goal.contains("10k") {
            profile.goals = [.trainForRace]
        } else if goal.contains("muscle") || goal.contains("strength") {
            profile.goals = [.buildMuscle]
        } else if goal.contains("lose") {
            profile.goals = [.loseWeight]
        } else {
            profile.goals = [.stayActive]
        }
        profile.ramadanMode = goal.contains("ramadan")
        return profile
    }
}

#Preview {
    NavigationStack {
        ClientAIPlanView(clientID: SampleCoaching.hassan.id)
    }
    .environment(CoachStore())
}
