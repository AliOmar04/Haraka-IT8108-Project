import PhotosUI
import SwiftUI

/// Screen 11.3 Create Post · Feature F11 · Owner: Khalid.
///
/// A full-screen composer shown as a sheet: text, the member's last workout attached automatically,
/// photos, an audience (Everyone, Friends, Group) and a privacy notice.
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

                    Text("Who can see this?")
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textSecondary)
                        .padding(.top, Spacing.small)
                    audience

                    notice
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
                TextField("Share your progress or say something positive…", text: $draft.text, axis: .vertical)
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

    private var photos: some View {
        HStack(spacing: Spacing.cardGap) {
            ForEach(Array(draft.photos.enumerated()), id: \.offset) { index, data in
                if let image = UIImage(data: data) {
                    // Equal squares, so the row looks the same with one photo or four.
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                // The cropped part would still catch taps meant for the rows above.
                                .allowsHitTesting(false)
                        }
                        .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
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
            }
            if photoLoads > 0 {
                // A photo from iCloud can take a few seconds.
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 90)
                    .accessibilityLabel("Adding photo")
            } else if draft.photos.count < Self.maxPhotos {
                PhotosPicker(
                    selection: $photoItems, maxSelectionCount: Self.maxPhotos - draft.photos.count, matching: .images
                ) {
                    addPhotoTile
                }
                .accessibilityIdentifier("composer.addPhoto")
            }
        }
    }

    /// The "Add photo" tile: wide while there are no photos, a square beside them afterwards.
    @ViewBuilder
    private var addPhotoTile: some View {
        if draft.photos.isEmpty {
            Label("Add photo", symbol: .photo)
                .font(.haraka.subheadline)
                .foregroundStyle(.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 90)
                .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
        } else {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    Image(symbol: .photo)
                        .font(.haraka.headline)
                        .foregroundStyle(.textSecondary)
                }
                .background(.border, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .accessibilityLabel("Add photo")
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
                    Text("Join a group to post in it.")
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

    private var notice: some View {
        Label {
            Text("Photos are stored online, and anyone with a photo's link can open it. Posts follow community guidelines.")
                .font(.haraka.subheadline)
                .foregroundStyle(.textPrimary)
        } icon: {
            Image(symbol: .guidelines)
                .foregroundStyle(.textPrimary)
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.amberTint, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(.amberBase, lineWidth: 1.5)
        }
        .accessibilityElement(children: .combine)
    }

    /// Photo and workout shortcuts above the keyboard.
    private var attachBar: some View {
        HStack(spacing: Spacing.cardGap) {
            Button {
                draft.attachment = lastWorkout
            } label: {
                Label("Attach last workout", symbol: .train)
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
