import Foundation

/// In-memory diaries, one for each member, for previews, tests and sample-data runs. They last until
/// the app quits, so a member's meals are still there after switching to the advisor and back.
final class MockNutritionService: NutritionService {
    private let currentMember: () -> String
    private var profiles: [String: NutritionProfile] = [:]
    private var entries: [String: [NutritionEntry]] = [:]
    /// Makes every call fail, to test what happens with no internet.
    var isOffline = false

    init(memberID: @escaping () -> String = { MockSessionService.sampleUser(for: .member).id }) {
        currentMember = memberID
    }

    var memberID: String { currentMember() }

    func profile(of memberID: String) async throws -> NutritionProfile {
        try checkConnection()
        return profiles[memberID] ?? NutritionProfile()
    }

    func entries(of memberID: String, from start: Date, to end: Date) async throws -> [NutritionEntry] {
        try checkConnection()
        return (entries[memberID] ?? []).filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }
    }

    func save(_ newEntries: [NutritionEntry]) async throws {
        try checkConnection()
        let ids = Set(newEntries.map(\.id))
        entries[memberID, default: []].removeAll { ids.contains($0.id) }
        entries[memberID, default: []].append(contentsOf: newEntries)
    }

    func delete(_ id: NutritionEntry.ID) async throws {
        try checkConnection()
        entries[memberID]?.removeAll { $0.id == id }
    }

    func save(_ profile: NutritionProfile) async throws {
        try checkConnection()
        profiles[memberID] = profile
    }

    private func checkConnection() throws {
        if isOffline { throw DeadlineError() }
    }
}
