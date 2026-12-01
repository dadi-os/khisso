import SwiftUI

/// The agent's reminders and routines as two cards of the agent sheet, Reminders first (one-shot and soon, so never under a
/// long list of routines), then Routines, its next five until Show all; each titled with its count and shown only when it
/// holds something (routines apart from reminders, as Thaali's 139d3f9): a plain row each (its glyph,
/// title and when it runs next) that opens its own popover (``RoutineSheet``), where it is cancelled. There is no editor: a
/// routine is its agent's to change. The card is hidden once read and empty, and then there is no message footer either.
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
            switch feed {
            case .loading:
                PopoverCard(title: "Routines") { SkeletonRows(count: 1, height: 44).padding(.vertical, Spacing.x1) }
            case .failed(let reason):
                PopoverCard(title: "Routines") {
                    Text(reason).font(.footnote).foregroundStyle(.danger).textSelection(.enabled).frame(minHeight: 44)
                }
            case .ready(let routines):
                let active = RoutineFormat.active(routines.routines)
                if !routines.reminders.isEmpty {
                    PopoverCard(title: "Reminders", count: "\(routines.reminders.count)") {
                        ForEach(routines.reminders) { reminder in
                            row(.reminder(reminder), when: "Checks back \(RelativeAge.text(reminder.runAt, now: now))")
                            Hairline()
                        }
                        if active.isEmpty { footer }
                    }
                }
                if !active.isEmpty {
                    PopoverCard(title: "Routines", count: "\(active.count)") {
                        ForEach(showingAll ? active : Array(active.prefix(Self.shortList))) { routine in
                            row(.routine(routine), when: "Next \(RelativeAge.text(routine.nextRunAt, now: now))")
                            Hairline()
                        }
                        if active.count > Self.shortList {
                            Button { showingAll.toggle() } label: {
                                Text(showingAll ? "Show fewer" : "Show all \(active.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                        footer
                    }
                }
            }
        }
    }

    /// How many routines the card lists, soonest first, until Show all.
    static let shortList = 5

    @State private var showingAll = false

    /// The one way to change them: message the agent.
    private var footer: some View {
        Button(action: message) {
            Text("To change or add one, message the agent.").font(.caption).foregroundStyle(.sageDeep).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private func row(_ item: RoutineSheet.Item, when: String) -> some View {
        Button { open(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Image(systemName: item.symbol).font(.footnote).foregroundStyle(.sageDeep).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(item.symbol == "bell" ? 1 : 2).multilineTextAlignment(.leading)
                    Text(when).font(.subtext).foregroundStyle(.inkMuted).spokenAges(when)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Spacing.x2)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(item.symbol == "bell" ? "Opens the reminder" : "Opens the routine")
        .accessibilityIdentifier("routine-row")
    }

}
