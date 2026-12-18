import Foundation
import Testing
@testable import Haraka

// Unit tests for the shared Cloudinary upload service: the request it builds, how it reads the
// server's answer, the size rules, and the sample-data mock.

struct CloudinaryRequestTests {

    @Test func theRequestGoesToTheCloudsImageUploadAddress() {
        let request = CloudinaryMediaUploadService.makeRequest(config: .haraka, kind: .image, boundary: "B")
        #expect(request.url?.absoluteString == "https://api.cloudinary.com/v1_1/k1nv5uaw/image/upload")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=B")
    }

    @Test func videosUseTheVideoAddress() {
        let request = CloudinaryMediaUploadService.makeRequest(config: .haraka, kind: .video, boundary: "B")
        #expect(request.url?.path == "/v1_1/k1nv5uaw/video/upload")
    }

    @Test func theFormHasThePresetThenTheFileBytes() throws {
        let file = Data([0xFF, 0xD8, 0xFF, 0x01, 0x02])
        let body = CloudinaryMediaUploadService.makeBody(data: file, filename: "meal.jpg", preset: "haraka_unsigned", boundary: "B")
        let text = String(decoding: body, as: UTF8.self)
        #expect(text.contains("name=\"upload_preset\"\r\n\r\nharaka_unsigned\r\n"))
        #expect(text.contains("name=\"file\"; filename=\"meal.jpg\""))
        #expect(text.hasSuffix("\r\n--B--\r\n"))
        #expect(body.range(of: file) != nil)
        // The preset comes before the file, and the form carries no secret.
        #expect(text.range(of: "upload_preset")!.lowerBound < text.range(of: "name=\"file\"")!.lowerBound)
        #expect(!text.contains("api_secret"))
    }

    @Test func quotesAndLineBreaksAreRemovedFromTheFilename() {
        let body = CloudinaryMediaUploadService.makeBody(data: Data([1]), filename: "a\"b\r\nc.png", preset: "p", boundary: "B")
        #expect(String(decoding: body, as: UTF8.self).contains("filename=\"abc.png\""))
    }
}

struct CloudinaryResponseTests {

    @Test func aSuccessfulAnswerBecomesUploadedMedia() throws {
        let json = #"{"public_id":"haraka/abc","secure_url":"https://res.cloudinary.com/k1nv5uaw/image/upload/v1/haraka/abc.jpg","bytes":2048,"format":"jpg"}"#
        let media = try CloudinaryMediaUploadService.parse(Data(json.utf8), kind: .image)
        #expect(media.publicID == "haraka/abc")
        #expect(media.url.absoluteString == "https://res.cloudinary.com/k1nv5uaw/image/upload/v1/haraka/abc.jpg")
        #expect(media.bytes == 2048)
        #expect(media.kind == .image)
    }

    @Test func aRefusalCarriesTheServersMessage() {
        let json = #"{"error":{"message":"Upload preset not found"}}"#
        #expect(throws: MediaUploadError.rejected("Upload preset not found")) {
            try CloudinaryMediaUploadService.parse(Data(json.utf8), kind: .image)
        }
    }

    @Test func somethingThatIsNotTheExpectedJSONIsReported() {
        #expect(throws: MediaUploadError.unexpectedResponse) {
            try CloudinaryMediaUploadService.parse(Data("<html>oops</html>".utf8), kind: .image)
        }
        #expect(throws: MediaUploadError.unexpectedResponse) {
            try CloudinaryMediaUploadService.parse(Data(#"{"public_id":"x"}"#.utf8), kind: .image)
        }
    }
}

struct MediaUploadRulesTests {

    @Test func anEmptyFileIsRefusedBeforeAnythingIsSent() async {
        let service = CloudinaryMediaUploadService()
        await #expect(throws: MediaUploadError.emptyFile) {
            try await service.upload(Data(), kind: .image, filename: "x.jpg")
        }
    }

    @Test func aFileOverTheLimitIsRefusedBeforeAnythingIsSent() async {
        let service = CloudinaryMediaUploadService()
        let tooBig = Data(count: MediaKind.image.maxBytes + 1)
        await #expect(throws: MediaUploadError.fileTooLarge(maxBytes: MediaKind.image.maxBytes)) {
            try await service.upload(tooBig, kind: .image, filename: "huge.jpg")
        }
    }

    @Test func videosMayBeBiggerThanPhotos() {
        #expect(MediaKind.video.maxBytes > MediaKind.image.maxBytes)
    }

    @Test func theMockGivesBackAnAddressAndFollowsTheSameRules() async throws {
        let mock = MockMediaUploadService()
        let media = try await mock.upload(Data([1, 2, 3]), kind: .image, filename: "meal.jpg")
        #expect(media.publicID == "sample-meal")
        #expect(media.url.scheme == "https")
        #expect(media.bytes == 3)

        await #expect(throws: MediaUploadError.emptyFile) {
            try await mock.upload(Data(), kind: .image, filename: "x.jpg")
        }
        await #expect(throws: MediaUploadError.fileTooLarge(maxBytes: MediaKind.image.maxBytes)) {
            try await mock.upload(Data(count: MediaKind.image.maxBytes + 1), kind: .image, filename: "x.jpg")
        }
    }
}
