import UIKit

/// In-memory community service with sample data based on the mockups (Screens 11.1–11.3).
/// Changes are kept until the app quits.
final class MockCommunityService: CommunityService {

    let memberID: String
    let memberName: String

    private var storedPosts: [CommunityPost]
    private var storedGroups: [CommunityGroup]
    private(set) var reports: [CommunityReport] = []
    private let now: () -> Date

    /// - Parameter showsPhotoPosts: fills the feed with large photos, to test how it copes.
    init(now: @escaping () -> Date = { .now }, calendar: Calendar = .current, showsPhotoPosts: Bool = false) {
        self.now = now
        let user = MockSessionService.sampleUser(for: .member)
        memberID = user.id
        memberName = user.name
        storedPosts = SampleCommunity.posts(around: now()) + (showsPhotoPosts ? SampleCommunity.photoPosts(around: now()) : [])
        storedGroups = SampleCommunity.groups(around: now(), calendar: calendar)
    }

    func posts() async throws -> [CommunityPost] { storedPosts }

    func groups() async throws -> [CommunityGroup] { storedGroups }

    func publish(_ draft: PostDraft) async throws -> CommunityPost {
        guard draft.isValid else { throw CommunityError.invalidDraft }

        let group = draft.audience == .group ? storedGroups.first { $0.id == draft.groupID } : nil
        if draft.audience == .group, group == nil { throw CommunityError.notFound }

        let post = CommunityPost(
            id: draft.id,
            authorID: memberID,
            authorName: memberName,
            groupID: group?.id,
            groupName: group?.name,
            createdAt: now(),
            text: draft.trimmedText,
            attachment: draft.attachment,
            photos: draft.photos,
            likeCount: 0,
            audience: draft.audience
        )
        storedPosts.removeAll { $0.id == post.id }
        storedPosts.insert(post, at: 0)
        return post
    }

    func publish(_ post: CommunityPost) async throws -> CommunityPost {
        if let existing = storedPosts.first(where: { $0.id == post.id }) { return existing }
        storedPosts.insert(post, at: 0)
        return post
    }

    func editText(_ text: String, postID: CommunityPost.ID) async throws -> CommunityPost {
        guard let post = storedPosts.first(where: { $0.id == postID }), post.authorID == memberID else {
            throw CommunityError.notFound
        }
        guard post.canChangeText(to: text) else { throw CommunityError.invalidDraft }
        return try updatePost(postID) { post in
            post.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            post.editedAt = now()
        }
    }

    func delete(postID: CommunityPost.ID) async throws {
        guard let index = storedPosts.firstIndex(where: { $0.id == postID }) else {
            throw CommunityError.notFound
        }
        storedPosts.remove(at: index)
    }

    func setLiked(_ liked: Bool, postID: CommunityPost.ID) async throws -> CommunityPost {
        try updatePost(postID) { post in
            guard post.isLikedByMember != liked else { return }
            post.isLikedByMember = liked
            post.likeCount += liked ? 1 : -1
        }
    }

    func addComment(_ text: String, id: PostComment.ID, to postID: CommunityPost.ID) async throws -> CommunityPost {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CommunityError.emptyComment }
        guard trimmed.count <= PostComment.maxLength else { throw CommunityError.commentTooLong }

        return try updatePost(postID) { post in
            guard !post.comments.contains(where: { $0.id == id }) else { return }
            post.comments.append(PostComment(id: id, authorName: memberName, text: trimmed, createdAt: now()))
        }
    }

    func createGroup(_ draft: GroupDraft) async throws -> CommunityGroup {
        guard draft.isValid else { throw CommunityError.invalidDraft }
        let host = GroupMember(id: memberID, name: memberName)
        let group = draft.makeGroup(host: host, rules: SampleCommunity.defaultRules)
        storedGroups.removeAll { $0.id == group.id }
        storedGroups.append(group)
        return group
    }

    func deleteGroup(_ groupID: CommunityGroup.ID) async throws {
        guard let group = storedGroups.first(where: { $0.id == groupID }), group.isHosted(by: memberID) else {
            throw CommunityError.notFound
        }
        storedGroups.removeAll { $0.id == groupID }
    }

    func setJoined(_ joined: Bool, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        try updateGroup(groupID) { group in
            guard !group.isHosted(by: memberID) else { return }
            group.setJoined(joined)
            // The Members tab follows the member in and out.
            group.members.removeAll { $0.id == memberID }
            if joined { group.members.append(GroupMember(id: memberID, name: memberName)) }
            // Leaving a group also drops the member's places in its events.
            if !joined {
                for index in group.events.indices where group.events[index].isMemberGoing {
                    group.events[index].isMemberGoing = false
                    group.events[index].goingCount -= 1
                }
            }
        }
    }

    func setGoing(_ going: Bool, eventID: GroupEvent.ID, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        try updateGroup(groupID) { group in
            // Only members can join a group's events.
            guard group.isJoined, let index = group.events.firstIndex(where: { $0.id == eventID }),
                  group.events[index].isMemberGoing != going else { return }
            group.events[index].isMemberGoing = going
            group.events[index].goingCount += going ? 1 : -1
        }
    }

    func report(_ target: CommunityReport.Target, reason: String) async throws {
        switch target {
        case .post(let id):
            guard storedPosts.contains(where: { $0.id == id }) else { throw CommunityError.notFound }
        case .group(let id):
            guard storedGroups.contains(where: { $0.id == id }) else { throw CommunityError.notFound }
        }
        reports.append(CommunityReport(id: UUID().uuidString, target: target, reason: reason, createdAt: now()))
    }

    func reportedPostIDs() async throws -> Set<CommunityPost.ID> {
        Set(reports.compactMap { report in
            if case .post(let id) = report.target { id } else { nil }
        })
    }

    private func updatePost(_ id: CommunityPost.ID, _ change: (inout CommunityPost) -> Void) throws -> CommunityPost {
        guard let index = storedPosts.firstIndex(where: { $0.id == id }) else { throw CommunityError.notFound }
        change(&storedPosts[index])
        return storedPosts[index]
    }

    private func updateGroup(_ id: CommunityGroup.ID, _ change: (inout CommunityGroup) -> Void) throws -> CommunityGroup {
        guard let index = storedGroups.firstIndex(where: { $0.id == id }) else { throw CommunityError.notFound }
        change(&storedGroups[index])
        return storedGroups[index]
    }
}

/// Sample posts and groups, for the demo and previews.
enum SampleCommunity {
    /// A full feed of large photos: a tall one, one that can't be read, then posts with four
    /// photos of different shapes.
    static func photoPosts(around now: Date) -> [CommunityPost] {
        let sizes = [CGSize(width: 740, height: 1_600), CGSize(width: 1_600, height: 1_200),
                     CGSize(width: 1_600, height: 700), CGSize(width: 1_200, height: 1_600)]
        let photos = sizes.map { testPhoto(size: $0) }
        return (0..<100).map { index in
            CommunityPost(
                id: "photo-\(index)", authorID: "sample-photographer", authorName: "Noor A.",
                createdAt: now.addingTimeInterval(-Double(index)), text: "Photo post \(index + 1)",
                photos: index == 0 ? [photos[0]] : index == 1 ? [Data([0])] : photos, likeCount: 0, audience: .everyone
            )
        }
    }

    /// A picture with a thick edge and a cross, so it is easy to see whether any of it is cut off.
    private static func testPhoto(size: CGSize) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.75) { context in
            let area = CGRect(origin: .zero, size: size)
            UIColor.systemTeal.setFill()
            context.fill(area)
            let lines = UIBezierPath(rect: area.insetBy(dx: 20, dy: 20))
            lines.move(to: .zero)
            lines.addLine(to: CGPoint(x: size.width, y: size.height))
            lines.move(to: CGPoint(x: size.width, y: 0))
            lines.addLine(to: CGPoint(x: 0, y: size.height))
            lines.lineWidth = 40
            UIColor.white.setStroke()
            lines.stroke()
        }
    }


    static let morningRunnersID = "morning-runners"

    /// The rules every group starts with.
    static let defaultRules = [
        "Be kind",
        "No diet pills promotion",
        "Respect privacy",
    ]

    /// Dates are relative to `now`, so the sample data never goes stale.
    static func posts(around now: Date) -> [CommunityPost] {
        func ago(hours: Double) -> Date { now.addingTimeInterval(-hours * 3_600) }

        return [
            CommunityPost(
                id: "fatima-first-10k", authorID: "fatima", authorName: "Fatima K.",
                groupID: morningRunnersID, groupName: "Bahrain Morning Runners", createdAt: ago(hours: 2),
                text: "First 10 km ever! Thanks to everyone at Saturday's run.",
                likeCount: 48, baseCommentCount: 12
            ),
            CommunityPost(
                id: "ahmed-upper-body", authorID: "ahmed", authorName: "Ahmed R.",
                createdAt: ago(hours: 1),
                text: "",
                attachment: WorkoutAttachment(
                    name: "Upper Body A", kind: .strength, minutes: 42, calories: 312, personalRecord: "Bench 40 kg"
                ),
                likeCount: 17, audience: .friends, baseCommentCount: 3
            ),
            CommunityPost(
                id: "mariam-yoga", authorID: "mariam", authorName: "Mariam H.",
                groupID: "women-strength", groupName: "Women Strength Club", createdAt: ago(hours: 5),
                text: "Ten minutes of mobility before work made my whole day better. Try it this week!",
                likeCount: 29, baseCommentCount: 5
            ),
            CommunityPost(
                id: "yusuf-walk", authorID: "yusuf", authorName: "Yusuf T.",
                groupID: "riffa-walkers", groupName: "Riffa Walkers", createdAt: ago(hours: 20),
                text: "Evening walk with the group: 6 km and a very good sunset.",
                likeCount: 22, baseCommentCount: 4
            ),
        ]
    }

    static func groups(around now: Date, calendar: Calendar) -> [CommunityGroup] {
        func next(weekday: Int, hour: Int) -> Date {
            calendar.nextDate(
                after: now, matching: DateComponents(hour: hour, minute: 0, weekday: weekday), matchingPolicy: .nextTime
            ) ?? now
        }
        let rules = defaultRules

        return [
            CommunityGroup(
                id: morningRunnersID, name: "Bahrain Morning Runners", isPublic: true, memberCount: 1_240,
                location: "Seef", about: "Early runs around Seef and the Corniche, for every level.",
                rules: rules, isJoined: true,
                events: [
                    GroupEvent(id: "seef-7k", title: "Seef Corniche 7 km group run", startDate: next(weekday: 7, hour: 6),
                               difficulty: .easy, goingCount: 34),
                    GroupEvent(id: "tempo-5k", title: "Tempo 5 km at the Bahrain Bay", startDate: next(weekday: 4, hour: 5),
                               difficulty: .hard, goingCount: 12),
                ],
                members: [
                    GroupMember(id: "mohammed", name: "Mohammed J.", isHost: true),
                    GroupMember(id: "fatima", name: "Fatima K."),
                    GroupMember(id: "khalid", name: "Khalid A."),
                    GroupMember(id: "mock-member", name: "Naser"),
                ]
            ),
            CommunityGroup(
                id: "riffa-walkers", name: "Riffa Walkers", isPublic: true, memberCount: 860,
                location: "Riffa", about: "Relaxed group walks in the evening, with tea afterwards.",
                rules: rules, isJoined: false,
                events: [
                    GroupEvent(id: "riffa-sunset", title: "Riffa Views sunset walk 5 km", startDate: next(weekday: 6, hour: 17),
                               difficulty: .easy, goingCount: 21),
                ],
                members: [
                    GroupMember(id: "yusuf", name: "Yusuf T.", isHost: true),
                    GroupMember(id: "ali", name: "Ali S."),
                ]
            ),
            CommunityGroup(
                id: "women-strength", name: "Women Strength Club", isPublic: false, memberCount: 420,
                location: "Manama", about: "A supportive space to learn lifting and share progress.",
                rules: rules, isJoined: false,
                events: [
                    GroupEvent(id: "strength-101", title: "Strength basics workshop", startDate: next(weekday: 2, hour: 18),
                               difficulty: .moderate, goingCount: 18),
                ],
                members: [
                    GroupMember(id: "mariam", name: "Mariam H.", isHost: true),
                    GroupMember(id: "sara", name: "Sara M."),
                ]
            ),
        ]
    }
}
