import SwiftUI

/// The entries of an open wake, oldest to newest, under the clock time of each minute they share: messages as bubbles aligned
/// by direction, model turns as quiet blocks behind a rule, and Hath's own notes to the agent as dashed bubbles.
struct WakeEntryList: View {
    /// The agent whose wake it is; a truncated result is fetched under its id.
    let agentId: String
    /// The wake the entries belong to, which keys their parsed text.
    let wakeId: String
    /// The entries to draw, oldest first.
    let entries: [WakeEntry]
    /// Agents' names by id.
    let names: [String: String]
    /// Opens the sheet of the agent a message's counterpart names.
    let selectAgent: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            ForEach(WakeFormat.inMinutes(entries)) { group in
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    Text(group.clock).font(.caption2).monospacedDigit().foregroundStyle(.inkFaint)
                    ForEach(group.entries) { entry in
                        Group {
                            switch entry {
                            case .message(let message): MessageBubble(entry: message, names: names, selectAgent: selectAgent)
                            case .turn(let turn): TurnBlock(agentId: agentId, key: "\(wakeId)/\(turn.ord)", turn: turn)
                            }
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.25), value: entries.count)
    }
}

/// The step in flight's thinking as it streams, at the end of a running wake: a sage dot and the rolling text behind a rule,
/// growing in place until the step's turn is written.
struct LiveThinking: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.x3) {
            Rectangle().fill(Color.sageLine).frame(width: 1)
            VStack(alignment: .leading, spacing: Spacing.x1) {
                HStack(spacing: Spacing.x1) {
                    Circle().fill(Color.sage).frame(width: 6, height: 6)
                    Text("Thinking").font(.caption.weight(.semibold)).foregroundStyle(.sageText)
                }
                Text(text).font(.caption).italic().foregroundStyle(.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Thinking now: \(text)")
    }
}

/// One message of the wake: received at the left, sent at the right, under its counterpart's name.
private struct MessageBubble: View {
    let entry: WakeMessageEntry
    let names: [String: String]
    let selectAgent: (String) -> Void

    /// Characters past which a message folds until opened.
    private static let folded = 280

    @State private var open = false

    private var received: Bool { entry.direction == .received }
    /// Hath's own note to the agent, not something anyone wrote.
    private var note: Bool { entry.message.kind == .notice }
    private var counterpartId: String? { received ? entry.message.fromAgentId : entry.message.toAgentId }

    var body: some View {
        VStack(alignment: received ? .leading : .trailing, spacing: Spacing.x1) {
            HStack(spacing: 0) {
                if note {
                    Text("Note from hath")
                } else {
                    Text(received ? "From " : "To ")
                    AgentLink(agentId: counterpartId, name: counterpartId.map { names[$0] ?? $0 } ?? "Ankur", select: selectAgent)
                }
            }
            .font(.caption2)
            .foregroundStyle(.inkMuted)
            VStack(alignment: .leading, spacing: Spacing.x1) {
                Text(entry.message.content)
                    .font(.footnote)
                    .foregroundStyle(note ? Color.inkMuted : .ink)
                    .lineLimit(open ? nil : 5)
                    .textSelection(.enabled)
                if entry.message.content.count > Self.folded {
                    Button(open ? "Show less" : "Show more") { open.toggle() }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(minHeight: 32)
                }
            }
            .padding(.horizontal, Spacing.x3)
            .padding(.vertical, Spacing.x2)
            .background(note ? .clear : received ? Color.ink.opacity(0.05) : Color.boneRaised, in: .rect(cornerRadius: Radius.chip, style: .continuous))
            .overlay {
                if note {
                    RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Color.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                } else if !received {
                    RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: received ? .leading : .trailing)
        .accessibilityElement(children: .contain)
    }
}

/// One model turn behind a rule: what it said, its thinking behind its own disclosure, and a row per tool call.
private struct TurnBlock: View {
    let agentId: String
    /// What the turn's parsed text is kept under.
    let key: String
    let turn: WakeTurn

    @State private var thinkingOpen = false

    private var firstLine: String {
        turn.thinking?.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }.map(String.init) ?? ""
    }

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.x3) {
            Hairline(axis: .vertical)
            VStack(alignment: .leading, spacing: Spacing.x1) {
                if let text = turn.text {
                    AgentProse(key: key, source: text)
                }
                if let thinking = turn.thinking {
                    SheetDisclosure(open: thinkingOpen, toggle: { thinkingOpen.toggle() }, compact: true) {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                            Text("Thinking").font(.caption.weight(.semibold)).foregroundStyle(.ink)
                            if !thinkingOpen { Text(firstLine).font(.caption).italic().foregroundStyle(.inkMuted).lineLimit(1) }
                        }
                    } content: {
                        Text(thinking).font(.caption).foregroundStyle(.inkMuted).textSelection(.enabled)
                    }
                }
                ForEach(turn.calls) { call in
                    WakeCallRow(agentId: agentId, call: call)
                }
            }
        }
    }
}
