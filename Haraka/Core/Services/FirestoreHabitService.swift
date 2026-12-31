@preconcurrency import FirebaseFirestore
import Foundation

/// The member's habits, weigh-ins and buddy in Firestore, so they follow the account to another phone.
///
/// Layout in the database, all under `members/{memberID}`:
/// - `habits/{habitID}` and `weights/{yyyy-MM-dd}`: one document each.
/// - `buddy/current`: who the buddy is.
/// - `buddyShare/today`: the shared habits of the day, which only the chosen buddy can read.
final class FirestoreHabitService: HabitService {

    private let database: Firestore
    private let memberID: () -> String
    private let timeout: Duration

    init(database: Firestore = .firestore(), memberID: @escaping () -> String, timeout: Duration = .seconds(10)) {
        self.database = database
        self.memberID = memberID
        self.timeout = timeout
    }

    private func collection(_ name: String, of member: String? = nil) -> CollectionReference {
        database.collection("members").document(member ?? memberID()).collection(name)
    }

    func habits() async throws -> [Habit] { try await all(in: collection("habits")) }

    func save(_ habit: Habit) async throws {
        try await set(habit, at: collection("habits").document(habit.id.uuidString))
    }

    func weights() async throws -> [WeightEntry] { try await all(in: collection("weights")) }

    func save(_ entry: WeightEntry) async throws {
        try await set(entry, at: collection("weights").document(entry.id))
    }

    func deleteWeight(_ id: WeightEntry.ID) async throws {
        try await delete(collection("weights").document(id))
    }

    func buddy() async throws -> HabitBuddy? {
        try await get(collection("buddy").document("current"))
    }

    func setBuddy(_ buddy: HabitBuddy?) async throws {
        if let buddy {
            try await set(buddy, at: collection("buddy").document("current"))
        } else {
            // The old buddy stops seeing the member's progress first.
            try await delete(collection("buddyShare").document("today"))
            try await delete(collection("buddy").document("current"))
        }
    }

    func progress(of buddy: HabitBuddy) async throws -> BuddyProgress? {
        let progress: BuddyProgress? = try await get(collection("buddyShare", of: buddy.id).document("today"))
        return progress?.buddyID == memberID() ? progress : nil
    }

    func share(_ progress: BuddyProgress) async throws {
        try await set(progress, at: collection("buddyShare").document("today"))
    }

    // MARK: Firestore

    private func all<T: Decodable>(in collection: CollectionReference) async throws -> [T] {
        try await withDeadline(timeout) {
            // A document that doesn't match the model (e.g. edited by hand) is skipped, not fatal.
            try await collection.getDocuments().documents.compactMap { try? $0.data(as: T.self) }
        }
    }

    private func get<T: Decodable>(_ document: DocumentReference) async throws -> T? {
        try await withDeadline(timeout) {
            let snapshot = try await document.getDocument()
            return snapshot.exists ? try snapshot.data(as: T.self) : nil
        }
    }

    private func set(_ value: some Encodable, at document: DocumentReference) async throws {
        let data = try Firestore.Encoder().encode(value)
        try await withDeadline(timeout) { [data] in try await document.setData(data) }
    }

    private func delete(_ document: DocumentReference) async throws {
        try await withDeadline(timeout) { try await document.delete() }
    }
}
