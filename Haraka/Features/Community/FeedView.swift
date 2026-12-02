import SwiftUI

/// Screen 11.1 Community Feed · Feature F11 · Owner: Khalid.
///
/// The Feed section of the Community tab: story and workout posts with like, comment and share,
/// a "Groups you might like" card, and a "+" that opens the composer (Screen 11.3).
/// It is shown inside `CommunityRootView`'s scroll view.
struct FeedView: View {
    @Environment(CommunityStore.self) private var store
    @Environment(WorkoutStore.self) private var workoutStore

    /// Switches the Community control to Groups, for the suggestions card.
    let showGroups: () -> Void

    @State private var isComposing = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.cardGap) {
            if !store.hasLoaded {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.top, Spacing.cardGap * 3)
            } else if store.didFailToLoad {
                ContentUnavailableView {
                    Label("Couldn't load the feed", symbol: .community)
                } actions: {
                    Button("Try Again") {
                        Task { await store.load() }
                    }
                }
            } else {
                content
            }
        }
        .task {
            if !store.hasLoaded { await store.load() }
            if !workoutStore.hasLoaded { await workoutStore.load() }
            await store.publishSharedWorkouts(workoutStore.history)
        }
        // A workout saved with "Share to Community feed" gets its post.
        .onChange(of: workoutStore.history) {
            guard workoutStore.hasLoaded else { return }
            Task { await store.publishSharedWorkouts(workoutStore.history) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isComposing = true
                } label: {
                    Label("New post", symbol: .edit)
                }
                .accessibilityIdentifier("feed.newPost")
            }
        }
        .sheet(isPresented: $isComposing) {
            CreatePostView()
        }
    }

    @ViewBuilder
    private var content: some View {
        let posts = store.feed
        if posts.isEmpty {
            ContentUnavailableView {
                Label("No posts yet", symbol: .community)
            } description: {
                Text("Share a workout or say something positive to get things started.")
            }
        }
        MasonryGrid {
            ForEach(posts) { PostCard(post: $0) }
            suggestionCard
        }
    }

    @ViewBuilder
    private var suggestionCard: some View {
        let groups = store.suggestedGroups
        if !groups.isEmpty {
            Button(action: showGroups) {
                HarakaCard {
                    HStack(spacing: Spacing.cardGap) {
                        Image(symbol: .community)
                            .font(.title3)
                            .foregroundStyle(.textLink)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Groups you might like")
                                .font(.haraka.headline)
                                .foregroundStyle(.textPrimary)
                            Text(verbatim: groups.prefix(2).map(\.name).joined(separator: " · "))
                                .font(.haraka.subheadline)
                                .foregroundStyle(.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(symbol: .disclosure)
                            .font(.haraka.subheadline)
                            .foregroundStyle(.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("feed.suggestions")
        }
    }
}
