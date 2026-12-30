import Foundation

/// WorkWake is what started a work block (finished in the thread, or carried by the live pill) when the owner did not: a reminder firing, another agent's message, or one of Hath's
/// reports, read from the block's first entry only (Thaali's wake.ts; the rule is "Wake-cause line (Thaali and Khisso)" in
/// Thaali's README). Whatever the cause, it is one line directly above the block's pill and nowhere else: never under the
/// pill, never inside it. A block that follows the owner's own message was woken by it, and one whose first entries are on a
/// page not read yet is not known; neither has a line. Each block is read on its own, so consecutive wakes each carry theirs.
enum WorkWake: Equatable {
    case reminder(title: String?)
    case agent(String)
    case report(MessageKind, content: String)

    /// What woke `block`, or nil when the owner's message did (`afterOwner`) or its first entry is not held.
    static func of(_ block: WorkBlock, afterOwner: Bool) -> WorkWake? {
        guard !afterOwner, case .arrival(let first)? = block.entries.first, first.ord == 0 else { return nil }
        let message = first.message
        switch message.kind {
        case .reminder:
            let title = message.reminderTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .reminder(title: title.isEmpty ? nil : title)
        case .helperResult, .toolResult, .watch, .failure:
            return .report(message.kind!, content: message.content)
        case .message, .utterance, nil:
            return message.fromAgentId.map { .agent($0) }
        }
    }

    /// What woke `block` of `history`, or nil when the owner's message did or its first entries are on a page not read yet.
    static func of(_ block: WorkBlock, in history: ThreadHistory?) -> WorkWake? {
        guard let history, !history.isPartial(block) else { return nil }
        let after = block.after.flatMap { seq in history.messages.shown.first { $0.seq == seq } }
        return of(block, afterOwner: after?.fromUser == true)
    }

    /// Whether Hath stopped the agent's work: the line is then tinted (WorkFormat.failureTint).
    var isFailure: Bool {
        if case .report(.failure, _) = self { true } else { false }
    }

    /// The line above the pill: a reminder's title or "Reminder", "Woken by statement-helper" (the agent named by `name`),
    /// "Helper reported", "Tool result", "Wait timed out", or "Stopped: <reason>".
    func header(name: (String) -> String) -> String {
        switch self {
        case .reminder(let title): title ?? "Reminder"
        case .agent(let id): "Woken by \(name(id))"
        case .report(let kind, let content): kind == .failure ? "\(WorkFormat.reportWords(kind)): \(WorkFormat.failureReason(content))" : WorkFormat.reportWords(kind)
        }
    }

    /// The line as VoiceOver reads it: a reminder's title is said as a reminder's.
    func spoken(name: (String) -> String) -> String {
        if case .reminder = self { "Reminder: \(header(name: name))" } else { header(name: name) }
    }
}
