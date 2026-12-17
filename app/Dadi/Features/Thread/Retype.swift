import Foundation

/// Retype is how a pill that changes what it says rewrites its one line (Thaali's Retype.tsx): after a beat the old words
/// ("working") are rubbed out from the end, a character at a time, and the new ones ("Worked for 3m · 6 tool calls") typed
/// in, so the live pill landing in the thread as its block reads as one line rewritten and not as two pills swapped.
/// Reduce Motion shows the new words at once (the caller does not play it).
enum Retype {
    /// One moment of the rewrite: what the line says, and how long after the frame before it.
    struct Frame: Equatable {
        let text: String
        let after: Duration
        /// True while the old words are still being rubbed out.
        let erasing: Bool
    }

    /// The beat before the first character goes.
    static let beat: Duration = .milliseconds(140)
    /// The time a character takes to go.
    static let erase: Duration = .milliseconds(16)
    /// The longest the whole typing of the new words takes, in milliseconds.
    static let typing = 520

    /// The frames that rewrite `old` into `new`, in order, ending on `new`; none when they are the same.
    static func frames(from old: String, to new: String) -> [Frame] {
        guard old != new else { return [] }
        let going = old.indices.reversed().enumerated().map { step, index in
            Frame(text: String(old[..<index]), after: step == 0 ? beat : erase, erasing: true)
        }
        let each = Duration.milliseconds(max(6, min(24, typing / max(1, new.count))))
        let coming = new.indices.map { Frame(text: String(new[...$0]), after: each, erasing: false) }
        return going + coming
    }
}
