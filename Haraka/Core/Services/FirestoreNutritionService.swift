@preconcurrency import FirebaseFirestore
import Foundation

/// The nutrition diary in Firestore (Feature 7), so it follows the member to another phone and the
/// advisor they chose (Feature 8) can review it.
///
/// Layout in the database:
/// - `members/{memberID}/nutritionEntries/{entryID}`: one document per logged food.
/// - `members/{memberID}/nutrition/profile`: favourites, saved meals, custom foods, Ramadan Mode and
///   daily targets.
///
/// The built-in foods are the same for everyone and ship with the app (`NutritionFood.catalog`).
final class FirestoreNutritionService: NutritionService {

    private let database: Firestore
    private let currentMember: () -> String
    private let timeout: Duration

    /// - Parameters:
    ///   - memberID: the member's id, read each time it is needed (it changes on sign-in).
    ///   - timeout: how long to wait for the database before giving up (e.g. no internet).
    init(database: Firestore = .firestore(), memberID: @escaping () -> String, timeout: Duration = .seconds(10)) {
        self.database = database
        self.currentMember = memberID
        self.timeout = timeout
    }

    var memberID: String { currentMember() }

    private func entriesCollection(_ memberID: String) -> CollectionReference {
        database.collection("members").document(memberID).collection("nutritionEntries")
    }

    private func profileDocument(_ memberID: String) -> DocumentReference {
        database.collection("members").document(memberID).collection("nutrition").document("profile")
    }

    func profile(of memberID: String) async throws -> NutritionProfile {
        let document = profileDocument(memberID)
        return try await withDeadline(timeout) {
            let snapshot = try await document.getDocument()
            // Not saved yet: a new member starts with an empty one. A document that can't be read is an
            // error instead, because saving over it would lose what is in it.
            return snapshot.exists ? try snapshot.data(as: NutritionProfile.self) : NutritionProfile()
        }
    }

    func entries(of memberID: String, from start: Date, to end: Date) async throws -> [NutritionEntry] {
        let query = entriesCollection(memberID)
            .whereField("date", isGreaterThanOrEqualTo: Timestamp(date: start))
            .whereField("date", isLessThan: Timestamp(date: end))
            .order(by: "date")
        return try await withDeadline(timeout) {
            // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
            try await query.getDocuments().documents.compactMap { try? $0.data(as: NutritionEntry.self) }
        }
    }

    /// The entry's own id names the document, so saving twice (a retry, or an edit) replaces the
    /// document instead of adding a second one. A meal is saved in one step: all its foods or none.
    func save(_ entries: [NutritionEntry]) async throws {
        let batch = database.batch()
        let collection = entriesCollection(memberID)
        for entry in entries {
            batch.setData(try Firestore.Encoder().encode(entry), forDocument: collection.document(entry.id.uuidString))
        }
        try await withDeadline(timeout) { try await batch.commit() }
    }

    func delete(_ id: NutritionEntry.ID) async throws {
        let document = entriesCollection(memberID).document(id.uuidString)
        try await withDeadline(timeout) { try await document.delete() }
    }

    func save(_ profile: NutritionProfile) async throws {
        let document = profileDocument(memberID)
        let data = try Firestore.Encoder().encode(profile)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }
}
