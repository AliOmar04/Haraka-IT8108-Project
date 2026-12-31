import SwiftUI
import UIKit

/// One post in the feed (Screen 11.1): author, text, photo or workout card, and the like, comment
/// and share actions. The "…" menu reports the post to Admin moderation (or deletes the member's own).
struct PostCard: View {
    @Environment(CommunityStore.self) private var store
    let post: CommunityPost

    @State private var isShowingComments = false
    @State private var isConfirmingReport = false
    @State private var isConfirmingDelete = false
    @State private var isEditing = false
    @State private var errorMessage: LocalizedStringResource?
    /// Someone else deleted the post. It leaves the feed once the member has read why.
    @State private var isGone = false

    var body: some View {
        HarakaCard {
            VStack(alignment: .leading, spacing: Spacing.cardGap) {
                header

                if !post.text.isEmpty {
                    PostBodyText(text: post.text, postID: post.id)
                }

                media

                if let attachment = post.attachment {
                    attachmentView(attachment)
                }

                actions
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("post.card.\(post.id)")
        .sheet(isPresented: $isShowingComments) {
            CommentsSheet(postID: post.id)
        }
        .sheet(isPresented: $isEditing) {
            EditPostView(post: post)
        }
        .confirmationDialog("Why are you reporting this post?", isPresented: $isConfirmingReport, titleVisibility: .visible) {
            ForEach(ReportReasons.all, id: \.self) { reason in
                Button(reason) {
                    run { try await store.report(post, reason: reason) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It is sent to our moderators and hidden from your feed.")
        }
        .confirmationDialog("Delete this post?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Post", role: .destructive) {
                run { try await store.delete(post) }
            }
            Button("Keep", role: .cancel) {}
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {
                if isGone { store.forgetPost(post.id) }
            }
        } message: {
            if let errorMessage { Text(errorMessage) }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: Spacing.cardGap) {
            AvatarCircle()

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: post.authorName)
                    .font(.haraka.headline)
                    .foregroundStyle(.textPrimary)
                Text(verbatim: subtitle)
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            menu
        }
    }

    /// "Morning Runners · 2 h", or "Completed Upper Body A · 1 h" for a workout post.
    private var subtitle: String {
        let age = CommunityFormat.age(of: post.createdAt, now: store.now)
        let context: String
        if post.isAchievement, let attachment = post.attachment {
            context = String(localized: "Completed \(attachment.name)")
        } else if let group = post.groupID.flatMap({ store.group(id: $0)?.name }) ?? post.groupName {
            context = group
        } else {
            context = String(localized: post.audience.title)
        }
        let edited = post.editedAt == nil ? "" : " · " + String(localized: "Edited")
        return "\(context) · \(age)\(edited)"
    }

    private var menu: some View {
        Menu {
            if store.isOwnPost(post) {
                Button {
                    isEditing = true
                } label: {
                    Label("Edit", symbol: .edit)
                }
                .accessibilityIdentifier("post.edit.\(post.id)")
                Button(role: .destructive) {
                    isConfirmingDelete = true
                } label: {
                    Label("Delete", symbol: .delete)
                }
                .accessibilityIdentifier("post.delete.\(post.id)")
            } else {
                Button(role: .destructive) {
                    isConfirmingReport = true
                } label: {
                    Label("Report", symbol: .reports)
                }
                .accessibilityIdentifier("post.report.\(post.id)")
            }
        } label: {
            Image(symbol: .more)
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)
                .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                .contentShape(.rect)
        }
        .accessibilityLabel("More options")
        .accessibilityIdentifier("post.menu.\(post.id)")
    }

    // MARK: Media and workout

    @ViewBuilder
    private var media: some View {
        if !post.allPhotos.isEmpty {
            PostPhotos(photos: post.allPhotos, author: post.authorName)
        }
    }

    private func attachmentView(_ attachment: WorkoutAttachment) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if let record = attachment.personalRecord {
                Label("New PR: \(record)", symbol: .record)
                    .font(.haraka.subheadline.weight(.semibold))
                    .foregroundStyle(.textPrimary)
                    .padding(.horizontal, Spacing.cardGap)
                    .frame(minHeight: Size.pillHeight)
                    .background(.border, in: .capsule)
            }
            if !post.isAchievement || attachment.personalRecord == nil {
                WorkoutAttachmentCard(attachment: attachment)
            }
        }
    }

    // MARK: Actions

    private var actions: some View {
        // Stacked at accessibility text sizes, where three in a row cut "Share" to "S".
        AccessibleRow(spacing: Spacing.cardGap) {
            Button {
                run { try await store.toggleLike(post) }
            } label: {
                Label {
                    Text(post.likeCount.formatted())
                        .contentTransition(.numericText())
                } icon: {
                    Image(symbol: .like)
                        .symbolVariant(post.isLikedByMember ? .fill : .none)
                        // The outline blurs into the filled heart (a morph, not a swap), then it pops once.
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: post.isLikedByMember)
                }
                .harakaAnimation(Motion.quick, value: post.likeCount)
                .foregroundStyle(post.isLikedByMember ? Color.textLink : Color.textSecondary)
                .frame(minHeight: Size.minTouchTarget)
                .contentShape(.rect)
            }
            // A soft tap when you like a post (not when you unlike it).
            .sensoryFeedback(.impact(flexibility: .soft), trigger: post.isLikedByMember) { _, liked in liked }
            .accessibilityLabel(post.isLikedByMember ? Text("Unlike") : Text("Like"))
            .accessibilityValue(Text(verbatim: post.likeCount.formatted()))
            .accessibilityAddTraits(post.isLikedByMember ? .isSelected : [])
            .accessibilityIdentifier("post.like.\(post.id)")

            Button {
                isShowingComments = true
            } label: {
                Label {
                    Text(verbatim: post.commentCount.formatted())
                } icon: {
                    Image(symbol: .comment)
                }
                .foregroundStyle(Color.textSecondary)
                    .frame(minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Comments")
            .accessibilityValue(Text(verbatim: post.commentCount.formatted()))
            .accessibilityIdentifier("post.comment.\(post.id)")

            ShareLink(item: CommunityFormat.shareText(post)) {
                Label("Share", symbol: .share)
                    .foregroundStyle(Color.textSecondary)
                    .frame(minHeight: Size.minTouchTarget)
                    .contentShape(.rect)
            }
            .accessibilityIdentifier("post.share.\(post.id)")

            Spacer(minLength: 0)
        }
        .buttonStyle(.plain)
        .font(.haraka.subheadline)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch CommunityError.notFound {
                isGone = true
                errorMessage = "This post was deleted."
            } catch {
                errorMessage = "Please try again."
            }
        }
    }
}

/// A workout summary: name and kind, with minutes, calories and any personal record.
struct WorkoutAttachmentCard: View {
    let attachment: WorkoutAttachment
    /// Shows the "X" that removes the card from a draft.
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.cardGap) {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Label {
                    Text(verbatim: attachment.name)
                } icon: {
                    Image(symbol: attachment.kind.symbol)
                }
                .font(.haraka.headline)
                .foregroundStyle(.textPrimary)

                Text(verbatim: CommunityFormat.workoutDetails(attachment))
                    .font(.haraka.subheadline)
                    .foregroundStyle(.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if let onRemove {
                Button(action: onRemove) {
                    Image(symbol: .close)
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textPrimary)
                        .frame(width: Size.minTouchTarget, height: Size.minTouchTarget)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Remove workout")
                .accessibilityIdentifier("composer.removeWorkout")
            }
        }
        .padding(Spacing.cardPadding)
        .background(.appBackground, in: .rect(cornerRadius: Radius.small, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(.border)
        }
    }
}

/// The comments on a post, with a field to add one.
struct CommentsSheet: View {
    @Environment(CommunityStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let postID: CommunityPost.ID

    @State private var text = ""
    /// The id of the comment being written. It changes only once the comment is sent.
    @State private var commentID = UUID().uuidString
    @State private var isSending = false
    @State private var didFail = false
    @State private var isSuspended = false
    @State private var isPostGone = false
    @State private var isConfirmingDiscard = false

    private var post: CommunityPost? { store.post(id: postID) }

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isTooLong: Bool { text.count > PostComment.maxLength }

    private var canSend: Bool { hasText && !isTooLong && !isSending }

    var body: some View {
        NavigationStack {
            Group {
                if let post, !post.comments.isEmpty || post.baseCommentCount > 0 {
                    List {
                        if post.baseCommentCount > 0 {
                            Text("\(post.baseCommentCount) earlier comments")
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        ForEach(post.comments) { comment in
                            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                                Text(verbatim: comment.authorName)
                                    .font(.haraka.headline)
                                Text(verbatim: comment.text)
                                    .font(.haraka.body)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                } else {
                    ContentUnavailable()
                }
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        if hasText { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(isSending)
                    .accessibilityIdentifier("comments.done")
                    .confirmationDialog("Discard your comment?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Comment", role: .destructive) { dismiss() }
                        Button("Keep Writing", role: .cancel) {}
                    }
                }
            }
            .safeAreaBar(edge: .bottom) {
                VStack(alignment: .trailing, spacing: Spacing.xSmall) {
                    if isTooLong {
                        Text("\(text.count)/\(PostComment.maxLength)")
                            .font(.haraka.caption)
                            .foregroundStyle(.alert)
                    }
                    HStack(spacing: Spacing.small) {
                        TextField("Add a comment", text: $text, axis: .vertical)
                            .lineLimit(1...3)
                            .textFieldStyle(.roundedBorder)
                            .disabled(isSending)
                            .accessibilityIdentifier("comments.field")
                        if isSending {
                            ProgressView()
                                .accessibilityLabel("Sending")
                        } else {
                            Button("Send", action: send)
                                .disabled(!canSend)
                                .accessibilityIdentifier("comments.send")
                        }
                    }
                }
                .padding(.horizontal, Spacing.screenMargin)
                .padding(.vertical, Spacing.small)
                .background(.appBackground)
            }
            .alert(Text("Couldn't send your comment"), isPresented: $didFail) {
                Button("OK", role: .cancel) {}
            } message: {
                if isSuspended {
                    Text("Your account is suspended, so you can't post or comment.")
                } else if isPostGone {
                    Text("This post was deleted.")
                } else {
                    Text("Check your internet connection and try again.")
                }
            }
        }
        .presentationDetents([.medium, .large])
        // A swipe down must not lose the text.
        .interactiveDismissDisabled(hasText || isSending)
    }

    /// The text stays in the field until the comment is saved.
    private func send() {
        guard let post, canSend else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await store.addComment(text, id: commentID, to: post)
                text = ""
                commentID = UUID().uuidString
            } catch {
                isSuspended = error as? CommunityError == .suspended
                isPostGone = error as? CommunityError == .notFound
                didFail = true
            }
        }
    }
}

private struct ContentUnavailable: View {
    var body: some View {
        ContentUnavailableView {
            Label("No comments yet", symbol: .comment)
        } description: {
            Text("Be the first to encourage them.")
        }
    }
}

/// The photos of a post, filling the card width like the feeds of other apps: one photo in a 4:3
/// frame, two or more in a grid of two columns of squares (an odd last photo spans both, in 2:1).
/// The shape stays the same at any card width, so on an iPad the photos grow with their card
/// instead of being stretched or left small. Each photo is cropped to fill its frame.
struct PostPhotos: View {
    let photos: [PostPhoto]
    let author: String

    var body: some View {
        Grid(horizontalSpacing: Spacing.small, verticalSpacing: Spacing.small) {
            ForEach(Array(stride(from: 0, to: photos.count, by: 2)), id: \.self) { start in
                GridRow {
                    if start + 1 < photos.count {
                        photo(photos[start], ratio: 1)
                        photo(photos[start + 1], ratio: 1)
                    } else if photos.count == 1 {
                        photo(photos[start], ratio: 4 / 3)
                    } else {
                        photo(photos[start], ratio: 2).gridCellColumns(2)
                    }
                }
            }
        }
        // A single photo is the only cell, so it takes the whole width.
        .frame(maxWidth: .infinity)
    }

    private func photo(_ photo: PostPhoto, ratio: CGFloat) -> some View {
        // The clear colour sets the frame's shape; the picture fills it and is cropped, so a tall or
        // wide photo can't change the size of the card, and the card doesn't jump when it loads.
        // Cropping only hides the rest of the picture, which would still catch taps meant for the
        // controls above the card, so the pictures don't take taps.
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                switch photo {
                case .stored(let data):
                    if let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .allowsHitTesting(false)
                            .accessibilityLabel("Photo from \(author)")
                    }
                case .online(let url):
                    OnlinePhoto(url: url, author: author)
                }
            }
            .clipShape(.rect(cornerRadius: Radius.small, style: .continuous))
    }
}

/// A photo loaded from its address, with a spinner while it loads and "Try Again" if it can't.
private struct OnlinePhoto: View {
    let url: URL
    let author: String

    /// Scrolling fast can cancel a download, so a failed one is tried again a couple of times.
    private static let maxAttempts = 3
    @State private var attempt = 1

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
                    .resizable()
                    .scaledToFill()
                    .allowsHitTesting(false)
                    .accessibilityLabel("Photo from \(author)")
            case .failure:
                placeholder {
                    Button("Try Again") { attempt += 1 }
                        .font(.haraka.subheadline.weight(.semibold))
                        .foregroundStyle(.textLink)
                        .frame(minHeight: Size.minTouchTarget)
                }
                .task {
                    guard attempt < Self.maxAttempts else { return }
                    try? await Task.sleep(for: .seconds(1))
                    if !Task.isCancelled { attempt += 1 }
                }
            default:
                placeholder { ProgressView() }
            }
        }
        // A new identity makes AsyncImage load again.
        .id(attempt)
    }

    private func placeholder(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Color.border
            content()
        }
    }
}

/// The words of a post. A long post shows its first lines with "Read more", so one post
/// can't fill the whole feed; tapping it shows the rest, and "Show less" folds it again.
struct PostBodyText: View {
    let text: String
    let postID: String

    /// Lines shown before "Read more".
    static let collapsedLines = 6

    @State private var isExpanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0

    /// True when the text needs more room than the collapsed lines give it.
    private var isTruncated: Bool { fullHeight > shownHeight + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(verbatim: text)
                .font(.haraka.body)
                .foregroundStyle(.textPrimary)
                .lineLimit(isExpanded ? nil : Self.collapsedLines)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
                .background {
                    // The same text with no line limit, only to measure how tall it would be.
                    Text(verbatim: text)
                        .font(.haraka.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                        .accessibilityHidden(true)
                }

            if isTruncated || isExpanded {
                Group {
                    if isExpanded {
                        Button("Show less") { isExpanded = false }
                    } else {
                        Button("Read more") { isExpanded = true }
                    }
                }
                .font(.haraka.subheadline.weight(.semibold))
                .foregroundStyle(.textLink)
                .accessibilityIdentifier("post.readMore.\(postID)")
            }
        }
    }
}
