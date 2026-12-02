import Foundation

/// What the app holds of an agent's model call in flight: its step, its whole thinking so far, when it began and the `seq` of
/// the event it came from (nil when it was seeded from a block's `in_flight`).
struct HeldThought: Sendable, Equatable, Hashable {
    let step: Int
    var text: String
    let startedAt: Date
    var seq: Int?
}

/// ThoughtStitcher keeps at most one thought per agent, as hath docs/thread-api.md (Live thinking) says: an `agent_thought`
/// with another step, or with `reset`, replaces what is held; one with the same step replaces it when its `seq` is higher.
/// `thinking` is the whole thinking so far, so any one event is enough. A block's `in_flight`, read on `work_changed`, sets
/// what is held (`seeded`), and none drops it.
enum ThoughtStitcher {
    /// What is held after `event`.
    static func next(_ held: HeldThought?, _ event: AgentThought) -> HeldThought {
        if let held, held.step == event.step, !event.reset, let seq = held.seq, seq >= event.seq { return held }
        let startedAt = held?.step == event.step && !event.reset ? held?.startedAt ?? event.at : event.at
        return HeldThought(step: event.step, text: event.thinking, startedAt: startedAt, seq: event.seq)
    }

    /// What is held once a block's `in_flight` is read: the call in flight as Hath has it, or nothing when none is.
    static func seeded(_ inFlight: WorkPage.InFlight?) -> HeldThought? {
        inFlight.map { HeldThought(step: $0.step, text: $0.thinking, startedAt: $0.startedAt, seq: nil) }
    }
}
