import Foundation

/// Sample-data upload for UI tests and demos without internet: it keeps nothing and gives back a
/// made-up address, so screens that upload can be tested without touching Cloudinary.
/// It applies the same size rules as the real service.
nonisolated struct MockMediaUploadService: MediaUploadService {
    func upload(_ data: Data, kind: MediaKind, filename: String) async throws -> UploadedMedia {
        guard !data.isEmpty else { throw MediaUploadError.emptyFile }
        guard data.count <= kind.maxBytes else {
            throw MediaUploadError.fileTooLarge(maxBytes: kind.maxBytes)
        }
        let name = (filename as NSString).deletingPathExtension
        let publicID = "sample-\(name)"
        let url = URL(string: "https://res.cloudinary.com/sample/\(kind.rawValue)/upload/\(publicID)") ?? URL(filePath: "/")
        return UploadedMedia(publicID: publicID, url: url, kind: kind, bytes: data.count)
    }
}
