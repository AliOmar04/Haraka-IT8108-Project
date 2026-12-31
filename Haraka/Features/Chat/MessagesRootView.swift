import SwiftUI

/// Screen 12.1 Messages · Feature F12 · Owner: Khalid.
/// The inbox of every conversation: challenge and community groups, live activity chats and
/// one-to-one chats with coaches and advisors. It is the Messages tab of the Coach and Advisor
/// tab bars, and it opens from the Community tab for Members.
/// The tab view wraps it in its own NavigationStack, so the chat screen's route is declared here.
struct MessagesRootView: View {
    @Environment(ChatStore.self) private var store
    @Environment(AppState.self) private var appState
    @Environment(FriendStore.self) private var friendStore
    @Environment(ExpertStore.self) private var expertStore
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var isStartingChat = false
    /// A chat the member just started in New Chat. It is opened once the sheet has closed.
    @State private var pendingChat: ChatTarget?
    @State private var startedChat: ChatTarget?

    var body: some View {
        @Bindable var store = store

        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                filterChips
                content
            }
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .background(.appBackground)
        .navigationTitle("Messages")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $store.searchText, prompt: "Search chats")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isStartingChat = true
                } label: {
                    Label("New Chat", symbol: .edit)
                }
                .accessibilityIdentifier("messages.newChat")
            }
        }
        .navigationDestination(for: ChatTarget.self) { target in
            ChatRoomView(target: target)
        }
        .navigationDestination(item: $startedChat) { target in
            ChatRoomView(target: target)
        }
        .sheet(isPresented: $isStartingChat, onDismiss: {
            // Pushing while the sheet is still leaving is unreliable, so wait for it.
            startedChat = pendingChat
            pendingChat = nil
        }) {
            NewChatSheet { target in
                pendingChat = target
            }
        }
        // Starts again when a different member signs in, so one member never sees another's chats.
        .task(id: appState.currentUser?.id) {
            await store.watchInbox()
        }
        // Who is a friend and who is a coach, for the filter chips.
        .task(id: appState.currentUser?.id) {
            guard filters.contains(.friends) else { return }
            await expertStore.refresh()
            await friendStore.watch()
        }
    }

    private var filters: [ChatFilter] { ChatFilter.options(for: appState.currentUser?.role) }

    private var coachIDs: Set<String> {
        // The sample chats have their own coaches, who aren't in Find an Expert.
        Set(expertStore.allExperts.map(\.id)).union(SampleChat.coachIDs)
    }

    // MARK: Filter chips

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(filters) { filter in
                    SelectableChip(Text(filter.title), isSelected: store.filter == filter) {
                        store.filter = filter
                    }
                    .accessibilityIdentifier("messages.filter.\(filter.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: The list

    @ViewBuilder
    private var content: some View {
        let chats = store.visibleConversations(friendIDs: friendStore.friendIDs ?? [], coachIDs: coachIDs)

        if !store.hasLoaded {
            if store.didFailToLoad {
                ContentUnavailableView {
                    Label("Can't load your chats", symbol: .warning)
                } description: {
                    Text("Check your internet connection.")
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.screenMargin)
            }
        } else if chats.isEmpty {
            emptyState
        } else {
            HarakaCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(chats) { chat in
                        NavigationLink(value: ChatTarget(chat, viewer: store.memberID)) {
                            ConversationRow(conversation: chat, memberID: store.memberID)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("messages.row.\(chat.id)")

                        if chat.id != chats.last?.id {
                            Divider().padding(.leading, Spacing.cardPadding + Size.iconCircle + Spacing.cardGap)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if store.searchText.isEmpty {
            ContentUnavailableView {
                Label("No chats yet", symbol: .messages)
            }
        } else {
            ContentUnavailableView {
                Label("No chats found", symbol: .search)
            }
        }
    }
}

/// One row of the inbox: the chat's icon and name, its latest message, and the time or the unread count.
private struct ConversationRow: View {
    let conversation: ChatConversation
    let memberID: String

    var body: some View {
        let unread = conversation.unreadCount(for: memberID)

        HStack(spacing: Spacing.cardGap) {
            ChatIcon(kind: conversation.kind, title: conversation.title)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: conversation.displayTitle(for: memberID))
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .lineLimit(1)
                Text(verbatim: ChatLogic.preview(of: conversation, memberID: memberID))
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if unread > 0 {
                Text(verbatim: unread > 99 ? "99+" : "\(unread)")
                    .font(.haraka.caption)
                    .foregroundStyle(.textOnAction)
                    .padding(.horizontal, Spacing.small + 2)
                    .padding(.vertical, Spacing.xSmall)
                    .background(.primaryAction, in: .capsule)
                    .accessibilityLabel("\(unread) unread")
            } else if conversation.lastMessageAt != nil {
                Text(verbatim: ChatLogic.timeLabel(for: conversation.activityDate, now: .now))
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, Spacing.cardPadding)
        .padding(.vertical, Spacing.cardGap)
        .frame(minHeight: Size.minTouchTarget)
        .contentShape(.rect)
    }
}

#Preview("Messages") {
    NavigationStack {
        MessagesRootView()
    }
    .environment(AppState())
    .environment(ChatStore())
    .environment(FriendStore())
    .environment(ExpertStore())
    .environment(WorkoutStore())
}
