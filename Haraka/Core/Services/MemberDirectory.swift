@preconcurrency import FirebaseFirestore
import Foundation

/// Finds accounts by the start of their name, for New Chat (Feature 12) and Friends.
enum MemberDirectory {

    /// People whose name starts with `term`, at most `ChatLogic.maxSearchResults`, by name.
    /// Admins are never listed.
    static func search(
        _ term: String, in users: CollectionReference, excluding memberID: String
    ) async throws -> [ChatPerson] {
        var found: [String: ChatPerson] = [:]
        for variant in ChatLogic.nameVariants(of: ChatLogic.trimmed(term)) {
            // Names that start with the text: from `variant` up to `variant` plus the last character.
            // A range on one field needs no extra index, and only a few documents come back.
            let snapshot = try await users
                .whereField("name", isGreaterThanOrEqualTo: variant)
                .whereField("name", isLessThan: variant + "\u{f8ff}")
                .limit(to: ChatLogic.maxSearchResults)
                .getDocuments()
            for document in snapshot.documents {
                guard document.documentID != memberID, let name = document.get("name") as? String else { continue }
                let role = (document.get("role") as? String).flatMap(UserRole.init(rawValue:)) ?? .member
                guard role != .admin else { continue }
                found[document.documentID] = ChatPerson(id: document.documentID, name: name, role: role)
            }
        }
        return found.values
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .prefix(ChatLogic.maxSearchResults)
            .map { $0 }
    }
}
