import FirebaseFirestore
import Foundation
import Testing
@testable import Haraka

// Unit tests for the rules the Firestore community service uses (`SampleCommunityRules`): who may
// see which post, and whose a shared workout is. The Firestore calls themselves are checked against
// the live database.

@MainActor
private enum Fixture {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)) ?? .now

    static func hours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3_600) }

    static func post(
        _ id: String, by author: String = "someone", age: Double = 1, audience: PostAudience = .everyone
    ) -> CommunityPost {
        CommunityPost(
            id: id, authorID: author, authorName: author, createdAt: hours(-age), text: "Hello",
            likeCount: 0, audience: audience
        )
    }
}

@MainActor
struct PostVisibilityTests {

    @Test func everyonePostsAreVisibleToAll() {
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .everyone), to: "device-1"))
    }

    @Test func friendsPostsOfOtherAccountsAreHiddenButOwnAndSampleOnesShow() throws {
        // Real accounts have a Firebase user id, which looks like any other text.
        let other = Fixture.post("p", by: "Yt3kQ9uidOfSomeoneElse", audience: .friends)
        let mine = Fixture.post("p", by: "myAccountID", audience: .friends)
        let sample = try #require(SampleCommunity.posts(around: Fixture.now).first { $0.audience == .friends })

        #expect(!SampleCommunity.isVisible(other, to: "myAccountID"))
        #expect(SampleCommunity.isVisible(other, to: "myAccountID", friendIDs: ["Yt3kQ9uidOfSomeoneElse"]), "A friend's post")
        #expect(SampleCommunity.isVisible(mine, to: "myAccountID"))
        #expect(SampleCommunity.isVisible(sample, to: "myAccountID"))
    }

    @Test func aWorkoutSharedUnderAPhoneIDMovesToTheAccount() throws {
        var saved = Fixture.post("workout-1", by: "device-1", audience: .friends)
        saved.likeCount = 3
        let mine = Fixture.post("workout-1", by: "myAccountID", audience: .friends)

        let moved = try #require(SampleCommunity.handedOver(saved, to: mine))

        #expect(moved.authorID == "myAccountID")
        #expect(moved.authorName == "myAccountID")
        #expect(moved.likeCount == 3, "Its likes stay")
        #expect(SampleCommunity.handedOver(moved, to: mine) == nil, "It only moves once")
    }

    @Test func aPostOfAnotherAccountIsNeverTakenOver() {
        let theirs = Fixture.post("workout-1", by: "someoneElse", audience: .friends)

        #expect(SampleCommunity.handedOver(theirs, to: Fixture.post("workout-1", by: "myAccountID")) == nil)
    }

    @Test func friendsPostsSavedWithAPhoneIDStayHidden() {
        #expect(!SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .friends), to: "myAccountID"))
    }

    @Test func groupPostsAreLeftToTheGroupMembershipCheck() {
        // The store hides them for members who haven't joined; the service doesn't hide them.
        #expect(SampleCommunity.isVisible(Fixture.post("p", by: "device-2", audience: .group), to: "device-1"))
    }

    @Test func deviceIDsStartWithThePrefix() {
        let defaults = UserDefaults(suiteName: "CommunityRulesTests-\(UUID().uuidString)") ?? .standard

        #expect(DeviceMemberID.current(defaults: defaults).hasPrefix(DeviceMemberID.prefix))
    }
}

@MainActor
struct PostPhotoTests {

    /// Remembers what it was asked to upload, and can fail on one of the photos.
    private actor RecordingUploads: MediaUploadService {
        private(set) var sent: [Data] = []
        private let failsOn: Data?

        init(failsOn: Data? = nil) { self.failsOn = failsOn }

        func upload(_ data: Data, kind: MediaKind, filename: String) async throws -> UploadedMedia {
            if data == failsOn { throw MediaUploadError.rejected("no") }
            sent.append(data)
            let url = URL(string: "https://example.com/\(sent.count)/\(filename)") ?? URL(filePath: "/")
            return UploadedMedia(publicID: filename, url: url, kind: kind, bytes: data.count)
        }
    }

    private let photos = [Data([1]), Data([2]), Data([3])]

    @Test func photosAreUploadedInOrder() async throws {
        let uploads = RecordingUploads()

        let addresses = try await PostPhotoUploads.upload(photos, with: uploads)

        #expect(await uploads.sent == photos)
        #expect(addresses.map(\.absoluteString) == [
            "https://example.com/1/post-photo-1.jpg",
            "https://example.com/2/post-photo-2.jpg",
            "https://example.com/3/post-photo-3.jpg",
        ])
    }

    @Test func aPostWithoutPhotosUploadsNothing() async throws {
        let uploads = RecordingUploads()

        #expect(try await PostPhotoUploads.upload([], with: uploads).isEmpty)
        #expect(await uploads.sent.isEmpty)
    }

    @Test func oneFailedPhotoFailsTheUpload() async {
        let uploads = RecordingUploads(failsOn: photos[1])

        await #expect(throws: MediaUploadError.rejected("no")) {
            try await PostPhotoUploads.upload(photos, with: uploads)
        }
    }

    @Test func aPostSavedBeforePhotosWentOnlineStillLoads() throws {
        var old = Fixture.post("old")
        old.photos = [Data([7])]
        let json = try JSONEncoder().encode(old)
        // `nil` isn't written, so this is exactly what an older version of the app saved.
        #expect(!String(decoding: json, as: UTF8.self).contains("photoURLs"))

        let loaded = try JSONDecoder().decode(CommunityPost.self, from: json)

        #expect(loaded.allPhotos == [.stored(Data([7]))])
    }

    @Test func postingAgainKeepsTheLikesAndCommentsOfTheFirstTry() {
        var first = Fixture.post("p")
        first.text = "Before"
        first.likeCount = 2
        first.comments = [PostComment(id: "c", authorName: "Sara", text: "Nice", createdAt: Fixture.now)]
        var again = Fixture.post("p")
        again.text = "After"

        let saved = again.keepingReactions(of: first)

        #expect(saved.text == "After")
        #expect(saved.likeCount == 2)
        #expect(saved.comments.map(\.id) == ["c"])
    }

    @Test func onlinePhotosSurviveSavingAndLoading() throws {
        let url = try #require(URL(string: "https://res.cloudinary.com/k1nv5uaw/image/upload/haraka/run.jpg"))
        var post = Fixture.post("new")
        post.photoURLs = [url]

        let loaded = try Firestore.Decoder().decode(CommunityPost.self, from: Firestore.Encoder().encode(post))

        #expect(loaded.allPhotos == [.online(url)])
    }
}
