import SwiftUI

/// The agent's charter as a card at the foot of its sheet, as Thaali's popover ends: shut it says how long it is, open it is
/// the whole text, parsed once and built only while open.
struct CharterRow: View, Equatable {
    /// The agent the charter is, which keys its parsed text.
    let agentId: String
    let charter: String

    /// Characters per token Hath measured for the model's text; a charter's size in tokens is its characters over this.
    private static let charsPerToken = 2.37

    @State private var open = false

    /// The charter's size as its row says it: "~1.2k tokens".
    static func size(_ charter: String) -> String {
        "~\(Self.compact(Int((Double(charter.count) / charsPerToken).rounded()))) tokens"
    }

    /// Equal when it is the same agent's same charter.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.agentId == rhs.agentId && lhs.charter == rhs.charter
    }

    var body: some View {
        PopoverCard {
            SheetDisclosure(open: open, toggle: { open.toggle() }) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    Image(systemName: "doc.text").font(.footnote).foregroundStyle(.sageDeep).accessibilityHidden(true)
                    Text("Charter").font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
                    Spacer(minLength: 0)
                    Text(Self.size(charter)).font(.caption).foregroundStyle(.inkMuted).monospacedDigit()
                }
            } content: {
                MessageText(blocks: MessageCache.shared.parsed("charter/\(agentId)", charter), compact: true)
            }
            .task(id: charter) { await MessageCache.shared.prepare([.init(key: "charter/\(agentId)", source: charter)]) }
        }
    }

    /// A count of thousands as `1.2k`, of millions as `3.4M`, below that the number.
    static func compact(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        return n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : String(n)
    }
}
