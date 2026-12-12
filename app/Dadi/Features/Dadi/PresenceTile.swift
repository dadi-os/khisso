import SwiftUI

/// PresenceTile is one pinned agent on the grid (an agent with replies Ankur has not read): its glass AgentTile (the busy mark on
/// its shoulder while it also works or waits), then its full name, never cut, wrapping as it must, and one line: what it is doing
/// while it works or waits (Hath's own sentence), else "N unread". No rings, badges or counts beyond that line. Custom because Apple has no agent presence mark.
struct PresenceTile: View {
    let entry: AgentEntry
    /// The tile's side, set by how many agents the grid holds.
    let side: CGFloat

    var body: some View {
        VStack(spacing: Spacing.x3) {
            AgentTile(icon: entry.icon, size: side)
                .overlay(alignment: .bottomTrailing) { if entry.isBusy { WorkingMark(waiting: entry.presence.state == .waiting).offset(x: Spacing.x2, y: Spacing.x2) } }
                    .frame(width: side, height: side * 1.08)

            VStack(spacing: 2) {
                Text(entry.name)
                    .font(side > 90 ? .subheadline.weight(.semibold) : .footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                line
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.words)
    }

    /// The line's words; a word joiner after each dot keeps a host ("gradescope.com") from being hyphenated across lines.
    private var words: String { entry.line.replacingOccurrences(of: ".", with: ".\u{2060}") }

    @ViewBuilder private var line: some View {
        Group {
            switch entry.presence.state {
            case .working:
                Text(words).foregroundStyle(Color.sageText)
            case .waiting:
                Text(words).foregroundStyle(Color.tideText)
            case .idle:
                Text(words).foregroundStyle(.secondary)
            }
        }
        .font(side > 90 ? .subheadline : .footnote)
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}
