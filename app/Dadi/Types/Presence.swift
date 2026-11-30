import Foundation

/// What Hath says an agent is doing (`presence` on every agent record, and the `agent_presence` event): its state, one
/// sentence of what is in flight or what it waits on, the targets of its wait, what its newest message leaves open, and
/// since when. Computed by Hath without a model; `GET /agents` is authoritative.
struct Presence: Decodable, Sendable, Hashable {
    /// One thing a waiting agent watches: a helper task, with its status and the host of its page as Nas last reported
    /// them, or another agent.
    struct Target: Decodable, Sendable, Hashable {
        /// Whether the target is a helper task or an agent.
        enum Kind: String, Decodable, Sendable, Hashable {
            case helper, agent
        }

        let kind: Kind
        /// The helper's address (`task/browser/3f2a`); nil for an agent.
        let task: String?
        /// `browser` or `terminal`; nil for an agent.
        let helper: String?
        /// The helper's Nas status; nil once Nas no longer lists it.
        let status: String?
        /// The hostname of the helper's page; nil when unknown or not a URL.
        let host: String?
        /// The watched agent; nil for a helper.
        let agentId: String?

        /// The target in words: "a browser helper (piazza.com)", or the agent by name.
        func words(nameOf: (String) -> String) -> String {
            switch kind {
            case .agent: return nameOf(agentId ?? "")
            case .helper: return "a \(helper ?? "browser") helper" + (host.map { " (\($0))" } ?? "")
            }
        }
    }

    let state: AgentState
    /// What is in flight while working (`Thinking`, `Reading piazza.com`), or `Waiting on …`; nil when stopped or idle,
    /// and before a run's first call.
    let activity: String?
    /// The wait's targets in stored order; empty unless waiting.
    let waitingOn: [Target]
    /// What the newest message to Ankur leaves open; independent of the state.
    let standing: Standing?
    /// When the state began: the lock, the stop, the watch; nil when idle.
    let since: Date?

    /// An agent at rest with nothing open.
    static let quiet = Presence(state: .idle, activity: nil, waitingOn: [], standing: nil, since: nil)

    private enum CodingKeys: String, CodingKey { case state, activity, waitingOn, standing, since }

    init(state: AgentState, activity: String?, waitingOn: [Target], standing: Standing?, since: Date?) {
        self.state = state
        self.activity = activity
        self.waitingOn = waitingOn
        self.standing = standing
        self.since = since
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decode(AgentState.self, forKey: .state)
        activity = try c.decodeIfPresent(String.self, forKey: .activity)
        waitingOn = try c.decode([Target].self, forKey: .waitingOn)
        standing = try c.decodeIfPresent(Standing.self, forKey: .standing)
        since = try c.decodeInstantIfPresent(forKey: .since)
    }
}
