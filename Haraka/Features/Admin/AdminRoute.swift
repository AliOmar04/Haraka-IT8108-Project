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
    /// One expert application to verify (Screen 15.3).
    case application(ExpertApplication.ID)
    /// Groups flagged for review.
    case flaggedGroups
    /// Opening hours of the gyms coaches work from.
    case gymHours

    @ViewBuilder
    var screen: some View {
        switch self {
        case .reportQueue:
            ReportQueueView()
        case .report(let reportID):
            ReviewReportView(reportID: reportID)
        case .applicationQueue:
            ApplicationQueueView()
        case .application(let applicationID):
            ExpertVerificationView(applicationID: applicationID)
        case .flaggedGroups:
            FlaggedGroupsView()
        case .gymHours:
            GymHoursView()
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
