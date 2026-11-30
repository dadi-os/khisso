import SwiftUI

/// PresenceTile is one live agent on the Now grid: its glass AgentTile with the mark of its state (the lane mark on its shoulder
/// while it works, a still ring while it waits), then its full name, never cut, wrapping as it must, with a small sage dot
/// before it while replies are unread, and the one line of what it does. No badges or counts on the tile.
/// Custom because Apple has no agent presence mark; the glass, symbols and text styles are the system's.
struct PresenceTile: View {
    let entry: AgentEntry
    /// The tile's side, set by how many agents the grid holds.
    let side: CGFloat
    /// Draws the name and line under the tile (the legend shows the tile alone).
    var showsName = true

    var body: some View {
        VStack(spacing: Spacing.x3) {
            AgentTile(icon: entry.icon, size: side, interactive: true)
                .overlay { waitRing }
                .overlay(alignment: .bottomTrailing) { if entry.presence.state == .working, !entry.overdue { WorkingMark(thinking: entry.isThinking).offset(x: Spacing.x2, y: Spacing.x2) } }
                    .frame(width: side, height: side * 1.08)

            if showsName {
                VStack(spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                        if entry.unread > 0 { Circle().fill(Color.sage).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] } }
                        Text(entry.name)
                            .font(side > 90 ? .subheadline.weight(.semibold) : .footnote.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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
                Text(words).minimumScaleFactor(0.85).foregroundStyle(.secondary)
            }
        }
        .font(side > 90 ? .subheadline : .footnote)
        .multilineTextAlignment(.center)
        .lineLimit(1)
    }
}
