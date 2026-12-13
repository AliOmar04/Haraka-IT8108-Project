import SwiftUI

/// Admin › Reports tab root: the queue of open reports, with Screen 15.2 Review Report one tap away.
/// Feature F15 · Owner: Tariq. The tab view wraps it in its own NavigationStack.
struct ReportsRootView: View {
    var body: some View {
        ReportQueueView()
            .adminDestinations()
    }
}

#Preview {
    NavigationStack {
        ReportsRootView()
    }
    .environment(AdminStore())
}
