import Foundation

/// RunCache holds each run's entries as Hath last read them, by run id, for the app's run, so a run opened again in a thread
/// reopened later draws at once and reads again behind it. It forgets everything past `limit`.
@MainActor
final class RunCache {
    /// The one cache every thread shares.
    static let shared = RunCache()

    /// How many runs' entries it holds before it starts again.
    private static let limit = 200

    /// Each run's entries, by run id.
    private(set) var details: [String: RunDetail] = [:]

    /// Keeps a run's entries.
    func keep(_ detail: RunDetail, for runId: String) {
        if details.count >= Self.limit { details.removeAll(keepingCapacity: true) }
        details[runId] = detail
    }
}
