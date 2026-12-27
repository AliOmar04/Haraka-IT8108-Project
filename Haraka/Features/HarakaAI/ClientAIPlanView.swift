import SwiftUI

/// The coach's side of Screen 2.2 AI Weekly Plan (Feature F2 ★, Owner: Naser): a client's AI plan
/// waiting for the coach's approval, opened from "Needs attention" on the coach dashboard.
///
/// The coach's clients are sample data until members are linked to coaches in the database, so the
/// plan is made on the phone from the client's goal.
struct ClientAIPlanView: View {
    @Environment(CoachStore.self) private var store
    let clientName: String

    private var client: Client? { store.clients.first { $0.name == clientName } }

    private var plan: WeeklyPlan {
        WeeklyPlanMaker.plan(for: WeeklyPlanInput(startDate: .now, profile: Self.profile(forGoal: client?.goal ?? "")))
    }

    private var isApproved: Bool { client.map { !$0.hasAIPlanToReview } ?? false }

    var body: some View {
        let plan = self.plan
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                if let client {
                    Text("Goal: \(client.goal)")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                }
                PlanReasonCard(plan: plan)
                ForEach(plan.days) { PlanDayCard(day: $0) }
                PlanNutritionCard(plan: plan)

                if let client {
                    PrimaryButton("Approve Plan", isSuccess: isApproved, successTitle: "Approved") {
                        store.approveAIPlan(for: client.id)
                    }
                    .accessibilityIdentifier("clientPlan.approve")

                    NavigationLink(value: CoachRoute.chat(.contact(id: client.id, name: client.name))) {
                        Text("Message \(client.name) about changes")
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textLink)
                            .frame(maxWidth: .infinity, minHeight: Size.minTouchTarget)
                    }
                }
            }
            .screenMargins()
            .padding(.vertical, Spacing.cardGap)
        }
        .background(.appBackground)
        .clearsFloatingTabBar()
        .navigationTitle("\(clientName)'s AI plan")
        .navigationBarTitleDisplayMode(.inline)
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
        ClientAIPlanView(clientName: "Hassan A.")
    }
    .environment(CoachStore())
}
