import SwiftUI

/// One wake of the timeline as a cheap summary row: why it began on the first line (in the late colour when it failed), when,
/// for how long and what it did on the second, its error under them, and its outcome at the trailing edge. Tapped, it opens on
/// its own to `content`, which is built only while it is open.
struct WakeRow<Content: View>: View {
    let wake: WakeSummary
    /// Why the wake began, in words.
    let reason: String
    /// Whether the wake shows its entries.
    let open: Bool
    /// The time the row's durations are measured to.
    let now: Date
    /// Opens or closes this wake alone.
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        SheetDisclosure(open: open, toggle: toggle, identifier: "wake-row") {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reason)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(wake.outcome == .failed ? Color.lateInk : .ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    let facts = WakeFormat.facts(wake, now: now)
                    Text(facts).font(.caption).foregroundStyle(.inkMuted).lineLimit(2).spokenAges(facts)
                    if let error = wake.error {
                        Text(error).font(.caption).foregroundStyle(.lateInk).lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                OutcomeWord(outcome: wake.outcome)
            }
        } content: {
            content()
        }
    }
}
