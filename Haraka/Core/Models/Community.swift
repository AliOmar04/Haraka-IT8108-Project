import Foundation

// Community models (Feature 11 · Community Groups & Progress Feed). Plain value types, `Codable`
// so they can be stored in Firestore later without changes.

/// Who can see a post (Screen 11.3 "Who can see this?").
enum PostAudience: String, CaseIterable, Identifiable, Hashable, Sendable, Codable {
    case everyone
    case friends
    case group

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .everyone: "Everyone"
        case .friends: "Friends"
        case .group: "Group"
        }
    }
}

/// A workout summary attached to a post: shared by hand or generated when a workout is saved.
struct WorkoutAttachment: Hashable, Sendable, Codable {
    var name: String
    var kind: WorkoutKind
    var minutes: Int
    var calories: Int
    /// "Bench 40 kg" when the workout set a personal record.
    var personalRecord: String?
}

/// A post in the feed. Story posts hold text and photos; achievement posts are built from a workout.
struct CommunityPost: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var authorID: String
    var authorName: String
    var groupID: String?
    var groupName: String?
    var createdAt: Date
    var text: String
    var attachment: WorkoutAttachment?
    /// Photos kept inside the post: with sample data, and in posts saved before photos went online.
    var photos: [Data] = []
    /// Where the post's photos are online (Cloudinary). `nil` in posts saved before that.
    var photoURLs: [URL]?
    var likeCount: Int
    var isLikedByMember = false
    var comments: [PostComment] = []
    var audience: PostAudience = .everyone
    /// Number of comments the post had before the member opened it (sample data).
    var baseCommentCount = 0

    var commentCount: Int { baseCommentCount + comments.count }

    /// Every photo to show, wherever it is kept.
    var allPhotos: [PostPhoto] {
        photos.map(PostPhoto.stored) + (photoURLs ?? []).map(PostPhoto.online)
    }

    /// This post with the likes and comments that an earlier copy of it already has.
    func keepingReactions(of saved: CommunityPost) -> CommunityPost {
        var post = self
        post.likeCount = saved.likeCount
        post.comments = saved.comments
        return post
    }

    /// An automatically built post: a workout or a personal record, with no text of the member's.
    var isAchievement: Bool { attachment != nil && text.isEmpty }
}

/// One photo of a post.
enum PostPhoto: Hashable, Sendable {
    /// Inside the post itself.
    case stored(Data)
    /// At an address (Cloudinary).
    case online(URL)
}

struct PostComment: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var authorName: String
    var text: String
    var createdAt: Date
}

/// The composer's fields before the post exists (Screen 11.3).
struct PostDraft: Equatable, Sendable {
    /// The post's id. It stays the same when posting is tried again, so a slow first try that
    /// still arrives later can't leave the post in the feed twice.
    let id = UUID().uuidString
    var text = ""
    var attachment: WorkoutAttachment?
    var photos: [Data] = []
    /// Everyone, because the app has no friend list yet: nobody else would see a "Friends" post.
    var audience: PostAudience = .everyone
    var groupID: CommunityGroup.ID?

    static let maxLength = 500

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// A post needs something to say or show, and a group when it is meant for one.
    var isValid: Bool {
        let hasContent = !trimmedText.isEmpty || attachment != nil || !photos.isEmpty
        let hasGroup = audience != .group || groupID != nil
        return hasContent && hasGroup && text.count <= Self.maxLength
    }
}

enum GroupEventDifficulty: String, Hashable, Sendable, Codable {
    case easy
    case moderate
    case hard

    var title: LocalizedStringResource {
        switch self {
        case .easy: "Easy"
        case .moderate: "Moderate"
        case .hard: "Hard"
        }
    }
}

/// An upcoming event of a group, such as a Saturday run. Joining one adds it to the member's plans.
struct GroupEvent: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var title: String
    var startDate: Date
    var difficulty: GroupEventDifficulty
    var goingCount: Int
    var isMemberGoing = false
}

struct GroupMember: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var isHost = false
}

/// A community group: a public or private space for people with shared interests or places.
struct CommunityGroup: Identifiable, Hashable, Sendable, Codable {
    let id: String
    var name: String
    var isPublic: Bool
    var memberCount: Int
    var location: String
    var about: String
    var rules: [String]
    var isJoined: Bool
    var events: [GroupEvent]
    /// A few of the members, enough for the Members tab.
    var members: [GroupMember]

    /// Joining or leaving moves the member count with the member.
    mutating func setJoined(_ joined: Bool) {
        guard joined != isJoined else { return }
        isJoined = joined
        memberCount += joined ? 1 : -1
    }
}

/// A post or group someone reported. Admin Moderation (Feature 15) reads these.
struct CommunityReport: Identifiable, Hashable, Sendable, Codable {
    enum Target: Hashable, Sendable, Codable {
        case post(CommunityPost.ID)
        case group(CommunityGroup.ID)
    }

    let id: String
    var target: Target
    var reason: String
    var createdAt: Date
}
