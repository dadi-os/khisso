import SwiftUI

/// AgentProse draws an agent's own text in the sheet (a turn's words, a routine's procedure, the charter) as Thaali's popover
/// does, at footnote size: paragraphs, headings, quotes, code, and list items with a hanging indent, the marker on the first
/// line's baseline and wrapped lines under the text rather than under the marker. The source is parsed once per `key`, off the
/// main thread, and kept in ``ProseCache``; until the parse lands the plain source stands in at the same size.
struct AgentProse: View {
    /// What the parse is kept under: the entry, routine or agent the text belongs to.
    let key: String
    let source: String

    @State private var blocks: [ProseBlock]?
    @ScaledMetric(relativeTo: .footnote) private var markerWidth: CGFloat = 10
    @ScaledMetric(relativeTo: .footnote) private var indent: CGFloat = 16

    init(key: String, source: String) {
        self.key = key
        self.source = source
        _blocks = State(initialValue: ProseCache.shared.blocks(key: key, source: source))
    }

    var body: some View {
        Group {
            if let blocks {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    ForEach(blocks) { row($0) }
                }
            } else {
                Text(source).font(.footnote).foregroundStyle(.ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
        .task(id: source) {
            if blocks == nil || ProseCache.shared.blocks(key: key, source: source) == nil {
                blocks = await ProseCache.shared.parse(key: key, source: source)
            }
        }
    }

    @ViewBuilder
    private func row(_ block: ProseBlock) -> some View {
        switch block.kind {
        case .paragraph:
            Text(block.text).font(.footnote).foregroundStyle(.ink)
        case .heading:
            Text(block.text).font(.footnote.weight(.semibold)).foregroundStyle(.ink).padding(.top, Spacing.x1)
        case .item(let marker, let depth):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Text(marker)
                    .font(marker == "•" ? .footnote.weight(.bold) : .footnote)
                    .foregroundStyle(marker == "•" ? Color.sageDeep : .inkMuted)
                    .monospacedDigit()
                    .frame(minWidth: markerWidth, alignment: .leading)
                Text(block.text).font(.footnote).foregroundStyle(.ink)
            }
            .padding(.leading, CGFloat(depth) * indent)
        case .quote:
            Text(block.text)
                .font(.footnote)
                .foregroundStyle(.inkMuted)
                .padding(.leading, Spacing.x3)
                .overlay(alignment: .leading) { Capsule().fill(Color.sageLine).frame(width: 2) }
        case .code:
            Text(block.text)
                .font(.caption.monospaced())
                .foregroundStyle(.ink)
                .padding(Spacing.x2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ink.opacity(0.04), in: .rect(cornerRadius: Radius.chip, style: .continuous))
        }
    }
}
