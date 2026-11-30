import Foundation

/// What the iPhone tells the watch: today's plan, the latest threads and the
/// box's health, small enough to send whole and keep on the watch.
struct WatchSnapshot: Codable, Sendable, Equatable {
    /// One timed plan on today's planner.
    struct Block: Codable, Sendable, Hashable, Identifiable {
        let id: String
        let title: String
        let startAt: Date
        let endAt: Date
        /// Ankur declined it: shown muted.
        let declined: Bool
    }

    /// One task on today's checklist.
    struct Task: Codable, Sendable, Hashable, Identifiable {
        let id: String
        let title: String
        let done: Bool
        let pastDue: Bool
        /// When it closes; nil when open-ended.
        let closesAt: Date?
    }

    /// One agent thread with what its agent is doing.
    struct Thread: Codable, Sendable, Hashable, Identifiable {
        /// What the agent's newest message to Ankur leaves open.
        enum Attention: String, Codable, Sendable, Hashable {
            case needsInput, blocked
        }

        let agentId: String
        let name: String
        /// The agent's latest message, or Ankur's when he spoke last.
        let lastMessage: String
        let lastAt: Date
        let fromUser: Bool
        /// The agent's catalogue icon key.
        let icon: String
        let state: AgentState
        /// What Hath says the agent is doing ("Reading piazza.com"); nil at rest.
        let activity: String?
        /// Set when the agent is parked on Ankur's answer or blocked.
        let attention: Attention?
        /// The agent's messages Ankur has not read.
        let unread: Int

        var id: String { agentId }
    }

    /// The box's modules: all healthy, or the ones down.
    struct Box: Codable, Sendable, Equatable {
        let down: [String]
    }

    let at: Date
    let today: [Block]
    /// Today's tasks not done, past due first, then the ones ticked.
    let tasks: [Task]
    let threads: [Thread]
    let box: Box
}

/// The watch's requests and the iPhone's answers over WatchConnectivity, as
/// property-list dictionaries keyed by these names.
enum WatchLink {
    /// The key naming what a message is.
    static let op = "op"
    static let snapshot = "snapshot"
    static let text = "text"
    static let agentId = "agentId"
    static let taskId = "taskId"
    static let done = "done"
    static let name = "name"
    static let error = "error"

    /// Watch to iPhone: send a fresh snapshot.
    static let refresh = "refresh"
    /// Watch to iPhone: hand `text` to the router.
    static let route = "route"
    /// Watch to iPhone: send `text` to `agentId`.
    static let reply = "reply"
    /// Watch to iPhone: set the task `taskId` done or not (`done`).
    static let tick = "tick"
    /// iPhone to watch: the router sent the words to `agentId`, named `name`, or failed with `error`.
    static let routed = "routed"

    /// How many open tasks the watch carries.
    static let taskLimit = 12
    /// How many threads the watch shows.
    static let threadLimit = 8
    /// The most of a message the watch keeps.
    static let messageLimit = 600

    static let encoder = JSONEncoder()
    static let decoder = JSONDecoder()
}
