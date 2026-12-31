import SwiftUI

/// Profile for the Coach, Advisor and Admin roles. Owner: Tariq.
///
/// Shows who is signed in and the facts that matter for the role: a coach or advisor sees their
/// public expert profile and their booking numbers, an admin sees the platform's moderation numbers.
struct StaffProfileView: View {
    let role: UserRole

    @Environment(AppState.self) private var appState
    @Environment(\.expertVerification) private var verification
    @Environment(AccountSettingsStore.self) private var settings
    @Environment(ExpertStore.self) private var experts
    @Environment(CoachStore.self) private var coach
    @Environment(AdminStore.self) private var admin

    @State private var isEditing = false

    /// The expert record behind a coach or an advisor.
    private var expert: Expert? { experts.allExperts.first { $0.id == expertID } }

    private var expertID: Expert.ID {
        ExpertStore.expertID(for: appState.currentUser)
            ?? (role == .advisor ? ExpertStore.demoAdvisorID : ExpertStore.demoCoachID)
    }

    private var displayName: String {
        let saved = settings.profile.name
        return saved.isEmpty ? (appState.currentUser?.name ?? String(localized: role.title)) : saved
    }

    /// A real Firebase account, as opposed to the Debug role picker or a sample-data run, where the
    /// numbers are sample data and labelled so.
    private var isRealAccount: Bool {
        let id = appState.currentUser?.id ?? ""
        return !FirebaseSetup.usesSampleData && !id.isEmpty && !id.hasPrefix("mock-")
    }

    var body: some View {
        ProfileScaffold {
            ProfileIdentityCard(name: displayName, role: role, email: appState.currentUser?.email)
            switch role {
            case .coach, .advisor:
                if !verification.isVerified {
                    // Members can book them, and they can create plans, once an admin verifies them.
                    VerificationRequiredNote(action: role == .coach
                        ? "take bookings, create programs and set your availability"
                        : "take bookings, create meal plans and set your availability")
                        .accessibilityIdentifier("profile.expertPending")
                }
                expertCards
                if !isRealAccount { sampleNote }
            case .admin:
                adminCard
                if !isRealAccount { sampleNote }
            case .member: EmptyView()
            }
        }
        .task {
            if !settings.hasLoaded { await settings.load() }
            switch role {
            case .coach:
                await experts.refresh()
                if !coach.hasLoaded { await coach.load() }
            case .advisor:
                await experts.refresh()
            case .admin:
                if !admin.hasLoaded { await admin.load() }
            case .member: break
            }
        }
    }

    // MARK: Coach and advisor

    @ViewBuilder
    private var expertCards: some View {
        if let expert {
            ProfileFactsCard(title: "Your expert profile", facts: [
                ProfileFact(label: "Status", value: String(localized: expert.isVerified ? "Verified" : "Waiting for verification")),
                ProfileFact(label: "Rating", value: expert.reviewCount == 0
                    ? String(localized: "No reviews yet")
                    : "\(expert.rating.formatted(.number.precision(.fractionLength(1)))) (\(expert.reviewCount))"),
                ProfileFact(label: "Price per session", value: expert.priceText),
                ProfileFact(label: "Experience", value: String(localized: "\(expert.yearsExperience) years")),
                ProfileFact(label: "Specialties", value: expert.specialties.joined(separator: ", ")),
                ProfileFact(label: "Languages", value: expert.languages.joined(separator: ", ")),
            ], identifier: "profile.expert")
            SecondaryButton("Edit Expert Profile", symbol: .edit) { isEditing = true }
                .accessibilityIdentifier("profile.editExpert")
                .sheet(isPresented: $isEditing) { ExpertDetailsView(expert: expert) }
            if !expert.credentials.isEmpty {
                ProfileFactsCard(
                    title: "Credentials",
                    facts: expert.credentials.map { ProfileFact(label: "Certified", value: $0) },
                    identifier: "profile.credentials"
                )
            }
        }
        ProfileFactsCard(title: "Your work", facts: workFacts, identifier: "profile.work")
    }

    private var workFacts: [ProfileFact] {
        var facts: [ProfileFact] = []
        if role == .coach {
            facts.append(ProfileFact(label: "Active clients", value: "\(coach.activeClientCount)"))
        }
        facts.append(ProfileFact(label: "Booking requests", value: "\(experts.requests(for: expertID).count)"))
        facts.append(ProfileFact(label: "Upcoming sessions", value: "\(experts.confirmedSessions(for: expertID).count)"))
        return facts
    }

    private var sampleNote: some View {
        Text("Demo account: these numbers are sample data.")
            .font(.haraka.caption)
            .foregroundStyle(.textSecondary)
            .accessibilityIdentifier("profile.sampleNote")
    }

    // MARK: Admin

    /// Open reports come from Firestore for a real account. The other numbers are still sample data,
    /// so a real account only sees the reports.
    private var adminCard: some View {
        let reports = ProfileFact(label: "Open reports", value: "\(admin.openReports.count)")
        let sample = [
            ProfileFact(label: "Applications waiting", value: "\(admin.pendingApplications.count)"),
            ProfileFact(label: "Flagged groups", value: "\(admin.openFlaggedGroups.count)"),
            ProfileFact(label: "Total users", value: "\(admin.stats.totalUsers)"),
            ProfileFact(label: "New this week", value: "\(admin.stats.newThisWeek)"),
        ]
        return ProfileFactsCard(title: "Platform today", facts: isRealAccount ? [reports] : [reports] + sample, identifier: "profile.platform")
    }
}

#Preview("Coach profile") {
    NavigationStack { StaffProfileView(role: .coach) }
        .environment(AppState())
        .environment(AccountSettingsStore())
        .environment(NotificationStore())
        .environment(ExpertStore())
        .environment(CoachStore())
        .environment(AdminStore())
}
