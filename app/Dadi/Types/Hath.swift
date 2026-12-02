import Foundation

/// GET /health: Hath's process liveness.
struct HathHealth: Decodable, Sendable {
    let status: String
    /// When this Hath process started; identifies the process, not chat history.
    let startedAt: Date
}

/// One human↔agent conversation from GET /threads.
struct ThreadSummary: Decodable, Sendable, Hashable, Identifiable {
    let agentId: String
    let agentName: String
    let lastMessage: String
    let lastAt: Date
    /// True when Ankur sent the last message.
    let fromUser: Bool
    /// The agent's messages to Ankur he has not read, on any device.
    var unread: Int
    /// The last message he has read here; nil until he reads the thread.
    var readSeq: Int?

    var id: String { agentId }
}

/// POST /agents/:id/read: where the thread's read mark now stands.
struct ThreadRead: Decodable, Sendable {
    let agentId: String
    let readSeq: Int
    let unread: Int
}

/// Body of POST /agents/:id/read.
struct ThreadReadRequest: Encodable, Sendable {
    let seq: Int
}

/// What a message is: `notice` is Hath's note to an agent, `reminder` a reminder firing (the agent to itself) and
/// `utterance` Ankur's words to the router.
enum MessageKind: String, Decodable, Sendable, Hashable {
    case message
    case notice
    case reminder
    case utterance
}

/// One durable message in a human thread, from GET /agents/:id/messages.
struct DurableMessage: Decodable, Sendable, Hashable, Identifiable {
    /// Hath's ordering of messages; also identifies a message across history and events.
    let seq: Int
    /// Nil when Ankur sent it.
    let fromAgentId: String?
    /// Nil when it was sent to Ankur.
    let toAgentId: String?
    let content: String
    /// Hath's own notes and reminder firings are not part of the thread; a message is `message` or absent.
    let kind: MessageKind?
    let createdAt: Date

    var id: Int { seq }
    var fromUser: Bool { fromAgentId == nil }
    /// Whether it is between Ankur and an agent (exactly one party is nil), as Hath's thread and read marks count it.
    /// The event stream also carries agent-to-agent messages, whose seq Hath refuses as a read mark.
    var inHumanThread: Bool { (fromAgentId == nil) != (toAgentId == nil) }
    /// Whether a thread shows it: a message, never Hath's note, a reminder firing or an utterance to the router.
    var conversational: Bool { kind == nil || kind == .message }
}

extension DurableMessage {
    private enum CodingKeys: String, CodingKey {
        case seq, fromAgentId, toAgentId, content, kind, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seq = try c.decode(Int.self, forKey: .seq)
        fromAgentId = try c.decodeIfPresent(String.self, forKey: .fromAgentId)
        toAgentId = try c.decodeIfPresent(String.self, forKey: .toAgentId)
        content = try c.decode(String.self, forKey: .content)
        kind = try c.decodeIfPresent(MessageKind.self, forKey: .kind)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }
}

/// One message the router sent to an agent as Ankur.
struct RoutedMessage: Decodable, Sendable, Hashable {
    let toAgentId: String
    let content: String
    let seq: Int
    let createdAt: Date
}

/// POST /router: every message the router sent, in order; may be empty.
struct PostRouterResponse: Decodable, Sendable {
    let messages: [RoutedMessage]
}

/// GET /router: the router runs in flight, none when it is idle.
struct RouterRuns: Decodable, Sendable {
    /// One router run in flight and when it began.
    struct Run: Decodable, Sendable, Hashable {
        let runId: String
        let at: Date
    }

    let running: [Run]
}

/// POST /messages: the delivered message.
struct PostMessageResponse: Decodable, Sendable {
    let toAgentId: String
    let content: String
    let seq: Int
    let createdAt: Date
}

/// Body of POST /router.
struct RouterRequest: Encodable, Sendable {
    let content: String
}

/// Body of POST /messages.
struct MessageRequest: Encodable, Sendable {
    let toAgentId: String
    let content: String
}

/// Where a run stands. `waiting` appears only on an agent's latest run, when the agent watches a task or agent.
enum RunOutcome: String, Decodable, Sendable, Hashable {
    case running
    case waiting
    case yielded
    case failed
}

/// What a run did, counted.
struct RunCounts: Decodable, Sendable, Hashable {
    let toolCalls: Int
    let messagesSent: Int
    let messagesReceived: Int

    private enum CodingKeys: String, CodingKey {
        case toolCalls = "tool_calls"
        case messagesSent = "messages_sent"
        case messagesReceived = "messages_received"
    }
}

extension Date {
    /// A time as Hath writes it: an ISO 8601 instant with or without fractional seconds. Some payloads and
    /// some carry whole seconds with an offset, the rest of Hath's payloads milliseconds.
    static func hathInstant(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle()))
    }
}

extension KeyedDecodingContainer {
    /// The instant at `key`, read with `Date.hathInstant`.
    func decodeInstant(forKey key: Key) throws -> Date {
        let text = try decode(String.self, forKey: key)
        guard let date = Date.hathInstant(text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "not an ISO 8601 date: \(text)")
        }
        return date
    }

    /// The instant at `key`, nil when absent or null.
    func decodeInstantIfPresent(forKey key: Key) throws -> Date? {
        try contains(key) && !(try decodeNil(forKey: key)) ? decodeInstant(forKey: key) : nil
    }
}

/// One `agent_thought` from Hath about a running run's step in flight, in either shape: today's `text`, the TAIL of the
/// step's thinking so far (at most 280 characters, a leading `…` when anything before it was left out), or the whole-text
/// contract (Thaali's README): `thinking`, the step's FULL thinking so far (newest 32 KB), with `seq` per step and `reset`
/// when a retried call starts again. `ThoughtStitcher` turns either into the text held.
struct RunThought: Sendable, Equatable, Hashable {
    let runId: String
    let step: Int
    let at: Date
    /// The tail of the step's thinking so far, when Hath sends one.
    var text: String?
    /// The step's whole thinking so far, when Hath sends it.
    var thinking: String?
    /// 1, 2, 3 per step, when Hath numbers its events.
    var seq: Int?
    /// True when a retried call starts the step's thinking again.
    var reset = false
}

/// One event from Hath's GET /events stream. Event types this app does not act on yet decode as `unhandled` so the stream
/// keeps going.
enum HathEvent: Decodable, Sendable, Equatable {
    /// A message entered a human thread.
    case message(agentId: String, message: DurableMessage)
    /// A run began: the agent's loop is working.
    case runStarted(agentId: String, runId: String)
    /// A running run did more (Hath sends its counts so far, which the thread reads again with the run).
    case runActivity(agentId: String, runId: String)
    /// A run ended; the agent is no longer working, and a failed one has a reason in its timeline.
    case runEnded(agentId: String, runId: String, outcome: RunOutcome)
    /// A reminder was set, changed, cancelled or fired; the lists read again.
    case schedulesChanged
    /// A router run began; its `runId` ties it to its finish or failure, and runs can overlap.
    case routerStarted(runId: String)
    case routerFinished(runId: String)
    case routerFailed(runId: String, message: String)
    /// Ankur read an agent's thread through `readSeq`, on this device or another.
    case threadRead(agentId: String, readSeq: Int, unread: Int)
    /// Hath recomputed what an agent is doing; sent only when it changed, at most once a second per agent.
    case agentPresence(agentId: String, presence: Presence)
    /// The tail of the thinking of a running run's step in flight, as Dwar streams it; `step` is the step's number.
    case agentThought(agentId: String, thought: RunThought)
    case unhandled(type: String)

    private enum Keys: String, CodingKey {
        case type, agentId, fromAgentId, toAgentId, content, seq, kind, at, message, readSeq, unread, runId, outcome, presence, step, text, thinking, reset
    }

    /// The counts as the stream's snake-case decoder hands them over.

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let type = try c.decode(String.self, forKey: .type)
        switch type {
        case "message":
            let seq = try c.decode(Int.self, forKey: .seq)
            let agentId = try c.decode(String.self, forKey: .agentId)
            self = .message(agentId: agentId, message: DurableMessage(
                seq: seq,
                fromAgentId: try c.decodeIfPresent(String.self, forKey: .fromAgentId),
                toAgentId: try c.decodeIfPresent(String.self, forKey: .toAgentId),
                content: try c.decode(String.self, forKey: .content),
                kind: try c.decodeIfPresent(MessageKind.self, forKey: .kind),
                createdAt: try c.decode(Date.self, forKey: .at)
            ))
        case "run_started":
            self = .runStarted(agentId: try c.decode(String.self, forKey: .agentId), runId: try c.decode(String.self, forKey: .runId))
        case "run_activity":
            self = .runActivity(agentId: try c.decode(String.self, forKey: .agentId), runId: try c.decode(String.self, forKey: .runId))
        case "run_ended":
            self = .runEnded(agentId: try c.decode(String.self, forKey: .agentId), runId: try c.decode(String.self, forKey: .runId), outcome: try c.decode(RunOutcome.self, forKey: .outcome))
        case "schedules_changed":
            self = .schedulesChanged
        case "router_started":
            self = .routerStarted(runId: try c.decode(String.self, forKey: .runId))
        case "router_finished":
            self = .routerFinished(runId: try c.decode(String.self, forKey: .runId))
        case "router_failed":
            self = .routerFailed(runId: try c.decode(String.self, forKey: .runId), message: try c.decode(String.self, forKey: .message))
        case "thread_read":
            self = .threadRead(
                agentId: try c.decode(String.self, forKey: .agentId),
                readSeq: try c.decode(Int.self, forKey: .readSeq),
                unread: try c.decode(Int.self, forKey: .unread)
            )
        case "agent_presence":
            self = .agentPresence(agentId: try c.decode(String.self, forKey: .agentId), presence: try c.decode(Presence.self, forKey: .presence))
        case "agent_thought":
            self = .agentThought(agentId: try c.decode(String.self, forKey: .agentId), thought: RunThought(
                runId: try c.decode(String.self, forKey: .runId),
                step: try c.decode(Int.self, forKey: .step),
                at: try c.decode(Date.self, forKey: .at),
                text: try c.decodeIfPresent(String.self, forKey: .text),
                thinking: try c.decodeIfPresent(String.self, forKey: .thinking),
                seq: try c.decodeIfPresent(Int.self, forKey: .seq),
                reset: try c.decodeIfPresent(Bool.self, forKey: .reset) ?? false
            ))
        default:
            self = .unhandled(type: type)
        }
    }
}

/// One agent from GET /agents: the flat roster, each naming the agent that
/// made it.
struct AgentRecord: Decodable, Sendable, Hashable, Identifiable {
    /// The browser and terminal tasks an agent owns or last steered, most recently active first.
    struct Sessions: Decodable, Sendable, Hashable {
        /// One helper task, by its address.
        struct Task: Decodable, Sendable, Hashable {
            /// The task's address, such as `task/browser/3`.
            let id: String
        }

        let tasks: [Task]
    }

    let id: String
    let name: String
    /// The agent's own choice from Hath's icon catalogue (`GET /icons`), a key such as `graduation-cap`; always set.
    let icon: String
    let systemPrompt: String
    /// Nil for a top-level agent.
    let parentAgentId: String?
    /// False once retired.
    let active: Bool
    /// What Hath says the agent is doing; moved by `agent_presence` between reads.
    var presence: Presence
    let sessions: Sessions
    let createdAt: Date
    let updatedAt: Date
}
