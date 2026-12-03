import Foundation

/// POST /agents/:id/stop: the helper tasks Hath stopped, and each one it could not halt (`haltFailed`), which the stop toast
/// names.
struct StopResult: Decodable, Sendable, Hashable {
    /// A helper task Hath could not halt, and why.
    struct HaltFailure: Decodable, Sendable, Hashable {
        let task: String
        let error: String
    }

    let stoppedTasks: [String]
    let haltFailed: [HaltFailure]
}
