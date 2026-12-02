import Foundation

/// What the app holds of a running wake's step in flight: its thinking so far, append-only.
struct HeldThought: Sendable, Equatable, Hashable {
    let wakeId: String
    let step: Int
    /// The step's thinking so far; text once held is never dropped or replaced by less.
    var text: String
    /// When the step's first thought came.
    let startedAt: Date
    /// The `seq` of the newest event, when Hath numbers them.
    var seq: Int?
}

/// ThoughtStitcher builds a step's whole thinking from Hath's `agent_thought` events, as Thaali's `shared/lib/thought.ts`
/// does. Today Hath sends, at most once a second, the TAIL of the step's thinking so far (280 characters at most, a leading
/// `…` when anything before it was cut); successive tails overlap, so each is laid over the end of what is held at the longest
/// overlap (16 characters at least, so a common short word never joins two tails), and when more was written between two
/// events than a tail holds it is appended after a `…` marking the gap. Under the whole-text contract `thinking` (the step's
/// full text so far, with `seq`) replaces what is held when it is newer and no shorter. A new step, another wake or `reset`
/// starts again. What is held is capped at the newest 32 KB.
enum ThoughtStitcher {
    /// The fewest characters two tails must share to be taken as overlapping.
    static let minimumOverlap = 16
    /// What marks text the app never saw between two tails.
    static let gap = " … "
    /// The most characters held, keeping the newest, as Hath caps `thinking`.
    static let cap = 32 * 1024

    /// What is held after `event`.
    static func next(_ held: HeldThought?, _ event: WakeThought) -> HeldThought {
        let fresh = held == nil || held?.wakeId != event.wakeId || held?.step != event.step || event.reset
        var base = fresh ? HeldThought(wakeId: event.wakeId, step: event.step, text: "", startedAt: event.at, seq: nil) : held!
        if let seq = event.seq, let last = base.seq, seq <= last { return base }
        if let thinking = event.thinking {
            if thinking.count >= base.text.count { base.text = thinking }
        } else if let tail = event.text {
            base.text = stitch(base.text, tail)
        }
        base.seq = event.seq ?? base.seq
        if base.text.count > cap { base.text = String(base.text.suffix(cap)) }
        return base
    }

    /// What is held when a running wake is read with its `in_flight` step: its whole thinking, unless more is already held.
    static func seeded(_ held: HeldThought?, wakeId: String, step: Int, thinking: String, startedAt: Date) -> HeldThought {
        if let held, held.wakeId == wakeId, held.step == step, held.text.count >= thinking.count { return held }
        return HeldThought(wakeId: wakeId, step: step, text: String(thinking.suffix(cap)), startedAt: startedAt, seq: held?.step == step ? held?.seq : nil)
    }

    /// `held` with `tail` laid over its end at the longest overlap, or after the gap marker when they do not overlap.
    static func stitch(_ held: String, _ tail: String) -> String {
        let cut = tail.hasPrefix("…")
        let piece = cut ? String(tail.dropFirst()) : tail
        if held.isEmpty { return tail }
        if !cut, piece.hasPrefix(held.hasPrefix("…") ? String(held.dropFirst()) : held) { return piece }
        if held.contains(piece) { return held }
        let heldChars = Array(held)
        let pieceChars = Array(piece)
        let shortest = min(minimumOverlap, pieceChars.count)
        var at = max(0, heldChars.count - pieceChars.count)
        while at <= heldChars.count - shortest {
            let end = heldChars[at...]
            if pieceChars.starts(with: end) { return String(heldChars[..<at]) + piece }
            at += 1
        }
        return held + gap + piece
    }
}
