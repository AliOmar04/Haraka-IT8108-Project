import SwiftUI

/// The sections of a group page (Screen 11.2).
private enum GroupTab: String, CaseIterable, Identifiable {
    case posts
    case events
    case members
    case chat

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .posts: "Posts"
        case .events: "Events"
        case .members: "Members"
        case .chat: "Chat"
        }
    }
}

/// Screen 11.2 Group Page · Feature F11 · Owner: Khalid.
///
/// A group's identity (cover, name, privacy, members, place), Join and Invite actions, a Posts /
/// Events / Members / Chat control, upcoming events with Join Event, and the group rules.
struct GroupPageView: View {
    @Environment(CommunityStore.self) private var store
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.dismiss) private var dismiss
    /// Which join button is working ("group" or an event id), and which just finished.
    /// While either is set the Join button stays on screen, so the result shows in place.
    @State private var joining: String?
    @State private var justJoined: String?
    /// How far the floating tab bar reaches up the screen, so the last card can scroll clear of it.
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    let groupID: CommunityGroup.ID

    @State private var tab: GroupTab = .posts
    @State private var showsRules = false
    @State private var isConfirmingLeave = false
    @State private var isConfirmingReport = false
    @State private var didReport = false
    @State private var errorMessage: LocalizedStringResource?

    var body: some View {
        Group {
            if let group = store.group(id: groupID) {
                page(for: group)
            } else {
                ContentUnavailableView {
                    Label("Group not found", symbol: .community)
                }
            }
        }
        .background(.appBackground)
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    private func page(for group: CommunityGroup) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                cover(for: group)

                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(verbatim: group.name)
                        .font(.haraka.largeTitle)
                        .foregroundStyle(.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: CommunityFormat.groupInfo(group))
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                    if !group.about.isEmpty {
                        Text(verbatim: group.about)
                            .font(.haraka.body)
                            .foregroundStyle(.textPrimary)
                            .padding(.top, Spacing.xSmall)
                    }
                }

                actions(for: group)

                Picker("Section", selection: $tab) {
                    ForEach(GroupTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("group.segment")

                if store.canSeeContent(of: group) {
                    content(for: group)
                } else {
                    privateNotice
                }

                rulesCard(for: group)
            }
            .frame(maxWidth: Size.controlMaxWidth * 1.4)
            .frame(maxWidth: .infinity)
            .screenMargins()
            .padding(.bottom, Spacing.cardGap)
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .refreshable { await store.load() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(item: String(localized: "Join \(group.name) on Haraka")) {
                        Label("Share group", symbol: .share)
                    }
                    if store.isHost(of: group) {
                        Button(role: .destructive) {
                            isConfirmingLeave = true
                        } label: {
                            Label("Delete group", symbol: .delete)
                        }
                        .accessibilityIdentifier("group.delete")
                    } else {
                        Button(role: .destructive) {
                            isConfirmingReport = true
                        } label: {
                            Label("Report group", symbol: .reports)
                        }
                        .accessibilityIdentifier("group.report")
                    }
                } label: {
                    Label("More options", symbol: .more)
                }
                .accessibilityIdentifier("group.menu")
            }
        }
        // The host can't leave their own group, only delete it.
        .confirmationDialog(
            store.isHost(of: group) ? Text("Delete \(group.name)?") : Text("Leave \(group.name)?"),
            isPresented: $isConfirmingLeave, titleVisibility: .visible
        ) {
            if store.isHost(of: group) {
                Button("Delete Group", role: .destructive) {
                    run {
                        try await store.delete(group)
                        dismiss()
                        await chatStore.closeGroupChat(groupID: group.id)
                    }
                }
                Button("Keep", role: .cancel) {}
            } else {
                Button("Leave Group", role: .destructive) {
                    run {
                        try await store.setJoined(false, in: group)
                        // Leaving the group also leaves its chat.
                        await chatStore.leaveGroupChat(groupID: group.id)
                    }
                }
                Button("Stay", role: .cancel) {}
            }
        } message: {
            if store.isHost(of: group) {
                Text("The group and its posts disappear for everyone.")
            }
        }
        .confirmationDialog("Why are you reporting this group?", isPresented: $isConfirmingReport, titleVisibility: .visible) {
            ForEach(ReportReasons.all, id: \.self) { reason in
                Button(reason) {
                    run {
                        try await store.report(group, reason: reason)
                        didReport = true
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert(Text("Report sent"), isPresented: $didReport) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: Header

    private func cover(for group: CommunityGroup) -> some View {
        // Stand-in for the group's cover photo until groups can have one.
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .fill(Color.igniteTint)
            .frame(height: 150)
            .overlay {
                Image(symbol: group.isPublic ? .community : .privateGroup)
                    .font(.system(size: 44))
                    .foregroundStyle(.textLink)
            }
            .accessibilityHidden(true)
    }

    private func actions(for group: CommunityGroup) -> some View {
        HStack(spacing: Spacing.cardGap) {
            // Join Group shows a spinner, then a green "Joined" in the same place, then settles into
            // the normal Joined button.
            if store.isHost(of: group) {
                // Not a button: the host can't leave. Deleting the group is in the "…" menu.
                Label("Host", symbol: .done)
                    .font(.haraka.button)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                    .background(.border, in: .capsule)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("group.host")
            } else if group.isJoined && justJoined != "group" {
                SecondaryButton("Joined", symbol: .done) {
                    isConfirmingLeave = true
                }
                .accessibilityIdentifier("group.joined")
            } else {
                PrimaryButton(
                    "Join Group", symbol: .add,
                    isLoading: joining == "group", isSuccess: justJoined == "group", successTitle: "Joined"
                ) {
                    join("group") {
                        try await store.setJoined(true, in: group)
                        await chatStore.prepareChat(for: .group(id: group.id, name: group.name))
                    }
                }
                .accessibilityIdentifier("group.join")
            }

            ShareLink(item: String(localized: "Join \(group.name) on Haraka")) {
                Label("Invite", symbol: .add)
                    .font(.haraka.button)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: Size.primaryButtonHeight)
                    .overlay { Capsule().strokeBorder(Color.textPrimary, lineWidth: 1.5) }
                    .contentShape(.capsule)
            }
            .accessibilityIdentifier("group.invite")
        }
        .harakaAnimation(Motion.celebrate, value: justJoined)
    }

    // MARK: Sections

    @ViewBuilder
    private func content(for group: CommunityGroup) -> some View {
        switch tab {
        case .posts:
            let posts = store.posts(in: group.id)
            if posts.isEmpty {
                ContentUnavailableView {
                    Label("No posts yet", symbol: .comment)
                }
            }
            MasonryGrid {
                ForEach(posts) { PostCard(post: $0) }
            }
        case .events:
            let events = store.upcomingEvents(in: group)
            if events.isEmpty {
                ContentUnavailableView {
                    Label("No upcoming events", symbol: .schedule)
                }
            }
            CardGrid {
                ForEach(events) { eventCard($0, in: group) }
            }
        case .members:
            CardGrid {
                ForEach(group.members) { memberRow($0) }
            }
        case .chat where !group.isJoined:
            ContentUnavailableView {
                Label("Join to chat", symbol: .privateGroup)
            }
            .accessibilityIdentifier("group.chat.locked")
        case .chat:
            NavigationLink(value: CommunityRoute.chat(.group(id: group.id, name: group.name))) {
                HarakaCard {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: .messages)
                            .font(.title3)
                            .foregroundStyle(.textLink)
                            .accessibilityHidden(true)
                        Text("Group chat")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("group.chat")
        }
    }

    private func eventCard(_ event: GroupEvent, in group: CommunityGroup) -> some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    Label {
                        Text(verbatim: CommunityFormat.eventDate(event.startDate))
                    } icon: {
                        Image(symbol: .schedule)
                    }
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ChallengeBadge(text: Text(event.difficulty.title))
                }

                Text("\(event.title) · \(event.goingCount) going")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)

                if event.isMemberGoing && justJoined != "\(event.id)" {
                    SecondaryButton("You're Going", symbol: .done) {
                        run { try await store.setGoing(false, to: event, in: group) }
                    }
                    .accessibilityIdentifier("event.leave.\(event.id)")
                } else {
                    PrimaryButton(
                        // A lock until the member joins the group.
                        "Join Event", symbol: group.isJoined ? nil : .privateGroup,
                        isLoading: joining == "\(event.id)", isSuccess: justJoined == "\(event.id)", successTitle: "You're Going"
                    ) {
                        join("\(event.id)") { try await store.setGoing(true, to: event, in: group) }
                    }
                    .disabled(!group.isJoined)
                    .accessibilityHint(group.isJoined ? Text(verbatim: "") : Text("Join the group first"))
                    .accessibilityIdentifier("event.join.\(event.id)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("event.card.\(event.id)")
    }

    private func memberRow(_ member: GroupMember) -> some View {
        HarakaCard {
            HStack(spacing: Spacing.cardGap) {
                AvatarCircle()
                Text(verbatim: member.name)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if member.isHost {
                    ChallengeBadge(text: Text("Host"))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var privateNotice: some View {
        ContentUnavailableView {
            Label("This group is private", symbol: .privateGroup)
        }
    }

    // MARK: Rules

    private func rulesCard(for group: CommunityGroup) -> some View {
        Button {
            withAnimation { showsRules.toggle() }
        } label: {
            HarakaCard {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: .guidelines)
                            .font(.title3)
                            .foregroundStyle(.textPrimary)
                            .accessibilityHidden(true)
                        Text("Group rules")
                            .font(.haraka.headline)
                            .foregroundStyle(.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .rotationEffect(.degrees(showsRules ? 90 : 0))
                            .accessibilityHidden(true)
                    }

                    if showsRules {
                        ForEach(Array(group.rules.enumerated()), id: \.offset) { _, rule in
                            Text(verbatim: "• \(rule)")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(showsRules ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("group.rules")
    }

    /// Runs a join with a spinner in the button, then holds the green done state for a moment.
    private func join(_ key: String, _ action: @escaping () async throws -> Void) {
        guard joining == nil else { return }
        joining = key
        Task {
            do {
                try await action()
                joining = nil
                justJoined = key
                try? await Task.sleep(for: .seconds(1.1))
                // Another button may be showing its own result by now.
                if justJoined == key { justJoined = nil }
            } catch {
                joining = nil
                await show(error)
            }
        }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch {
                await show(error)
            }
        }
    }

    /// A group the host has just deleted can't be joined however often the member tries.
    private func show(_ error: Error) async {
        if error as? CommunityError == .notFound {
            await store.load()
            errorMessage = "This is no longer there. The host may have deleted it."
        } else {
            errorMessage = "Please try again."
        }
    }
}
