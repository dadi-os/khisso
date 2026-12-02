import Foundation

/// POST /agents/:id/stop: what Hath ended. `haltFailed` names each helper task it could not halt.
struct StopResult: Decodable, Sendable, Hashable {
    /// A helper task Hath could not halt, and why.
    struct HaltFailure: Decodable, Sendable, Hashable {
        let task: String
        let error: String
    }

    let endedRun: Bool
    let stoppedTasks: [String]
    let haltFailed: [HaltFailure]
}
