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
    @State private var errorMessage: LocalizedStringResource?

    var body: some View {
        List {
            Section {
                TextField("Search by name", text: $search.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("friends.search")
            } footer: {
                Text("Friends can join your challenges and see posts you share with Friends.")
            }

            if search.status == .idle {
                lists
            } else {
                searchResults
            }
        }
        .contentMargins(.bottom, tabBarHeight, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .background(.appBackground)
        .navigationTitle("Friends")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) { await store.watch() }
        .task(id: search.text) { await search.run(store.search) }
        .confirmationDialog(
            "Remove this friend?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { person in
            Button("Remove Friend", role: .destructive) {
                run { try await store.remove(person) }
            }
            Button("Keep", role: .cancel) {}
        } message: { person in
            Text("You and \(person.name) will no longer see each other's Friends posts.")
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
            Section("Your friends") {
                if store.friends.isEmpty {
                    Text("No friends yet. Search for someone to add them.")
                        .foregroundStyle(.textSecondary)
                }
                ForEach(store.friends) { row($0) }
            }
            if !store.sentRequests.isEmpty {
                Section("Sent requests") {
                    ForEach(store.sentRequests) { row($0) }
                }
            }
        }
    }

    private var searchResults: some View {
        Section("Results") {
            switch search.status {
            case .idle, .searching:
                ProgressView().frame(maxWidth: .infinity)
            case .failed:
                Button("Can't search. Try Again") {
                    Task { await search.run(store.search) }
                }
            case .empty:
                Text("No members found. Names are matched from the start.")
                    .foregroundStyle(.textSecondary)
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

    /// Bordered buttons, so each one is its own target inside a list row.
    @ViewBuilder
    private func actions(for person: ChatPerson) -> some View {
        switch store.relation(to: person.id) {
        case .notFriends:
            Button("Add") {
                run { try await store.add(person) }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Add \(person.name)")
            .accessibilityIdentifier("friends.add.\(person.id)")
        case .requestSent:
            Button("Cancel") {
                run { try await store.remove(person) }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Cancel request to \(person.name)")
            .accessibilityIdentifier("friends.withdraw.\(person.id)")
        case .requestReceived:
            Button("Decline") {
                run { try await store.remove(person) }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Decline \(person.name)")
            .accessibilityIdentifier("friends.decline.\(person.id)")
            Button("Accept") {
                run { try await store.accept(person) }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Accept \(person.name)")
            .accessibilityIdentifier("friends.accept.\(person.id)")
        case .friends:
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
}
