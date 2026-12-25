import Foundation

/// Puts a post's photos online (Cloudinary) before the post itself is saved, so the post only holds
/// their addresses.
enum PostPhotoUploads {

    /// Uploads the photos one after the other and returns their addresses in the same order.
    /// If one fails the whole call fails, so a post is never saved with a photo missing.
    static func upload(_ photos: [Data], with media: any MediaUploadService) async throws -> [URL] {
        var addresses: [URL] = []
        for (index, photo) in photos.enumerated() {
            let uploaded = try await media.upload(photo, kind: .image, filename: "post-photo-\(index + 1).jpg")
            addresses.append(uploaded.url)
        }
        return addresses
    }
}
