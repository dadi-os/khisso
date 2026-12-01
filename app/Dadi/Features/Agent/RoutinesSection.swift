import SwiftUI

/// The agent's routines and reminders in a card of the agent sheet, each a row that opens on its own. There is no editor: a routine is its agent's to change, so
/// the one control is Cancel, which asks once, in place. The card is hidden once read and empty, and then there is no
/// message footer either.
struct RoutinesSection: View {
    /// What the card is showing: its content once read, a placeholder while it loads, or why it failed.
    enum Feed: Equatable {
        case loading
        case failed(String)
        case ready(Routines)
    }

    let feed: Feed
    /// Cancels a routine; rejects with Hath's reason, which the row shows.
    let cancelRoutine: (String) async throws -> Void
    let cancelReminder: (String) async throws -> Void
    /// Opens the agent's thread.
    let message: () -> Void
    let now: Date

    /// Whether the card is drawn at all: always while unread, else only when something can be cancelled.
    static func shown(_ feed: Feed) -> Bool {
        guard case .ready(let routines) = feed else { return true }
        return !RoutineFormat.active(routines.routines).isEmpty || !routines.reminders.isEmpty
    }

    /// The card's count: "2 routines · 1 reminder".
    static func count(_ routines: Routines) -> String {
        [
            RoutineFormat.active(routines.routines).count,
            routines.reminders.count,
        ].enumerated().compactMap { index, n in
            n == 0 ? nil : "\(n) \(index == 0 ? (n == 1 ? "routine" : "routines") : (n == 1 ? "reminder" : "reminders"))"
        }
        .joined(separator: " · ")
    }

    var body: some View {
        if Self.shown(feed) {
            AgentSection(title: "Routines & reminders", count: countText) {
                switch feed {
                case .loading:
                    SkeletonRows(count: 1, height: 44).padding(.vertical, Spacing.x1)
                case .failed(let reason):
                    Text(reason).font(.footnote).foregroundStyle(.danger).textSelection(.enabled).frame(minHeight: 44)
                case .ready(let routines):
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(RoutineFormat.active(routines.routines)) { routine in
                            RoutineRow(key: routine.id, title: routine.title, detail: routine.procedure, cadence: RoutineFormat.cadence(routine), when: RoutineFormat.runs(routine, now: now), warning: "It will not run again.", confirm: "Cancel routine") {
                                try await cancelRoutine(routine.id)
                            }
                            Hairline()
                        }
                        ForEach(routines.reminders) { reminder in
                            RoutineRow(key: reminder.id, title: reminder.note, detail: nil, cadence: "Check back", when: RoutineFormat.reminderWhen(reminder), warning: "The agent will not be woken for it.", confirm: "Cancel reminder") {
                                try await cancelReminder(reminder.id)
                            }
                            Hairline()
                        }
                        Button(action: message) {
                            Text("To change or add one, message the agent.").font(.caption).foregroundStyle(.sageDeep).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var countText: String? {
        guard case .ready(let routines) = feed else { return nil }
        return Self.count(routines)
    }
}

/// One routine or reminder as a disclosure row: shut, its title, cadence and when it runs next; open, the whole procedure and
/// the one control, Cancel, which asks once in place.
private struct RoutineRow: View {
    /// The routine's or reminder's id, which keys its parsed procedure.
    let key: String
    let title: String
    /// A routine's procedure in full; nil for a reminder.
    let detail: String?
    let cadence: String
    let when: String
    /// What cancelling means, shown with the confirm.
    let warning: String
    let confirm: String
    let cancel: () async throws -> Void

    @State private var open = false
    @State private var confirming = false
    @State private var pending = false
    @State private var problem: String?
    @State private var cancelled = 0

    var body: some View {
        SheetDisclosure(open: open, toggle: { open.toggle() }) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Image(systemName: detail == nil ? "bell" : "clock.arrow.circlepath").font(.footnote).foregroundStyle(.sageDeep).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Text("\(cadence) · \(when)").font(.caption).foregroundStyle(.inkMuted).spokenAges("\(cadence) · \(when)")
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                if let detail { AgentProse(key: "routine/\(key)", source: detail) }
                if confirming {
                    HStack(spacing: Spacing.x2) {
                        Text(warning).font(.caption).foregroundStyle(.inkMuted)
                        Spacer(minLength: Spacing.x1)
                        Button(confirm, role: .destructive, action: run).buttonStyle(.bordered).disabled(pending)
                        Button("Keep") { confirming = false }.buttonStyle(.plain).foregroundStyle(.inkMuted).frame(minHeight: 44)
                    }
                    .controlSize(.small)
                } else {
                    Button { confirming = true } label: {
                        Text("Cancel").font(.footnote.weight(.semibold)).foregroundStyle(.inkMuted).frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel \(title)")
                }
                if let problem { Text(problem).font(.caption).foregroundStyle(.danger).textSelection(.enabled) }
            }
        }
        .sensoryFeedback(.done, trigger: cancelled)
    }

    private func run() {
        pending = true
        problem = nil
        Task {
            defer { pending = false }
            do {
                try await cancel()
                cancelled += 1
            } catch {
                problem = error.localizedDescription
                confirming = false
            }
        }
    }
}
