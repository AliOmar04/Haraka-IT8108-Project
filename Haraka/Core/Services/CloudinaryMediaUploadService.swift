import Foundation

/// Where Haraka's files go in Cloudinary. Neither value is secret: the preset is *unsigned*, so
/// the app needs no API key or secret (those must never be put in the app or in git). The
/// preset only allows uploads into the `haraka` folder, and it cannot overwrite or delete files.
nonisolated struct CloudinaryConfig: Equatable, Sendable {
    let cloudName: String
    let uploadPreset: String

    static let haraka = CloudinaryConfig(cloudName: "k1nv5uaw", uploadPreset: "haraka_unsigned")
}

/// Uploads a photo or video to Cloudinary with one HTTPS request (no package needed):
/// a `multipart/form-data` POST to `https://api.cloudinary.com/v1_1/<cloud>/<image|video>/upload`.
nonisolated struct CloudinaryMediaUploadService: MediaUploadService {
    var config: CloudinaryConfig = .haraka
    var session: URLSession = .shared

    func upload(_ data: Data, kind: MediaKind, filename: String) async throws -> UploadedMedia {
        guard !data.isEmpty else { throw MediaUploadError.emptyFile }
        guard data.count <= kind.maxBytes else {
            throw MediaUploadError.fileTooLarge(maxBytes: kind.maxBytes)
        }

        let boundary = "haraka-\(UUID().uuidString)"
        let request = Self.makeRequest(config: config, kind: kind, boundary: boundary)
        let body = Self.makeBody(data: data, filename: filename, preset: config.uploadPreset, boundary: boundary)

        let (responseData, _) = try await session.upload(for: request, from: body)
        return try Self.parse(responseData, kind: kind)
    }

    // MARK: Building the request

    static func makeRequest(config: CloudinaryConfig, kind: MediaKind, boundary: String) -> URLRequest {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.cloudinary.com"
        components.path = "/v1_1/\(config.cloudName)/\(kind.rawValue)/upload"

        // The pieces above are fixed text, so the address is always valid.
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        return request
    }

    /// The form: the preset name, then the file itself.
    static func makeBody(data: Data, filename: String, preset: String, boundary: String) -> Data {
        // Quotes or line breaks in a filename would break the form, so they are removed.
        // ("\r\n" is one Character in Swift, so this looks at the raw scalars.)
        let safeName = String(String.UnicodeScalarView(filename.unicodeScalars.filter { $0 != "\"" && $0 != "\r" && $0 != "\n" }))

        var body = Data()
        func add(_ text: String) { body.append(Data(text.utf8)) }

        add("--\(boundary)\r\n")
        add("Content-Disposition: form-data; name=\"upload_preset\"\r\n\r\n")
        add("\(preset)\r\n")

        add("--\(boundary)\r\n")
        add("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n")
        add("Content-Type: application/octet-stream\r\n\r\n")
        body.append(data)
        add("\r\n--\(boundary)--\r\n")
        return body
    }

    // MARK: Reading the answer

    private struct Reply: Decodable {
        let publicID: String?
        let secureURL: URL?
        let bytes: Int?
        let error: ServerError?

        struct ServerError: Decodable { let message: String }

        enum CodingKeys: String, CodingKey {
            case publicID = "public_id"
            case secureURL = "secure_url"
            case bytes
            case error
        }
    }

    static func parse(_ data: Data, kind: MediaKind) throws -> UploadedMedia {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw MediaUploadError.unexpectedResponse
        }
        if let error = reply.error {
            throw MediaUploadError.rejected(error.message)
        }
        guard let publicID = reply.publicID, let url = reply.secureURL, let bytes = reply.bytes else {
            throw MediaUploadError.unexpectedResponse
        }
        return UploadedMedia(publicID: publicID, url: url, kind: kind, bytes: bytes)
    }
}
