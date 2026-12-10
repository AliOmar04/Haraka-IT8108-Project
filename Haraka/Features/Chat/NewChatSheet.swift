import SwiftUI

/// The pencil on Screen 12.1: pick one person to chat with them, or two or more to make a group.
/// `onStart` receives the chat to open once the sheet has closed.
struct NewChatSheet: View {
    @Environment(ChatStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let onStart: (ChatTarget) -> Void

    @State private var people: [ChatPerson] = []
    @State private var isLoading = true
    @State private var didFailToLoad = false
    @State private var selected: Set<ChatPerson.ID> = []
    @State private var groupName = ""
    @State private var search = ""
    @State private var isStarting = false
    @State private var didFailToStart = false

    private var chosen: [ChatPerson] {
        people.filter { selected.contains($0.id) }
    }

    private var isGroup: Bool { selected.count > 1 }

    private var visiblePeople: [ChatPerson] {
        let query = ChatLogic.trimmed(search)
        guard !query.isEmpty else { return people }
        return people.filter { $0.name.localizedStandardContains(query) }
    }

    /// One person is enough for a chat; a group also needs a name.
    private var canStart: Bool {
        guard !isStarting, !selected.isEmpty else { return false }
        return !isGroup || !ChatLogic.trimmed(groupName).isEmpty
    }

    var body: some View {
        NavigationStack {
            List {
                if isGroup {
                    Section {
                        TextField("Group name", text: $groupName)
                            .accessibilityIdentifier("newChat.groupName")
                    } footer: {
                        Text("You will be the admin of this group.")
                    }
                }

                Section {
                    ForEach(visiblePeople) { person in
                        row(for: person)
                    }
                } footer: {
                    if !people.isEmpty {
                        Text("Pick one person for a chat, or several for a group.")
                    }
                }
            }
            .overlay { placeholder }
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("New Chat")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Search people")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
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
                Text("Check your internet connection and try again.")
            }
        }
        .task { await load() }
    }

    private func row(for person: ChatPerson) -> some View {
        let isSelected = selected.contains(person.id)

        return Button {
            if isSelected {
                selected.remove(person.id)
            } else {
                selected.insert(person.id)
            }
        } label: {
            HStack(spacing: Spacing.cardGap) {
                ChatIcon(kind: .direct)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: person.name)
                        .font(.haraka.headline)
                        .foregroundStyle(.textPrimary)
                    Text(person.role.title)
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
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

    @ViewBuilder
    private var placeholder: some View {
        if isLoading {
            ProgressView()
        } else if didFailToLoad {
            ContentUnavailableView {
                Label("Can't load people", symbol: .warning)
            } description: {
                Text("Check your internet connection and try again.")
            } actions: {
                Button("Try Again") { Task { await load() } }
            }
        } else if people.isEmpty {
            ContentUnavailableView {
                Label("No one to chat with yet", symbol: .people)
            } description: {
                Text("Coaches, advisors and other members appear here once they have an account.")
            }
        } else if visiblePeople.isEmpty {
            ContentUnavailableView.search(text: search)
        }
    }

    private func load() async {
        isLoading = true
        didFailToLoad = false
        do {
            people = try await store.loadPeople()
        } catch {
            didFailToLoad = true
        }
        isLoading = false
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
}
