import SwiftUI

/// Admin › Verify tab root: the experts waiting for a decision, with Screen 15.3 Expert Verification one
/// tap away. Feature F15 · Owner: Tariq. The tab view wraps it in its own NavigationStack.
struct VerifyRootView: View {
    var body: some View {
        ApplicationQueueView()
            .adminDestinations()
    }
}

#Preview {
    NavigationStack {
        VerifyRootView()
    }
    .environment(AdminStore())
}
