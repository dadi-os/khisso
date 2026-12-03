import Foundation

/// WorkWake is what started a finished work block when Ankur did not: a reminder firing, another agent's message, or Hath's
/// notice, read from the block's first entry (Thaali's wake.ts). A reminder is a marker above the block's pill with its title;
/// an agent or Hath is a faint "Woken by" line under it. A block that follows Ankur's own message was woken by it, and one
/// whose first entries are on a page not read yet is not known; neither has a wake.
enum WorkWake: Equatable {
    case reminder(title: String?)
    case agent(String)
    case notice

    /// What woke `block`, or nil when Ankur's message did (`afterAnkur`) or its first entry is not held.
    static func of(_ block: WorkBlock, afterAnkur: Bool) -> WorkWake? {
        guard !afterAnkur, case .arrival(let first)? = block.entries.first, first.ord == 0 else { return nil }
        let message = first.message
        switch message.kind {
        case .reminder:
            let title = message.reminderTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return .reminder(title: title.isEmpty ? nil : title)
        case .notice:
            return .notice
        default:
            return message.fromAgentId.map { .agent($0) }
        }
    }

    /// The reminder marker's words, its title or "Reminder"; nil for any other wake.
    var marker: String? {
        if case .reminder(let title) = self { title ?? "Reminder" } else { nil }
    }

    /// The faint line under the pill, "Woken by statement-helper" or "Woken by Hath", the agent named by `name`; nil for a reminder.
    func line(name: (String) -> String) -> String? {
        switch self {
        case .agent(let id): "Woken by \(name(id))"
        case .notice: "Woken by Hath"
        case .reminder: nil
        }
    }
}
