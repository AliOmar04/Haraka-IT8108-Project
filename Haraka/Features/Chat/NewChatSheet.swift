import SwiftUI

/// The pencil on Screen 12.1: pick one person to chat with them, or two or more to make a group.
/// `onStart` receives the chat to open once the sheet has closed.
///
/// It never lists everyone, so it still works when the app has many members: before anything is
/// typed it shows the people the member already chats with and their friends, and a search (two
/// letters or more) finds anyone else by the start of their name, a few at a time.
struct NewChatSheet: View {
    @Environment(ChatStore.self) private var store
    @Environment(FriendStore.self) private var friendStore
    @Environment(\.dismiss) private var dismiss

    let onStart: (ChatTarget) -> Void

    /// What the latest search found.
    @State private var results: [ChatPerson] = []
    @State private var isSearching = false
    @State private var didFailToSearch = false
    /// The text the latest search was for, so "No results" never shows before a search has run.
    @State private var searchedTerm: String?
    /// "Try Again" bumps this, which restarts the search like a change of text does.
    @State private var retry = 0
    /// The people picked so far, kept while the search text changes.
    @State private var chosen: [ChatPerson] = []
    @State private var groupName = ""
    @State private var search = ""
    @State private var isStarting = false
    @State private var didFailToStart = false
    @State private var failure = ""

    private var term: String? { ChatLogic.searchTerm(search) }
    private var isGroup: Bool { chosen.count > 1 }

    private func isChosen(_ person: ChatPerson) -> Bool {
        chosen.contains { $0.id == person.id }
    }

    private var recents: [ChatPerson] {
        store.recentPeople.filter { !isChosen($0) }
    }

    /// Friends the member hasn't chatted with yet. The others are under Recent.
    private var friends: [ChatPerson] {
        let recentIDs = Set(store.recentPeople.map(\.id))
        return friendStore.friends.filter { !recentIDs.contains($0.id) && !isChosen($0) }
    }

    /// The people the latest search found, once it matches what is typed. While the text has
    /// moved on, the old results are hidden instead of lingering under the spinner.
    private var foundPeople: [ChatPerson] {
        guard searchedTerm == term else { return [] }
        return results.filter { !isChosen($0) }
    }

    /// What restarts the search: the text to look for, or a retry.
    private struct SearchKey: Hashable {
        var term: String?
        var retry: Int
    }

    private enum SearchStatus { case idle, searching, failed, empty, found }

    private var searchStatus: SearchStatus {
        guard let term else { return .idle }
        if didFailToSearch && searchedTerm == term { return .failed }
        if isSearching || searchedTerm != term { return .searching }
        return results.isEmpty ? .empty : .found
    }

    /// One person is enough for a chat; a group also needs a name.
    private var canStart: Bool {
        guard !isStarting, !chosen.isEmpty else { return false }
        return !isGroup || !ChatLogic.trimmed(groupName).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                if isGroup {
                    Section {
                        TextField("Group name", text: $groupName)
                            .accessibilityIdentifier("newChat.groupName")
                    }
                }

                if !chosen.isEmpty {
                    Section {
                        ForEach(chosen) { row(for: $0) }
                    }
                }

                if term != nil {
                    if !foundPeople.isEmpty {
                        Section {
                            ForEach(foundPeople) { row(for: $0) }
                        }
                    } else if !chosen.isEmpty, searchStatus != .found {
                        // With people already chosen the full-screen message would cover them,
                        // so the state is one row in the list instead.
                        Section { statusRow }
                    }
                } else {
                    if !recents.isEmpty {
                        Section("Recent") {
                            ForEach(recents) { row(for: $0) }
                        }
                    }
                    if !friends.isEmpty {
                        Section("Friends") {
                            ForEach(friends) { row(for: $0) }
                        }
                    }
                }
            }
            .overlay { placeholder }
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("New Chat")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Search by name")
            // Keeps Cancel and Start on screen while the search field is in use.
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isStarting)
                        .accessibilityIdentifier("newChat.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Group {
                        if isGroup {
                            Button("Create Group") { Task { await start() } }
                        } else {
                            Button("Start Chat") { Task { await start() } }
                        }
                    }
                    .disabled(!canStart)
                    .accessibilityIdentifier("newChat.start")
                }
            }
            .alert("Couldn't start the chat", isPresented: $didFailToStart) {
                Button("OK") {}
            } message: {
                Text(verbatim: failure)
            }
        }
        // Closing now would open the chat by itself later.
        .interactiveDismissDisabled(isStarting)
        // Waits a moment after the last key press, and is cancelled by the next one.
        .task(id: SearchKey(term: term, retry: retry)) { await runSearch() }
    }

    private func row(for person: ChatPerson) -> some View {
        let isSelected = isChosen(person)

        return Button {
            if isSelected {
                chosen.removeAll { $0.id == person.id }
            } else {
                chosen.append(person)
            }
        } label: {
            HStack(spacing: Spacing.cardGap) {
                ChatIcon(kind: .direct)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: person.name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    if let role = person.role {
                        Text(role.title)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(symbol: .done)
                    .font(.haraka.headline)
                    .foregroundStyle(.textLink)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("newChat.person.\(person.id)")
    }

    /// The full-screen message, shown only while no one is chosen.
    @ViewBuilder
    private var placeholder: some View {
        if chosen.isEmpty {
            switch searchStatus {
            case .idle:
                if recents.isEmpty && friends.isEmpty {
                    ContentUnavailableView {
                        Label("Find people", symbol: .people)
                    }
                }
            case .searching:
                ProgressView()
            case .failed:
                ContentUnavailableView {
                    Label("Can't search", symbol: .warning)
                } description: {
                    Text("Check your internet connection and try again.")
                } actions: {
                    Button("Try Again") { retry += 1 }
                }
            case .empty:
                ContentUnavailableView.search(text: search)
            case .found:
                EmptyView()
            }
        }
    }

    /// The search state as a row, for when people are already chosen.
    @ViewBuilder
    private var statusRow: some View {
        switch searchStatus {
        case .searching:
            ProgressView().frame(maxWidth: .infinity)
        case .failed:
            Button("Can't search. Try Again") { retry += 1 }
        case .empty:
            Text("No results")
                .foregroundStyle(.textSecondary)
        case .idle, .found:
            EmptyView()
        }
    }

    private func runSearch() async {
        guard let text = term else {
            results = []
            isSearching = false
            didFailToSearch = false
            searchedTerm = nil
            return
        }
        isSearching = true
        didFailToSearch = false
        // A short pause, so a search doesn't run for every letter while someone is typing.
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        do {
            let found = try await store.searchPeople(text)
            if Task.isCancelled { return }
            results = found
            searchedTerm = text
        } catch {
            if Task.isCancelled { return }
            results = []
            didFailToSearch = true
            searchedTerm = text
        }
        isSearching = false
    }

    private func start() async {
        isStarting = true
        defer { isStarting = false }
        do {
            let target: ChatTarget
            if isGroup {
                target = try await store.startGroupChat(title: groupName, with: chosen)
            } else if let person = chosen.first {
                target = try await store.startDirectChat(with: person)
            } else {
                return
            }
            onStart(target)
            dismiss()
        } catch {
            failure = ChatRoomStore.message(for: error)
            didFailToStart = true
        }
    }
}

#Preview("New Chat") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            NewChatSheet { _ in }
        }
        .environment(ChatStore())
        .environment(FriendStore())
}
