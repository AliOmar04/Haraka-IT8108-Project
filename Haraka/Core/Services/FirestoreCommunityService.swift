@preconcurrency import FirebaseFirestore
import Foundation

/// The community feed and groups stored in Firestore, so posts, likes, comments, groups and events
/// are still there after the app is closed, and a post written on one phone shows up on the others.
///
/// Layout in the database:
/// - `communityPosts/{postID}`: the post, with its like count and its comments.
/// - `communityGroups/{groupID}`: the group, with its member count, its members and its events
///   (each event has its own "going" count).
/// - `reports/{id}`: what members reported, for Admin Moderation (Feature 15) to read.
/// - `members/{memberID}/likedPosts/{postID}`, `.../joinedGroups/{groupID}`,
///   `.../goingEvents/{groupID}__{eventID}`, `.../reportedPosts/{postID}` and
///   `.../deletedPosts/{postID}`: what this member did, so "Liked", "Joined" and "Going" survive
///   closing the app, a reported post stays hidden, and a deleted workout post isn't made again.
///
/// `memberID` and `memberName` are the signed-in account's (its Firebase user id and name).
///
/// "Friends" posts are only shown to the author's friends (see `SampleCommunity.isVisible`). Photos are uploaded to Cloudinary first and the post keeps their
/// addresses. Deleting a post doesn't delete its photos there: that needs a secret key, which an app
/// must not hold.
final class FirestoreCommunityService: CommunityService {

    private let database: Firestore
    private let memberIDProvider: () -> String
    private let memberNameProvider: () -> String
    private let loadFriendIDs: () async throws -> Set<String>
    private let media: any MediaUploadService
    private let now: () -> Date
    private let calendar: Calendar
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - memberName: the member's name, shown on their posts and comments.
    ///   - friendIDs: the member's friends, whose "Friends" posts are shown.
    ///   - media: where a post's photos are uploaded.
    ///   - now: the current date (injectable for tests).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(
        database: Firestore = .firestore(),
        memberID: @escaping () -> String,
        memberName: @escaping () -> String,
        friendIDs: @escaping () async throws -> Set<String> = { [] },
        media: any MediaUploadService = MediaUploads.makeService(),
        now: @escaping () -> Date = { .now },
        calendar: Calendar = .current,
        timeout: Duration = .seconds(10)
    ) {
        self.database = database
        self.memberIDProvider = memberID
        self.memberNameProvider = memberName
        self.loadFriendIDs = friendIDs
        self.media = media
        self.now = now
        self.calendar = calendar
        self.timeout = timeout
    }

    var memberID: String { memberIDProvider() }
    var memberName: String { memberNameProvider() }

    // MARK: Collections

    private var postsCollection: CollectionReference { database.collection("communityPosts") }
    private var groupsCollection: CollectionReference { database.collection("communityGroups") }
    private var reportsCollection: CollectionReference { database.collection("reports") }

    private func memberCollection(_ name: String) -> CollectionReference {
        database.collection("members").document(memberID).collection(name)
    }

    // MARK: CommunityService: reading

    func posts() async throws -> [CommunityPost] {
        try await withDeadline(timeout) { [self] in
            var all = try await fetchPosts()
            if SampleCommunity.needsSamplePosts(existing: all, now: now()) {
                // The rules refuse this for a banned member, who can still read the other posts.
                try? await seedSamplePosts()
                all = try await fetchPosts()
            }
            let liked = try await ids(in: memberCollection("likedPosts"))
            let friends = try await loadFriendIDs()
            let member = memberID
            return all
                .filter { SampleCommunity.isVisible($0, to: member, friendIDs: friends) }
                .map { post in
                    var post = post
                    post.isLikedByMember = liked.contains(post.id)
                    return post
                }
        }
    }

    func groups() async throws -> [CommunityGroup] {
        try await withDeadline(timeout) { [self] in
            var all = try await fetchGroups()
            let missing = SampleCommunity.missingSampleGroups(in: all)
            if !missing.isEmpty {
                try await seedSampleGroups(missing)
                all = try await fetchGroups()
            }
            let stale = SampleCommunity.groupsNeedingNewEvents(in: all, now: now())
            if !stale.isEmpty {
                try await renewEvents(of: stale)
                all = try await fetchGroups()
            }
            let joined = try await ids(in: memberCollection("joinedGroups"))
            let going = try await ids(in: memberCollection("goingEvents"))
            return all.map { memberView(of: $0, joined: joined.contains($0.id), going: going) }
        }
    }

    func reportedPostIDs() async throws -> Set<CommunityPost.ID> {
        try await withDeadline(timeout) { [self] in
            try await ids(in: memberCollection("reportedPosts"))
        }
    }

    // MARK: CommunityService: posts

    func publish(_ draft: PostDraft) async throws -> CommunityPost {
        guard draft.isValid else { throw CommunityError.invalidDraft }
        try await checkNotSuspended()
        // Read before the upload, which takes a while: the post belongs to whoever tapped Post.
        let author = GroupMember(id: memberID, name: memberName)

        let group = try await withDeadline(timeout) { [self] in
            guard draft.audience == .group else { return nil as CommunityGroup? }
            let snapshot = try await groupsCollection.document(draft.groupID ?? "-").getDocument()
            guard snapshot.exists, let group = try? snapshot.data(as: CommunityGroup.self) else {
                throw CommunityError.notFound
            }
            return group
        }

        let photoURLs = try await withDeadline(Self.photoTimeout) { [media] in
            try await PostPhotoUploads.upload(draft.photos, with: media)
        }

        let post = CommunityPost(
            id: draft.id,
            authorID: author.id,
            authorName: author.name,
            groupID: group?.id,
            groupName: group?.name,
            createdAt: now(),
            text: draft.trimmedText,
            attachment: draft.attachment,
            photoURLs: photoURLs,
            likeCount: 0,
            audience: draft.audience
        )
        let reference = postsCollection.document(post.id)

        return try await withDeadline(timeout) { [database] in
            let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(reference)
                    var saved = post
                    // An earlier try did arrive: its likes and comments stay.
                    if snapshot.exists, let earlier = try? snapshot.data(as: CommunityPost.self) {
                        saved = post.keepingReactions(of: earlier)
                    }
                    transaction.setData(try Firestore.Encoder().encode(saved), forDocument: reference)
                    return saved
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            return try Self.value(result, as: CommunityPost.self)
        }
    }

    func publish(_ post: CommunityPost) async throws -> CommunityPost {
        try await checkNotSuspended()
        let reference = postsCollection.document(post.id)
        let deleted = memberCollection("deletedPosts").document(post.id)
        let fields = try Firestore.Encoder().encode(post)

        return try await withDeadline(timeout) { [database] in
            // One post per workout: an existing post is returned as it is, and one the member
            // deleted is not made again.
            let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    if try transaction.getDocument(deleted).exists {
                        errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.notFoundCode)
                        return nil
                    }
                    let snapshot = try transaction.getDocument(reference)
                    if snapshot.exists, let existing = try? snapshot.data(as: CommunityPost.self) {
                        // Shared before posts belonged to accounts: it becomes this account's post.
                        guard let updated = SampleCommunity.handedOver(existing, to: post) else { return existing }
                        transaction.updateData(
                            ["authorID": updated.authorID, "authorName": updated.authorName], forDocument: reference
                        )
                        return updated
                    }
                    transaction.setData(fields, forDocument: reference)
                    return post
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            return try Self.value(result, as: CommunityPost.self)
        }
    }

    func editText(_ text: String, postID: CommunityPost.ID) async throws -> CommunityPost {
        try await checkNotSuspended()
        let reference = postsCollection.document(postID)
        let likedRef = memberCollection("likedPosts").document(postID)
        let member = memberID
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let date = now()

        return try await withDeadline(timeout) {
            let snapshot = try await reference.getDocument()
            // Members may only change their own posts.
            guard snapshot.exists, var post = try? snapshot.data(as: CommunityPost.self),
                  post.authorID == member else { throw CommunityError.notFound }
            guard post.canChangeText(to: text) else { throw CommunityError.invalidDraft }

            // Only these two fields, so a like or a comment at the same moment is kept.
            try await reference.updateData(["text": trimmed, "editedAt": Timestamp(date: date)])
            post.text = trimmed
            post.editedAt = date
            post.isLikedByMember = try await likedRef.getDocument().exists
            return post
        }
    }

    func delete(postID: CommunityPost.ID) async throws {
        let reference = postsCollection.document(postID)
        let tombstone = memberCollection("deletedPosts").document(postID)
        let member = memberID
        let date = now()

        try await withDeadline(timeout) {
            let snapshot = try await reference.getDocument()
            guard snapshot.exists else { throw CommunityError.notFound }
            // Members may only delete their own posts.
            guard snapshot.get("authorID") as? String == member else { throw CommunityError.notFound }

            try await tombstone.setData(["deletedAt": Timestamp(date: date)])
            try await reference.delete()
        }
    }

    func setLiked(_ liked: Bool, postID: CommunityPost.ID) async throws -> CommunityPost {
        let postRef = postsCollection.document(postID)
        let likedRef = memberCollection("likedPosts").document(postID)
        let date = now()

        return try await withDeadline(timeout) { [database] in
            // The count, and whether this member already liked it, are read and written together,
            // so a double tap or two phones can't make the count drift.
            let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(postRef)
                    guard snapshot.exists, var post = try? snapshot.data(as: CommunityPost.self) else {
                        errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.notFoundCode)
                        return nil
                    }
                    let wasLiked = try transaction.getDocument(likedRef).exists
                    if wasLiked != liked {
                        post.likeCount = max(post.likeCount + (liked ? 1 : -1), 0)
                        transaction.updateData(["likeCount": post.likeCount], forDocument: postRef)
                        if liked {
                            transaction.setData(["likedAt": Timestamp(date: date)], forDocument: likedRef)
                        } else {
                            transaction.deleteDocument(likedRef)
                        }
                    }
                    post.isLikedByMember = liked
                    return post
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            return try Self.value(result, as: CommunityPost.self)
        }
    }

    /// A suspended or banned member can still read, but not post or comment.
    private func checkNotSuspended() async throws {
        if await FirebaseAdminService.isSanctioned(memberID) { throw CommunityError.suspended }
    }

    func addComment(_ text: String, id: PostComment.ID, to postID: CommunityPost.ID) async throws -> CommunityPost {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CommunityError.emptyComment }
        guard trimmed.count <= PostComment.maxLength else { throw CommunityError.commentTooLong }
        try await checkNotSuspended()

        let comment = PostComment(id: id, authorName: memberName, text: trimmed, createdAt: now())
        let encoded = try Firestore.Encoder().encode(comment)
        let reference = postsCollection.document(postID)
        let likedRef = memberCollection("likedPosts").document(postID)

        return try await withDeadline(timeout) {
            let before = try await reference.getDocument()
            guard before.exists else { throw CommunityError.notFound }
            // An earlier try that seemed to fail may have arrived after all.
            let saved = try? before.data(as: CommunityPost.self)
            if saved?.comments.contains(where: { $0.id == id }) != true {
                try await reference.updateData(["comments": FieldValue.arrayUnion([encoded])])
            }

            let snapshot = try await reference.getDocument()
            guard var post = try? snapshot.data(as: CommunityPost.self) else { throw CommunityError.notFound }
            post.isLikedByMember = try await likedRef.getDocument().exists
            return post
        }
    }

    // MARK: CommunityService: groups

    func createGroup(_ draft: GroupDraft) async throws -> CommunityGroup {
        guard draft.isValid else { throw CommunityError.invalidDraft }
        try await checkNotSuspended()

        let group = draft.makeGroup(
            host: GroupMember(id: memberID, name: memberName), rules: SampleCommunity.defaultRules
        )
        // "Joined" is each member's own record, so the shared document doesn't say it.
        var stored = group
        stored.isJoined = false
        let batch = database.batch()
        batch.setData(try Firestore.Encoder().encode(stored), forDocument: groupsCollection.document(group.id))
        batch.setData(["joinedAt": Timestamp(date: now())], forDocument: memberCollection("joinedGroups").document(group.id))
        try await withDeadline(timeout) { try await batch.commit() }
        return group
    }

    func deleteGroup(_ groupID: CommunityGroup.ID) async throws {
        let reference = groupsCollection.document(groupID)
        let joined = memberCollection("joinedGroups").document(groupID)
        let member = memberID
        let batch = database.batch()
        batch.deleteDocument(reference)
        batch.deleteDocument(joined)
        try await withDeadline(timeout) {
            let snapshot = try await reference.getDocument()
            guard snapshot.exists, let group = try? snapshot.data(as: CommunityGroup.self),
                  group.isHosted(by: member) else { throw CommunityError.notFound }
            try await batch.commit()
        }
    }

    func setJoined(_ joined: Bool, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        let member = GroupMember(id: memberID, name: memberName)
        return try await changeGroup(groupID) { group, wasJoined, goingFlags in
            guard wasJoined != joined, !group.isHosted(by: member.id) else { return }
            group.setJoined(joined)
            group.members.removeAll { $0.id == member.id }
            if joined { group.members.append(member) }

            // Leaving a group also drops the member's places in its events.
            if !joined {
                for index in group.events.indices where goingFlags[index] {
                    group.events[index].goingCount = max(group.events[index].goingCount - 1, 0)
                    goingFlags[index] = false
                }
            }
        }
    }

    func setGoing(_ going: Bool, eventID: GroupEvent.ID, groupID: CommunityGroup.ID) async throws -> CommunityGroup {
        try await changeGroup(groupID) { group, wasJoined, goingFlags in
            // Only members can join a group's events.
            guard wasJoined, let index = group.events.firstIndex(where: { $0.id == eventID }),
                  goingFlags[index] != going else { return }
            group.events[index].goingCount = max(group.events[index].goingCount + (going ? 1 : -1), 0)
            goingFlags[index] = going
        }
    }

    // MARK: CommunityService: reports

    func report(_ target: CommunityReport.Target, reason: String) async throws {
        let targetReference: DocumentReference
        let targetFields: [String: Any]
        switch target {
        case .post(let id):
            targetReference = postsCollection.document(id)
            targetFields = ["targetType": "post", "targetID": id]
        case .group(let id):
            targetReference = groupsCollection.document(id)
            targetFields = ["targetType": "group", "targetID": id]
        }
        let reportReference = reportsCollection.document(UUID().uuidString)
        let reportedRef: DocumentReference? = if case .post(let id) = target {
            memberCollection("reportedPosts").document(id)
        } else {
            nil
        }
        var fields = targetFields
        fields["reason"] = reason
        fields["reporterID"] = memberID
        fields["createdAt"] = Timestamp(date: now())

        try await withDeadline(timeout) { [fields] in
            guard try await targetReference.getDocument().exists else { throw CommunityError.notFound }
            try await reportReference.setData(fields)
            try await reportedRef?.setData(["reportedAt": Timestamp(date: Date())])
        }
        // Admins are told straight away (Feature 15).
        await FirestoreNotificationSender().send(AppNotification(
            kind: .moderation,
            title: String(localized: "New report"),
            message: { if case .post = target { String(localized: "A member reported a post: \(reason)") } else { String(localized: "A member reported a group: \(reason)") } }(),
            date: now()
        ), to: .admins)
    }

    // MARK: Helpers

    /// How long a post's photos (four at most) may take to upload, longer than a database call.
    private static let photoTimeout: Duration = .seconds(60)
    /// How "the document doesn't exist" travels out of a Firestore transaction.
    private static let errorDomain = "Haraka.Community"
    private static let notFoundCode = 1

    private static func value<T>(_ result: Any?, as type: T.Type) throws -> T {
        guard let value = result as? T else { throw CommunityError.notFound }
        return value
    }

    private func fetchPosts() async throws -> [CommunityPost] {
        let snapshot = try await postsCollection.order(by: "createdAt", descending: true).limit(to: 100).getDocuments()
        // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
        return snapshot.documents.compactMap { try? $0.data(as: CommunityPost.self) }
    }

    private func fetchGroups() async throws -> [CommunityGroup] {
        let snapshot = try await groupsCollection.getDocuments()
        return snapshot.documents.compactMap { try? $0.data(as: CommunityGroup.self) }
    }

    private func ids(in collection: CollectionReference) async throws -> Set<String> {
        Set(try await collection.getDocuments().documents.map(\.documentID))
    }

    /// A group as this member sees it: joined or not, and which events they are going to.
    private func memberView(of group: CommunityGroup, joined: Bool, going: Set<String>) -> CommunityGroup {
        var group = group
        group.isJoined = joined
        for index in group.events.indices {
            group.events[index].isMemberGoing = going.contains(Self.goingID(group.id, group.events[index].id))
        }
        return group
    }

    private static func goingID(_ groupID: CommunityGroup.ID, _ eventID: GroupEvent.ID) -> String {
        "\(groupID)__\(eventID)"
    }

    /// Runs a change to a group, and to this member's joined and going records, in one transaction:
    /// the counts and the member's records are read together, changed together, and Firestore runs
    /// the change again if someone else changed the group in between.
    ///
    /// - Parameter change: gets the group (with its shared counts), whether the member is in it, and
    ///   for each event whether the member is going. It changes the group and the flags.
    private func changeGroup(
        _ groupID: CommunityGroup.ID,
        _ change: @escaping (inout CommunityGroup, Bool, inout [Bool]) -> Void
    ) async throws -> CommunityGroup {
        let groupRef = groupsCollection.document(groupID)
        let joinedRef = memberCollection("joinedGroups").document(groupID)
        let goingCollection = memberCollection("goingEvents")
        let date = now()

        return try await withDeadline(timeout) { [database] in
            let result = try await database.runTransaction { transaction, errorPointer -> Any? in
                do {
                    let snapshot = try transaction.getDocument(groupRef)
                    guard snapshot.exists, var group = try? snapshot.data(as: CommunityGroup.self) else {
                        errorPointer?.pointee = NSError(domain: Self.errorDomain, code: Self.notFoundCode)
                        return nil
                    }
                    let wasJoined = try transaction.getDocument(joinedRef).exists
                    let goingRefs = group.events.map { goingCollection.document(Self.goingID(groupID, $0.id)) }
                    let before = try goingRefs.map { try transaction.getDocument($0).exists }

                    // The flags stored in the shared document aren't this member's, so start from
                    // what this member's own records say.
                    group.isJoined = wasJoined
                    var after = before
                    let memberCount = group.memberCount
                    change(&group, wasJoined, &after)

                    // Firestore needs all the reads before any write.
                    let joined = group.isJoined
                    if joined != wasJoined || after != before || group.memberCount != memberCount {
                        let fields = try Firestore.Encoder().encode(group)
                        transaction.updateData([
                            "memberCount": group.memberCount,
                            "members": fields["members"] ?? [],
                            "events": fields["events"] ?? [],
                        ], forDocument: groupRef)
                    }
                    if joined != wasJoined {
                        if joined {
                            transaction.setData(["joinedAt": Timestamp(date: date)], forDocument: joinedRef)
                        } else {
                            transaction.deleteDocument(joinedRef)
                        }
                    }
                    for index in goingRefs.indices where after[index] != before[index] {
                        if after[index] {
                            transaction.setData(["joinedAt": Timestamp(date: date)], forDocument: goingRefs[index])
                        } else {
                            transaction.deleteDocument(goingRefs[index])
                        }
                    }

                    group.isJoined = joined
                    for index in group.events.indices { group.events[index].isMemberGoing = after[index] }
                    return group
                } catch {
                    errorPointer?.pointee = error as NSError
                    return nil
                }
            }
            return try Self.value(result, as: CommunityGroup.self)
        }
    }

    // MARK: Sample data

    /// Adds the sample posts, dated from now. One that is already there only gets the new date, so
    /// the likes and comments of real members stay.
    private func seedSamplePosts() async throws {
        let batch = database.batch()
        for post in SampleCommunity.posts(around: now()) {
            let reference = postsCollection.document(post.id)
            if try await reference.getDocument().exists {
                batch.updateData(["createdAt": Timestamp(date: post.createdAt)], forDocument: reference)
            } else {
                batch.setData(try Firestore.Encoder().encode(post), forDocument: reference)
                batch.deleteDocument(memberCollection("likedPosts").document(post.id))
            }
        }
        try await batch.commit()
    }

    /// Adds sample groups that are missing. A group that exists is left alone, so members who
    /// joined are never reset.
    private func seedSampleGroups(_ ids: [CommunityGroup.ID]) async throws {
        let batch = database.batch()
        for group in SampleCommunity.storedGroups(around: now(), calendar: calendar) where ids.contains(group.id) {
            batch.setData(try Firestore.Encoder().encode(group), forDocument: groupsCollection.document(group.id))
        }
        try await batch.commit()
    }

    /// Gives sample groups that have no event left a fresh set, keeping their members.
    private func renewEvents(of groupIDs: [CommunityGroup.ID]) async throws {
        let fresh = SampleCommunity.storedGroups(around: now(), calendar: calendar)
        let batch = database.batch()
        for group in fresh where groupIDs.contains(group.id) {
            let fields = try Firestore.Encoder().encode(group)
            batch.updateData(["events": fields["events"] ?? []], forDocument: groupsCollection.document(group.id))
        }
        try await batch.commit()
    }
}
