import Foundation

/// Loads and saves the nutrition diary (Feature 7). `NutritionStore` depends on this protocol, never on
/// a concrete implementation, so the in-memory mock and the Firestore-backed service are interchangeable.
///
/// Reading takes a member's id, because an advisor (Feature 8) reads a client's diary too. Saving always
/// goes to the signed-in member's own diary.
protocol NutritionService {
    /// Favourites, saved meals, custom foods, Ramadan Mode and daily targets.
    func profile(of memberID: String) async throws -> NutritionProfile

    /// The foods logged from `start` up to (not including) `end`, oldest first.
    func entries(of memberID: String, from start: Date, to end: Date) async throws -> [NutritionEntry]

    /// Saves logged foods, replacing the ones that are already there.
    func save(_ entries: [NutritionEntry]) async throws

    /// Removes one logged food.
    func delete(_ id: NutritionEntry.ID) async throws

    func save(_ profile: NutritionProfile) async throws

    /// The signed-in member.
    var memberID: String { get }
}
