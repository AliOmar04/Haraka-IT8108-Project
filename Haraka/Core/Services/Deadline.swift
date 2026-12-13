import Foundation

/// Thrown by `withDeadline` when the operation did not finish in time.
struct DeadlineError: Error, Equatable {}

/// Runs `operation`, or throws `DeadlineError` if it takes longer than `limit`.
///
/// Firestore waits for the network without giving up (for example with no internet), and its
/// calls don't stop when cancelled. So the operation and a timer run side by side and the first
/// one to finish wins; the slower result is ignored. The caller never waits longer than `limit`.
/// (Everything runs on the main actor, which is free while the operation waits for the network.)
func withDeadline<T>(
    _ limit: Duration,
    _ operation: @escaping () async throws -> T
) async throws -> T {
    try await withCheckedThrowingContinuation { continuation in
        var isFinished = false

        // A continuation must be resumed exactly once, so only the first result is used.
        func finish(_ result: Result<T, Error>) {
            guard !isFinished else { return }
            isFinished = true
            continuation.resume(with: result)
        }

        let timer = Task {
            try await Task.sleep(for: limit)
            finish(.failure(DeadlineError()))
        }
        Task {
            do {
                finish(.success(try await operation()))
            } catch {
                finish(.failure(error))
            }
            timer.cancel()
        }
    }
}
