import SwiftUI

/// PresenceTile is one live agent on the Now grid: its glass AgentTile with the mark of its state (the lane mark on its shoulder
/// while it works, a still ring while it waits), its unread count on the right shoulder, a standing mark on the
/// left (Needs your input, Blocked), then its full name, never cut, wrapping as it must, and the one line of what it does.
/// Custom because Apple has no agent presence mark; the glass, symbols and text styles are the system's.
struct PresenceTile: View {
    let entry: AgentEntry
    /// The tile's side, set by how many agents the grid holds.
    let side: CGFloat
    /// Draws the name and line under the tile (the legend shows the tile alone).
    var showsName = true

    var body: some View {
        VStack(spacing: Spacing.x3) {
            AgentTile(name: entry.name, icon: entry.icon, size: side, glass: true)
                .overlay { waitRing }
                .overlay(alignment: .bottomTrailing) { if entry.presence.state == .working, !entry.overdue { WorkingMark(thinking: entry.isThinking).offset(x: Spacing.x2, y: Spacing.x2) } }
                .overlay(alignment: .topTrailing) { if entry.unread > 0 { UnreadBadge(count: entry.unread).offset(x: 7, y: -7) } }
                .overlay(alignment: .topLeading) { if let standing = entry.presence.standing { StandingBadge(kind: standing.kind, size: max(26, side * 0.32)).offset(x: -9, y: -9) } }
                    .frame(width: side, height: side * 1.08)

            if showsName {
                VStack(spacing: 2) {
                    Text(entry.name)
                        .font(side > 90 ? .subheadline.weight(.semibold) : .footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    line
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry.words)
    }

    /// The waiting state's still ring in tide; with the word Waiting it is the whole mark.
    @ViewBuilder private var waitRing: some View {
        if entry.presence.state == .waiting {
            RoundedRectangle(cornerRadius: AgentTile.corner(side) + Spacing.x1, style: .continuous).strokeBorder(Color.tide.opacity(0.85), lineWidth: 1.6).padding(-Spacing.x1)
        }
    }

    /// The line's words; a word joiner after each dot keeps a host ("gradescope.com") from being hyphenated across lines.
    private var words: String { entry.line.replacingOccurrences(of: ".", with: ".\u{2060}") }

    @ViewBuilder private var line: some View {
        Group {
            switch entry.presence.state {
            case .working where !entry.overdue:
                Text(words).minimumScaleFactor(0.85).foregroundStyle(Color.sageText)
            case .working:
                Text(words).minimumScaleFactor(0.85).foregroundStyle(Color.lateInk).fontWeight(.semibold)
            case .waiting:
                Text(words).minimumScaleFactor(0.85).foregroundStyle(Color.tideText)
            case .stopped, .idle:
                if let standing = entry.presence.standing {
                    Text(words).minimumScaleFactor(0.85).foregroundStyle(standing.kind == .blocked ? Color.lateInk : Color.tideText).fontWeight(.semibold)
                } else {
                    Text(words).minimumScaleFactor(0.85).foregroundStyle(.secondary)
                }
            }
        }
        .font(.caption)
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}
