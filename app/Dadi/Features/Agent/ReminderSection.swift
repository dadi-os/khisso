import SwiftUI

/// The agent's reminders as one card of the agent sheet, Reminders with its count: a plain row each, soonest first (a repeat
/// arrow before one that repeats; its name, then when it runs next and how it repeats), its next five until Show all, opening
/// its own popover (``ReminderSheet``), where it is cancelled. The agent changes its own; the card says how. Hidden once read
/// and empty.
struct ReminderSection: View {
    /// What the card is showing: its reminders once read, a placeholder while it loads, or why it failed.
    enum Feed: Equatable {
        case loading
        case failed(String)
        case ready([Reminder])
    }

    let feed: Feed
    /// Opens a reminder's popover.
    let open: (Reminder) -> Void
    /// Opens the agent's thread.
    let message: () -> Void
    let now: Date

    /// How many reminders the card lists, soonest first, until Show all.
    static let shortList = 5

    @State private var showingAll = false
    @ScaledMetric(relativeTo: .footnote) private var glyph: CGFloat = 18

    /// Whether the card is drawn at all: always while unread, else only while an active reminder is listed.
    static func shown(_ feed: Feed) -> Bool {
        guard case .ready(let reminders) = feed else { return true }
        return !ReminderFormat.listed(reminders).isEmpty
    }

    var body: some View {
        if Self.shown(feed) {
            switch feed {
            case .loading:
                PopoverCard(title: "Reminders") { SkeletonRows(count: 1, height: 44).padding(.vertical, Spacing.x1) }
            case .failed(let reason):
                PopoverCard(title: "Reminders") {
                    Text(reason).font(.footnote).foregroundStyle(.danger).textSelection(.enabled).frame(minHeight: 44)
                }
            case .ready(let reminders):
                let listed = ReminderFormat.listed(reminders)
                PopoverCard(title: "Reminders", count: "\(listed.count)") {
                    ForEach(showingAll ? listed : Array(listed.prefix(Self.shortList))) { reminder in
                        row(reminder)
                        Hairline()
                    }
                    if listed.count > Self.shortList {
                        Button { showingAll.toggle() } label: {
                            Text(showingAll ? "Show fewer" : "Show all \(listed.count)").font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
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

    private func row(_ reminder: Reminder) -> some View {
        let when = "\(RelativeAge.text(reminder.nextRunAt, now: now)) · \(ReminderFormat.cadence(reminder, now: now))"
        return Button { open(reminder) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                // A one-shot keeps the glyph's place hidden: a Color.clear here has no baseline and, aligned by its bottom to the
                // title's baseline, grew the row past its padding so its second line ran into the next row.
                Image(systemName: "repeat").font(.footnote).foregroundStyle(.sageDeep)
                    .opacity(ReminderFormat.repeats(reminder) ? 1 : 0)
                    .frame(width: glyph)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ReminderFormat.name(reminder)).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
                    Text(when).font(.subtext).foregroundStyle(.inkMuted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Spacing.x2)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReminderFormat.name(reminder))
        .accessibilityValue("\(RelativeAge.spoken(RelativeAge.text(reminder.nextRunAt, now: now))), \(ReminderFormat.spoken(reminder, now: now))")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the reminder")
        .accessibilityIdentifier("reminder-row")
    }
}
