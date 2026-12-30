import SwiftUI

/// Screens pushed from the Community tab by Feature 11.
enum CommunityRoute: Hashable {
    /// Screen 11.2 Group Page.
    case group(CommunityGroup.ID)
    /// The member's friends and friend requests.
    case friends
    /// Screen 12.1 Messages (Feature 12).
    case messages
    /// A group's chat (Screen 12.2, Feature 12).
    case chat(ChatTarget)

    @ViewBuilder
    var screen: some View {
        switch self {
        case .group(let id):
            GroupPageView(groupID: id)
        case .friends:
            FriendsView()
        case .messages:
            MessagesRootView()
        case .chat(let target):
            ChatRoomView(target: target)
        }
    }
}
