import SwiftUI

/// New Group · Feature F11 · Owner: Khalid.
///
/// A sheet that makes a community group: name, what it is about, its place, and whether anyone can
/// see its posts. The member becomes its host.
struct CreateGroupView: View {
    @Environment(CommunityStore.self) private var store
    @Environment(ChatStore.self) private var chatStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft = GroupDraft()
    @State private var isWorking = false
    @State private var isConfirmingDiscard = false
    @State private var didFail = false
    @State private var isSuspended = false

    private var hasChanges: Bool {
        !draft.name.isEmpty || !draft.about.isEmpty || !draft.location.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Group name", text: $draft.name)
                        .accessibilityIdentifier("createGroup.name")
                    TextField("What is it about? (optional)", text: $draft.about, axis: .vertical)
                        .lineLimit(2...5)
                        .accessibilityIdentifier("createGroup.about")
                    TextField("Place, e.g. Seef (optional)", text: $draft.location)
                        .accessibilityIdentifier("createGroup.location")
                } footer: {
                    if draft.isTooLong {
                        Text("Keep the name and place under \(GroupDraft.maxNameLength) characters and the description under \(GroupDraft.maxAboutLength).")
                            .foregroundStyle(.alert)
                    }
                }
                Section {
                    Toggle("Public group", isOn: $draft.isPublic)
                        .accessibilityIdentifier("createGroup.public")
                } footer: {
                    Text(draft.isPublic
                         ? "Anyone can see its posts and members."
                         : "Only people who join can see its posts and members.")
                }
                Section {
                    ForEach(SampleCommunity.defaultRules, id: \.self) { Text(verbatim: $0) }
                } header: {
                    Text("Group rules")
                } footer: {
                    Text("You will be the host of this group. You can delete it later.")
                }
            }
            .disabled(isWorking)
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("New Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges {
                            isConfirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("createGroup.cancel")
                    .confirmationDialog("Discard this group?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Group", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isWorking {
                        ProgressView()
                    } else {
                        Button("Create") { create() }
                            .disabled(!draft.isValid)
                            .accessibilityIdentifier("createGroup.submit")
                    }
                }
            }
            .alert("Couldn't create the group", isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                if isSuspended {
                    Text("Your account is suspended, so you can't create groups.")
                } else {
                    Text("Check your internet connection and try again.")
                }
            }
        }
        // Swiping down must not silently throw away what was typed.
        .interactiveDismissDisabled(hasChanges || isWorking)
    }

    private func create() {
        guard !isWorking, draft.isValid else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let group = try await store.createGroup(draft)
                await chatStore.prepareChat(for: .group(id: group.id, name: group.name))
                dismiss()
            } catch {
                isSuspended = error as? CommunityError == .suspended
                didFail = true
            }
        }
    }
}

#Preview("New Group") {
    CreateGroupView()
        .environment(CommunityStore())
        .environment(ChatStore())
}
