import PhotosUI
import SwiftUI

/// Screen 11.3 Create Post · Feature F11 · Owner: Khalid.
///
/// A full-screen composer shown as a sheet: text, the member's last workout attached automatically,
/// photos, and an audience (Everyone, Friends, Group).
struct CreatePostView: View {
    @Environment(CommunityStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore
    @Environment(\.dismiss) private var dismiss

    @State private var draft = PostDraft()
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var didAttachLastWorkout = false
    @State private var isConfirmingDiscard = false
    @State private var isWorking = false
    /// Groups of picked photos still being read, so Post can't leave one out.
    @State private var photoLoads = 0
    @State private var didFail = false
    @State private var isSuspended = false
    /// The chosen group was deleted while the post was being written.
    @State private var isGroupGone = false
    @State private var didFailToAddPhoto = false
    @FocusState private var isTextFocused: Bool

    private static let maxPhotos = 4

    /// Closing would lose what the member wrote or added.
    private var hasChanges: Bool {
        !draft.trimmedText.isEmpty || !draft.photos.isEmpty
    }

    private var lastWorkout: WorkoutAttachment? {
        workoutStore.history.first.map { CommunityStore.attachment(for: $0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.cardGap) {
                    composer

                    if let attachment = draft.attachment {
                        WorkoutAttachmentCard(attachment: attachment) {
                            draft.attachment = nil
                        }
                    }

                    photos

                    audience
                }
                .frame(maxWidth: Size.controlMaxWidth)
                .frame(maxWidth: .infinity)
                .screenMargins()
                .padding(.vertical, Spacing.small)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.appBackground)
            .safeAreaBar(edge: .bottom) { attachBar }
            // Nothing can change while the post and its photos are being sent.
            .disabled(isWorking)
            .navigationTitle("New Post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges {
                            // Put the keyboard away first, or on iPad it covers the confirmation.
                            isTextFocused = false
                            isConfirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("composer.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isWorking {
                        // Photos can take a few seconds to upload.
                        ProgressView()
                            .accessibilityLabel("Posting")
                    } else {
                        Button("Post", action: post)
                            .fontWeight(.semibold)
                            .disabled(!draft.isValid || photoLoads > 0)
                            .accessibilityIdentifier("composer.post")
                    }
                }
            }
            .confirmationDialog("Discard post?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard Post", role: .destructive) { dismiss() }
                Button("Keep Editing", role: .cancel) {}
            }
            .alert(Text("Couldn't publish your post"), isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                if isSuspended {
                    Text("Your account is suspended, so you can't post or comment.")
                } else if isGroupGone {
                    Text("This group was deleted. Choose another one.")
                } else {
                    Text("Check your internet connection and try again.")
                }
            }
            .alert(Text("Couldn't add a photo"), isPresented: $didFailToAddPhoto) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("If it is in iCloud, check your internet connection and try again.")
            }
        }
        // A swipe down must not lose the text.
        .interactiveDismissDisabled(hasChanges || isWorking)
        .task {
            if !workoutStore.hasLoaded { await workoutStore.load() }
            // The last session is attached once, so removing it with the X sticks.
            if !didAttachLastWorkout {
                didAttachLastWorkout = true
                draft.attachment = lastWorkout
            }
            if draft.groupID == nil { draft.groupID = store.joinedGroups.first?.id }
        }
        .onChange(of: photoItems) {
            Task { await loadPhotos() }
        }
    }

    // MARK: Pieces

    private var composer: some View {
        HStack(alignment: .top, spacing: Spacing.cardGap) {
            AvatarCircle()
            VStack(alignment: .trailing, spacing: Spacing.xSmall) {
                TextField("What's on your mind?", text: $draft.text, axis: .vertical)
                    .lineLimit(3...10)
                    .font(.haraka.body)
                    .focused($isTextFocused)
                    .accessibilityIdentifier("composer.text")
                if draft.text.count > PostDraft.maxLength - 50 {
                    Text("\(draft.text.count)/\(PostDraft.maxLength)")
                        .font(.haraka.caption)
                        .foregroundStyle(draft.text.count > PostDraft.maxLength ? Color.alert : Color.textSecondary)
                }
            }
        }
    }

    /// How tall the picked photos are.
    private static let previewHeight: CGFloat = 180

    /// The picked photos as the post will show them: whole, each in its own shape, in a row.
    @ViewBuilder
    private var photos: some View {
        if draft.photos.isEmpty && photoLoads == 0 {
            photoPicker {
                Label("Add photo", symbol: .photo)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 90)
                    .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
            }
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.small) {
                    ForEach(Array(draft.photos.enumerated()), id: \.offset) { index, data in
                        if let image = UIImage(data: data) { preview(image, at: index) }
                    }
                    if photoLoads > 0 {
                        // A photo from iCloud can take a few seconds.
                        ProgressView()
                            .frame(width: 90)
                            .accessibilityLabel("Adding photo")
                    } else if draft.photos.count < Self.maxPhotos {
                        photoPicker {
                            Image(symbol: .photo)
                                .font(.haraka.headline)
                                .foregroundStyle(.textSecondary)
                                .frame(width: 90, height: Self.previewHeight)
                                .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                                .accessibilityLabel("Add photo")
                        }
                    }
                }
                .frame(height: Self.previewHeight)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func photoPicker(@ViewBuilder label: () -> some View) -> some View {
        PhotosPicker(
            selection: $photoItems, maxSelectionCount: Self.maxPhotos - draft.photos.count, matching: .images, label: label
        )
        .accessibilityIdentifier("composer.addPhoto")
    }

    private func preview(_ image: UIImage, at index: Int) -> some View {
        Image(uiImage: image)
            .resizable()
            .postPhotoTile(shape: image.size.width / image.size.height)
            .overlay(alignment: .topTrailing) {
                Button {
                    draft.photos.remove(at: index)
                } label: {
                    Image(symbol: .close)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(.black.opacity(0.6), in: .circle)
                        .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Remove photo")
            }
    }

    private var audience: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            Picker("Who can see this?", selection: $draft.audience) {
                ForEach(PostAudience.allCases) { audience in
                    Text(audience.title).tag(audience)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("composer.audience")

            if draft.audience == .group {
                if store.joinedGroups.isEmpty {
                    Text("Join a group first.")
                        .font(.haraka.subheadline)
                        .foregroundStyle(.textSecondary)
                } else {
                    Picker("Group", selection: $draft.groupID) {
                        ForEach(store.joinedGroups) { group in
                            Text(verbatim: group.name).tag(Optional(group.id))
                        }
                    }
                    .accessibilityIdentifier("composer.group")
                }
            }
        }
    }

    /// Photo and workout shortcuts above the keyboard.
    private var attachBar: some View {
        HStack(spacing: Spacing.cardGap) {
            Button {
                draft.attachment = lastWorkout
            } label: {
                Label("Add last workout", symbol: .train)
                    .labelStyle(.titleAndIcon)
                    .font(.haraka.pill)
                    .foregroundStyle(.textPrimary)
                    .padding(.horizontal, Spacing.cardPadding)
                    .frame(minHeight: Size.minTouchTarget)
                    .background(.border, in: .capsule)
            }
            .disabled(lastWorkout == nil || draft.attachment != nil)
            .accessibilityIdentifier("composer.attachWorkout")

            Spacer(minLength: 0)
        }
        .frame(maxWidth: Size.controlMaxWidth)
        .screenMargins()
        .padding(.vertical, Spacing.small)
        .frame(maxWidth: .infinity)
        .background(.appBackground)
    }

    // MARK: Actions

    private func post() {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await store.publish(draft)
                dismiss()
            } catch {
                isSuspended = error as? CommunityError == .suspended
                isGroupGone = error as? CommunityError == .notFound
                if isGroupGone {
                    await store.load()
                    draft.groupID = store.joinedGroups.first?.id
                }
                didFail = true
            }
        }
    }

    /// The longest side of an uploaded photo, in pixels: sharp on an iPad and still quick to send.
    private static let maxPhotoSide: CGFloat = 1_600

    /// Adds the picked photos, shrunk so they upload quickly. Saving them again as JPEG also leaves
    /// out where and when they were taken.
    private func loadPhotos() async {
        let items = photoItems
        guard !items.isEmpty else { return }
        photoLoads += 1
        defer { photoLoads -= 1 }
        photoItems = []
        for item in items where draft.photos.count < Self.maxPhotos {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                didFailToAddPhoto = true
                continue
            }
            // A photo that is already small keeps its size.
            let scale = min(1, Self.maxPhotoSide / max(image.size.width, image.size.height, 1))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            guard let small = await image.byPreparingThumbnail(ofSize: size),
                  let jpeg = small.jpegData(compressionQuality: 0.75) else {
                didFailToAddPhoto = true
                continue
            }
            draft.photos.append(jpeg)
        }
    }
}
