import SwiftUI

/// The agent's routines and reminders as a card of the agent sheet: a plain row each (its glyph, title and when it runs
/// next) that opens its own popover (``RoutineSheet``), where it is cancelled. There is no editor: a routine is its agent's to change, so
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
    /// Opens a routine's or reminder's popover.
    let open: (RoutineSheet.Item) -> Void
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
            PopoverCard(title: "Routines & reminders", count: countText) {
                switch feed {
                case .loading:
                    SkeletonRows(count: 1, height: 44).padding(.vertical, Spacing.x1)
                case .failed(let reason):
                    Text(reason).font(.footnote).foregroundStyle(.danger).textSelection(.enabled).frame(minHeight: 44)
                case .ready(let routines):
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(RoutineFormat.active(routines.routines)) { routine in
                            row(.routine(routine), when: "Next \(RelativeAge.text(routine.nextRunAt, now: now))")
                            Hairline()
                        }
                        ForEach(routines.reminders) { reminder in
                            row(.reminder(reminder), when: "Checks back \(RelativeAge.text(reminder.runAt, now: now))")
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

    private func row(_ item: RoutineSheet.Item, when: String) -> some View {
        Button { open(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Image(systemName: item.symbol).font(.footnote).foregroundStyle(.sageDeep).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                    Text(when).font(.caption).foregroundStyle(.inkMuted).spokenAges(when)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.inkFaint).accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.x2)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens it")
    }

    private var countText: String? {
        guard case .ready(let routines) = feed else { return nil }
        return Self.count(routines)
    }
}
