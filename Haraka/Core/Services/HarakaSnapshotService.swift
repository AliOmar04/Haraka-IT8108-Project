import Foundation

/// Local snapshot storage for the feature stores.
protocol HarakaSnapshotService {
    func load<Value: Decodable>(_ type: Value.Type, key: String) -> Value?
    func save<Value: Encodable>(_ value: Value, key: String)
}

struct DefaultsSnapshotService: HarakaSnapshotService {
    var defaults: UserDefaults = .standard

    func load<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    func save<Value: Encodable>(_ value: Value, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}

final class MockSnapshotService: HarakaSnapshotService {
    private var snapshots: [String: Data] = [:]

    func load<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        snapshots[key].flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    func save<Value: Encodable>(_ value: Value, key: String) {
        snapshots[key] = try? JSONEncoder().encode(value)
    }
}
