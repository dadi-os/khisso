import SwiftUI

/// PresenceTile is one live agent on the Now grid: its glass AgentTile (the three flowing dots on its shoulder while it works), then its
/// full name, never cut, wrapping as it must, and the one line of what it does (its activity, Working, Waiting or "N unread"; a stopped agent is idle here).
/// No rings, dots, badges or counts: the line carries the state. Custom because Apple has no agent presence mark.
struct PresenceTile: View {
    let entry: AgentEntry
    /// The tile's side, set by how many agents the grid holds.
    let side: CGFloat
    /// Draws the name and line under the tile (the legend shows the tile alone).
    var showsName = true

    var body: some View {
        VStack(spacing: Spacing.x3) {
            AgentTile(icon: entry.icon, size: side)
                .overlay(alignment: .bottomTrailing) { if entry.presence.state == .working { WorkingMark().offset(x: Spacing.x2, y: Spacing.x2) } }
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
            case .stopped, .idle:
                Text(words).foregroundStyle(.secondary)
            }
        }
        .font(side > 90 ? .subheadline : .footnote)
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}
