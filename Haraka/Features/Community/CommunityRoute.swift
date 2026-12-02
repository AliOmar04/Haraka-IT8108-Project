import SwiftUI

/// Screens pushed from the Community tab by Feature 11.
enum CommunityRoute: Hashable {
    /// Screen 11.2 Group Page.
    case group(CommunityGroup.ID)
    /// Screen 12.1 Messages (Feature 12).
    case messages
    /// A group's chat (Screen 12.2, Feature 12).
    case chat(name: String)

    @ViewBuilder
    var screen: some View {
        switch self {
        case .group(let id):
            GroupPageView(groupID: id)
        case .messages:
            MessagesRootView()
        case .chat(let name):
            PlaceholderScreen(title: "\(name)", screen: "12.2 Group Chat", feature: "F12", owner: "Khalid")
        }
    }
}
