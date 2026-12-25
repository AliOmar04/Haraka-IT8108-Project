import Foundation

/// What kind of file is being uploaded. Cloudinary calls this the "resource type".
nonisolated enum MediaKind: String, Equatable, Sendable {
    case image
    case video

    /// The biggest file we send, so a huge photo or video fails fast instead of timing out.
    /// These are inside Cloudinary's free-plan limits (10 MB per image, 100 MB per video).
    var maxBytes: Int {
        switch self {
        case .image: 10 * 1_000_000
        case .video: 100 * 1_000_000
        }
    }
}

/// A file that is now stored online.
nonisolated struct UploadedMedia: Equatable, Sendable {
    /// Cloudinary's id for the file, e.g. `glyixpdc8qabxo9b0sad` (the file sits in the `haraka` folder). Keep it if the file may be used again.
    let publicID: String
    /// The `https` address to show or save (an `AsyncImage` can load it directly).
    let url: URL
    let kind: MediaKind
    /// Size on the server, in bytes.
    let bytes: Int
}

nonisolated enum MediaUploadError: Error, Equatable {
    /// Nothing to upload.
    case emptyFile
    /// Bigger than `MediaKind.maxBytes`.
    case fileTooLarge(maxBytes: Int)
    /// The server said no (wrong preset, file type not allowed, ...). Carries its message.
    case rejected(String)
    /// The server answered, but not in the shape we expect.
    case unexpectedResponse
}

/// Uploads photos and videos and gives back an address that can be stored in Firestore.
/// A feature depends on this protocol, so the sample-data mock and the real Cloudinary service
/// are interchangeable (like `WorkoutService` and its mock).
nonisolated protocol MediaUploadService: Sendable {
    func upload(_ data: Data, kind: MediaKind, filename: String) async throws -> UploadedMedia
}

/// Picks the right upload service for the way the app was started.
enum MediaUploads {
    /// The service a screen should use: the sample-data mock when the app starts with
    /// `-sampleData` (UI tests, demos without internet), otherwise the real Cloudinary one.
    static func makeService() -> any MediaUploadService {
        if FirebaseSetup.usesSampleData {
            return MockMediaUploadService()
        }
        return CloudinaryMediaUploadService()
    }
}
