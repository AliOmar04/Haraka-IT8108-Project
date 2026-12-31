import SwiftUI

/// Admin › Overview tab root — Screen 15.1 Admin Overview · Feature F15 · Owner: Tariq.
///
/// The Admin's home: platform numbers at a glance, how many people used the app each day this week,
/// and an "Action required" list that puts pending reports and expert applications first.
struct AdminOverviewRootView: View {
    @Environment(AdminStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var tileMinimumWidth = 150.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                content
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .clearsFloatingTabBar()
        .background(.appBackground)
        .navigationTitle("Overview")
        .navigationSubtitle("Admin · Haraka")
        .navigationBarTitleDisplayMode(.large)
        .task {
            if !store.hasLoaded { await store.load() }
        }
        .adminDestinations()
    }

    @ViewBuilder
    private var content: some View {
        if !store.hasLoaded {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.cardGap * 3)
        } else if store.didFailToLoad {
            ContentUnavailableView {
                Label("Couldn't load the overview", symbol: .reports)
            } description: {
                Text("Please try again.")
            } actions: {
                Button("Try Again") { Task { await store.load() } }
            }
        } else {
            // iPhone: one column, as in the prototype. iPad: numbers and chart on the left, tasks on the right.
            AdaptiveColumns {
                VStack(spacing: Spacing.cardGap) {
                    statTiles
                    DailySignUpsCard(days: store.stats.dailySignUps)
                }
            } trailing: {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    actionRequired
                    gymHoursCard
                }
            }
            if sizeClass == .regular { topReports }
        }
    }

    // MARK: Numbers

    /// Two tiles per row, or one per row when the text is large.
    private var statTiles: some View {
        // Two fixed columns on iPad: a wide (landscape) column would fit three and leave one tile alone.
        let columns = sizeClass == .regular && !typeSize.isAccessibilitySize
            ? Array(repeating: GridItem(.flexible(), spacing: Spacing.tileGap), count: 2)
            : [GridItem(.adaptive(minimum: tileMinimumWidth), spacing: Spacing.tileGap)]
        return LazyVGrid(columns: columns, spacing: Spacing.tileGap) {
            StatTile(symbol: .community, tint: .indigoStrong, label: "Total users", value: store.stats.totalUsers.formatted())
            StatTile(symbol: .addUser, tint: .igniteStrong, label: "New this week", value: "+\(store.stats.newThisWeek.formatted())")
            StatTile(symbol: .reports, tint: .coralStrong, label: "Open reports", value: store.openReports.count.formatted())
            StatTile(symbol: .verify, tint: .success, label: "Pending experts", value: store.pendingApplications.count.formatted())
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin.stats")
    }

    // MARK: Action required

    private var actionRequired: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            Text("Action required")
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)

            HarakaCard {
                VStack(spacing: Spacing.cardGap) {
                    reportsRow
                    Divider()
                    applicationsRow
                    Divider()
                    groupsRow
                }
            }
        }
    }

    private var reportsRow: some View {
        let count = store.openReports.count
        return ActionRequiredRow(
            symbol: .reports,
            tint: .coralStrong,
            background: .coralTint,
            title: reportsTitle(count),
            subtitle: count == 0
                ? Text("Nothing is waiting for review")
                : store.highRiskCount == 0
                    ? Text("None marked high-risk by AI")
                    : Text("\(store.highRiskCount) marked high-risk by AI")
        ) {
            trailingAction("Review", route: .reportQueue, isNeeded: count > 0, identifier: "admin.action.reports")
        }
    }

    private var applicationsRow: some View {
        let count = store.pendingApplications.count
        return ActionRequiredRow(
            symbol: .verify,
            tint: .success,
            background: .mintTint,
            title: applicationsTitle(count),
            subtitle: waitingText
        ) {
            trailingAction("Verify", route: .applicationQueue, isNeeded: count > 0, identifier: "admin.action.verify")
        }
    }

    private var groupsRow: some View {
        NavigationLink(value: AdminRoute.flaggedGroups) {
            ActionRequiredRow(
                symbol: .community,
                tint: .indigoStrong,
                background: .indigoTint,
                title: groupsTitle(store.openFlaggedGroups.count),
                subtitle: groupReasons
            ) {
                Image(symbol: .disclosure)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("admin.action.groups")
    }

    /// A pill that opens a queue, or a check mark when the queue is empty.
    @ViewBuilder
    private func trailingAction(_ title: LocalizedStringKey, route: AdminRoute, isNeeded: Bool, identifier: String) -> some View {
        if isNeeded {
            NavigationLink(value: route) {
                Text(title)
            }
            .buttonStyle(PillButtonStyle(style: .neutral))
            .accessibilityIdentifier(identifier)
        } else {
            Image(symbol: .done)
                .foregroundStyle(.success)
                .accessibilityLabel("All done")
        }
    }

    /// iPad: the first open reports, riskiest first, as in the Reports tab.
    @ViewBuilder
    private var topReports: some View {
        let reports = store.openReports.prefix(4)
        if !reports.isEmpty {
            Text("Reports to review")
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.small)
            CardGrid {
                ForEach(reports) { report in
                    NavigationLink(value: AdminRoute.report(report.id)) { ReportRow(report: report) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("admin.report.\(report.id)")
                }
            }
        }
    }

    // MARK: Gym hours

    /// Opens the gym opening-hours settings, which decide when gym coaches can be booked.
    private var gymHoursCard: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            Text("Gyms")
                .font(.haraka.title)
                .foregroundStyle(.textPrimary)
                .accessibilityAddTraits(.isHeader)

            HarakaCard {
                NavigationLink(value: AdminRoute.gymHours) {
                    ActionRequiredRow(
                        symbol: .schedule,
                        tint: .indigoStrong,
                        background: .indigoTint,
                        title: Text("Gym operating hours"),
                        subtitle: Text("Set opening and closing times for each day")
                    ) {
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("admin.gymHours")
            }
        }
    }

    // MARK: Wording

    private func reportsTitle(_ count: Int) -> Text {
        switch count {
        case 0: Text("No open reports")
        case 1: Text("1 reported post or message")
        default: Text("\(count) reported posts & messages")
        }
    }

    private func applicationsTitle(_ count: Int) -> Text {
        switch count {
        case 0: Text("No expert applications")
        case 1: Text("1 expert application")
        default: Text("\(count) expert applications")
        }
    }

    private var waitingText: Text {
        switch store.oldestPendingDays {
        case nil: Text("Everyone has been reviewed")
        case 0: Text("Oldest waiting less than a day")
        case 1: Text("Oldest waiting 1 day")
        case let days?: Text("Oldest waiting \(days) days")
        }
    }

    private func groupsTitle(_ count: Int) -> Text {
        switch count {
        case 0: Text("No groups flagged")
        case 1: Text("1 group flagged")
        default: Text("\(count) groups flagged")
        }
    }

    /// "Spam or unsafe advice": the distinct reasons, with the later ones in lower case.
    private var groupReasons: Text {
        var reasons: [String] = []
        for reason in store.openFlaggedGroups.map(\.reason) where !reasons.contains(reason) {
            reasons.append(reason)
        }
        let sentence = reasons.enumerated()
            .map { $0.offset == 0 ? $0.element : $0.element.lowercased() }
            .joined(separator: " or ")
        return sentence.isEmpty ? Text("Nothing to review") : Text(verbatim: sentence)
    }
}

#Preview("Admin Overview") {
    NavigationStack {
        AdminOverviewRootView()
    }
    .environment(AdminStore())
}

#Preview("Admin Overview — Dark") {
    NavigationStack {
        AdminOverviewRootView()
    }
    .environment(AdminStore())
    .preferredColorScheme(.dark)
}
