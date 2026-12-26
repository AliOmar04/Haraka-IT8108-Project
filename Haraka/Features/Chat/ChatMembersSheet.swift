import SwiftUI

/// The people in a group or challenge chat · Feature F12 · Owner: Khalid.
///
/// Everyone can see who is in the chat. In a private group (one made in New Chat) its admins add and
/// remove people here, and anyone can leave. The chat of a community group or a challenge follows
/// that group or challenge instead, so its people can't be changed here.
struct ChatMembersSheet: View {
    let room: ChatRoomStore
    /// Called after the member left the group, to close the chat.
    let onLeave: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var search = PeopleSearch()
    @State private var removing: ChatPerson?
    @State private var isConfirmingLeave = false
    /// The person being added or removed, so their row shows a spinner.
    @State private var working: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if room.canManagePeople {
                    addSection
                }

                Section("In this chat") {
                    ForEach(room.people) { memberRow($0) }
                }

                if room.isPrivateGroup {
                    Section {
                        Button("Leave Group", role: .destructive) { isConfirmingLeave = true }
                            .accessibilityIdentifier("members.leave")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(.appBackground)
            .navigationTitle("Members")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("members.done")
                }
            }
            .task(id: search.text) { await search.run(room.searchPeople) }
            .confirmationDialog(
                "Remove this person?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible,
                presenting: removing
            ) { person in
                Button("Remove", role: .destructive) {
                    change(person) { try await room.removePerson(person) }
                }
                Button("Keep", role: .cancel) {}
            } message: { person in
                Text("\(person.name) will no longer see this chat.")
            }
            .confirmationDialog("Leave this group?", isPresented: $isConfirmingLeave, titleVisibility: .visible) {
                Button("Leave Group", role: .destructive) {
                    Task {
                        await room.leaveGroup()
                        onLeave()
                        dismiss()
                    }
                }
                Button("Stay", role: .cancel) {}
            } message: {
                Text("An admin has to add you again to come back.")
            }
            .alert(
                "Something went wrong",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(verbatim: errorMessage ?? "")
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Adding

    private var addSection: some View {
        Section("Add people") {
            TextField("Search by name", text: $search.text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("members.search")

            switch search.status {
            case .idle:
                EmptyView()
            case .searching:
                ProgressView().frame(maxWidth: .infinity)
            case .failed:
                Button("Can't search. Try Again") {
                    Task { await search.run(room.searchPeople) }
                }
            case .empty:
                Text("No people found. Names are matched from the start.")
                    .foregroundStyle(.textSecondary)
            case .found:
                ForEach(search.results) { foundRow($0) }
            }
        }
    }

    private func foundRow(_ person: ChatPerson) -> some View {
        HStack(spacing: Spacing.cardGap) {
            name(of: person)
            if working == person.id {
                ProgressView()
            } else if room.isMember(person.id) {
                Text("In this chat")
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            } else {
                Button("Add") {
                    change(person) { try await room.addPerson(person) }
                }
                .buttonStyle(.bordered)
                .disabled(working != nil)
                .accessibilityLabel("Add \(person.name)")
                .accessibilityIdentifier("members.add.\(person.id)")
            }
        }
    }

    // MARK: Members

    private func memberRow(_ person: ChatPerson) -> some View {
        HStack(spacing: Spacing.cardGap) {
            name(of: person)
            if room.isGroupAdmin(person.id) {
                ChallengeBadge(text: Text("Admin"))
            }
            if working == person.id {
                ProgressView()
            } else if room.canManagePeople, person.id != room.memberID {
                Button {
                    removing = person
                } label: {
                    Image(symbol: .delete)
                        .foregroundStyle(.alert)
                        .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .disabled(working != nil)
                .accessibilityLabel("Remove \(person.name)")
                .accessibilityIdentifier("members.remove.\(person.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("members.row.\(person.id)")
    }

    private func name(of person: ChatPerson) -> some View {
        HStack(spacing: Spacing.cardGap) {
            AvatarCircle()
            Text(verbatim: person.id == room.memberID ? String(localized: "You") : person.name)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: Size.minTouchTarget)
    }

    private func change(_ person: ChatPerson, _ action: @escaping () async throws -> Void) {
        guard working == nil else { return }
        working = person.id
        Task {
            defer { working = nil }
            do {
                try await action()
            } catch {
                errorMessage = ChatRoomStore.message(for: error)
            }
        }
    }
}
