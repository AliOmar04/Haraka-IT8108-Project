import SwiftUI

/// Edit Post · Feature F11 · Owner: Khalid. Changes the words of the member's own post. Its photos,
/// workout and audience stay as they were.
struct EditPostView: View {
    let post: CommunityPost

    @Environment(CommunityStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var text: String
    @State private var isWorking = false
    @State private var isConfirmingDiscard = false
    @State private var didFail = false
    @State private var isSuspended = false

    init(post: CommunityPost) {
        self.post = post
        _text = State(initialValue: post.text)
    }

    private var hasChanges: Bool { text != post.text }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What's on your mind?", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                        .accessibilityIdentifier("editPost.text")
                } footer: {
                    Text(verbatim: "\(text.count) / \(PostDraft.maxLength)")
                        .foregroundStyle(text.count > PostDraft.maxLength ? Color.alert : Color.textSecondary)
                }
            }
            .disabled(isWorking)
            .scrollContentBackground(.hidden)
            .background(.appBackground)
            .navigationTitle("Edit Post")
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
                    .accessibilityIdentifier("editPost.cancel")
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isWorking {
                        ProgressView()
                    } else {
                        Button("Save") { save() }
                            .disabled(!hasChanges || !post.canChangeText(to: text))
                            .accessibilityIdentifier("editPost.save")
                    }
                }
            }
            .alert("Couldn't save your post", isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                if isSuspended {
                    Text("Your account is suspended, so you can't change posts.")
                } else {
                    Text("Check your internet connection and try again.")
                }
            }
        }
        .interactiveDismissDisabled(hasChanges || isWorking)
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await store.edit(post, text: text)
                dismiss()
            } catch {
                isSuspended = error as? CommunityError == .suspended
                didFail = true
            }
        }
    }
}
