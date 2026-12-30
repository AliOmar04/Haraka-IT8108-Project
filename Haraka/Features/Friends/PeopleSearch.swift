import Foundation
import Observation

/// The state of a "search by name" field: what was typed, what was found, and whether it is still
/// looking. Friends and "Add People" in a group chat use it.
@Observable
final class PeopleSearch {
    enum Status: Equatable {
        /// Fewer than two letters typed.
        case idle
        case searching
        case failed
        case empty
        case found
    }

    var text = ""
    private(set) var status: Status = .idle
    private(set) var results: [ChatPerson] = []

    /// Runs for the current text. Call it from `.task(id: text)`, which cancels it at the next key press.
    func run(_ find: (String) async throws -> [ChatPerson]) async {
        guard let term = ChatLogic.searchTerm(text) else {
            results = []
            status = .idle
            return
        }
        results = []
        status = .searching
        // A short pause, so a search doesn't run for every letter while someone is typing.
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        do {
            let found = try await find(term)
            if Task.isCancelled || ChatLogic.searchTerm(text) != term { return }
            results = found
            status = found.isEmpty ? .empty : .found
        } catch {
            if Task.isCancelled || ChatLogic.searchTerm(text) != term { return }
            status = .failed
        }
    }
}
