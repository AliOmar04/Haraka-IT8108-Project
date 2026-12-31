import SwiftUI

/// Friends · Features F10 and F11 · Owner: Khalid.
///
/// Find a member by name and send a request, answer the requests that came in, and see or remove
/// friends. Friends can be invited to challenges and see "Friends" posts. Opened from the Community
/// tab and from New Challenge.
struct FriendsView: View {
    @Environment(FriendStore.self) private var store
    /// How far the floating tab bar reaches up the screen, so the last row can scroll clear of it.
    @Environment(\.floatingTabBarHeight) private var tabBarHeight

    @State private var search = PeopleSearch()
    /// "Try Again" bumps this, which starts listening again.
    @State private var attempt = 0
    @State private var removing: ChatPerson?
    /// The chat to open, after tapping a friend's message button.
    @State private var openChat: ChatTarget?
    @State private var errorMessage: LocalizedStringResource?

    var body: some View {
        List {
            Section {
                AddPersonField(prompt: "Add a friend by name", text: $search.text, identifier: "friends.search")
            }

            if search.status == .idle {
                lists
            } else {
                searchResults
            }
        }
        .contentMargins(.top, Spacing.small, for: .scrollContent)
        .readableListWidth()
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(.appBackground)
        .navigationTitle("Friends")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openChat) { ChatRoomView(target: $0) }
        .task(id: attempt) { await store.watch() }
        .task(id: search.text) { await search.run(store.search) }
        .confirmationDialog(
            "Remove this friend?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { person in
            Button("Remove \(person.name)", role: .destructive) {
                run { try await store.remove(person) }
            }
            Button("Keep", role: .cancel) {}
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    // MARK: Lists

    @ViewBuilder
    private var lists: some View {
        if !store.hasLoaded {
            if store.didFailToLoad {
                Section {
                    Text("Couldn't load your friends.")
                        .foregroundStyle(.textSecondary)
                    Button("Try Again") { attempt += 1 }
                        .accessibilityIdentifier("friends.retry")
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        } else {
            if !store.requests.isEmpty {
                Section("Requests") {
                    ForEach(store.requests) { row($0) }
                }
            }
            if !store.friends.isEmpty {
                Section {
                    ForEach(store.friends) { row($0) }
                } header: {
                    // The screen is already called Friends, so only name them beside other lists.
                    if hasRequests { Text("Friends") }
                }
            }
            if !store.sentRequests.isEmpty {
                Section("Sent") {
                    ForEach(store.sentRequests) { row($0) }
                }
            }
            if store.friends.isEmpty && !hasRequests {
                ContentUnavailableView { Label("No friends yet", symbol: .community) }
                    .listRowBackground(Color.clear)
            }
        }
    }

    private var hasRequests: Bool { !store.requests.isEmpty || !store.sentRequests.isEmpty }

    private var searchResults: some View {
        Section {
            switch search.status {
            case .idle, .searching:
                ProgressView().frame(maxWidth: .infinity)
            case .failed:
                Button("Can't search. Try Again") {
                    Task { await search.run(store.search) }
                }
            case .empty:
                ContentUnavailableView { Label("No results", symbol: .search) }
                    .listRowBackground(Color.clear)
            case .found:
                ForEach(search.results) { row($0) }
            }
        }
    }

    // MARK: Row

    private func row(_ person: ChatPerson) -> some View {
        HStack(spacing: Spacing.cardGap) {
            AvatarCircle()
            Text(verbatim: person.name)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Until the friends are known, a friend found by searching would show "Add".
            if store.working.contains(person.id) || !store.hasLoaded {
                ProgressView()
            } else {
                actions(for: person)
            }
        }
        .frame(minHeight: Size.minTouchTarget)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("friends.row.\(person.id)")
    }

    @ViewBuilder
    private func actions(for person: ChatPerson) -> some View {
        switch store.relation(to: person.id) {
        case .notFriends:
            PersonIconButton(symbol: .addUser, isProminent: true, label: Text("Add \(person.name)")) {
                run { try await store.add(person) }
            }
            .accessibilityIdentifier("friends.add.\(person.id)")
        case .requestSent:
            Button("Requested") {
                run { try await store.remove(person) }
            }
            .buttonStyle(.bordered)
            .tint(.textSecondary)
            .accessibilityLabel("Cancel request to \(person.name)")
            .accessibilityIdentifier("friends.withdraw.\(person.id)")
        case .requestReceived:
            PersonIconButton(symbol: .close, label: Text("Decline \(person.name)")) {
                run { try await store.remove(person) }
            }
            .accessibilityIdentifier("friends.decline.\(person.id)")
            PersonIconButton(symbol: .done, isProminent: true, label: Text("Accept \(person.name)")) {
                run { try await store.accept(person) }
            }
            .accessibilityIdentifier("friends.accept.\(person.id)")
        case .friends:
            PersonIconButton(symbol: .messages, isProminent: true, label: Text("Message \(person.name)")) {
                openChat = .person(id: person.id, name: person.name)
            }
            .accessibilityIdentifier("friends.message.\(person.id)")
            Menu {
                Button(role: .destructive) {
                    removing = person
                } label: {
                    Label("Remove Friend", symbol: .delete)
                }
                .accessibilityIdentifier("friends.remove.\(person.id)")
            } label: {
                Image(symbol: .more)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                    .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Options for \(person.name)")
            .accessibilityIdentifier("friends.menu.\(person.id)")
        }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch {
                errorMessage = FriendStore.message(for: error)
            }
        }
    }
}

#Preview("Friends") {
    NavigationStack {
        FriendsView()
    }
    .environment(FriendStore())
    .environment(ChatStore())
    .environment(AppState())
    .environment(WorkoutStore())
}
