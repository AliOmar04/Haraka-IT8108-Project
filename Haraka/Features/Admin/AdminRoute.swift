import SwiftUI

/// Screens pushed inside the Admin tabs (Feature 15). Each tab root registers them once with
/// `adminDestinations()`, so the same screens open from the Overview shortcuts and from their own tab.
enum AdminRoute: Hashable {
    /// The queue of open reports.
    case reportQueue
    /// One report to review (Screen 15.2).
    case report(ModerationReport.ID)
    /// The queue of expert applications.
    case applicationQueue
    /// Groups flagged for review.
    case flaggedGroups

    @ViewBuilder
    var screen: some View {
        switch self {
        case .reportQueue:
            ReportQueueView()
        case .report(let reportID):
            ReviewReportView(reportID: reportID)
        case .applicationQueue:
            PlaceholderScreen(title: "Verify", screen: "15.3 Expert Verification", feature: "F15", owner: "Tariq")
        case .flaggedGroups:
            FlaggedGroupsView()
        }
    }
}

extension View {
    /// Registers the Admin's pushed screens. Apply once, on a tab's root view.
    func adminDestinations() -> some View {
        navigationDestination(for: AdminRoute.self) { route in
            route.screen
        }
    }
}
