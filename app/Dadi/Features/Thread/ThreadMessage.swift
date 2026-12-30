import SwiftUI

/// One message in a thread, drawn from its row: the owner's words in a soft sage bubble, opening with the box links and the
/// quote they carry, with its time under it; or the agent's text running the full width, opened by its time (on a fading
/// line after another agent message: ``ThreadSpacing``). Both draw their words with ``MessageText``. No names: it is a
/// 1:1 chat. Holding a message lifts it with Copy, Copy as Markdown, Reply, Share and, for the agent's, Show activity.
/// While the thread is searched the words looked for are washed in sage, more strongly in the current match.
struct ThreadMessage: View, Equatable {
    let row: ThreadRow.Message
    /// The thread's search words, and whether this message is the match the search is on.
    var query = ""
    /// The match the search is on, when it is in this message.
    var current: FindMatch?
    /// Goes to the message a tapped quote was taken from.
    var reveal: (String) -> Void = { _ in }
    /// Quotes this message over the composer.
    var reply: () -> Void = {}
    /// Opens the agent's activity.
    var details: () -> Void = {}
    /// Set for the message on its way to Hath: quieter while it goes; when it failed, why, with Retry and Edit under it.
    var outgoing: Outgoing?

    /// How a message not yet in the thread stands.
    struct Outgoing: Equatable {
        /// Why it was not sent; nil while it is on its way.
        let failure: String?
        let retry: () -> Void
        let edit: () -> Void

        /// Equal on what it draws.
        nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.failure == rhs.failure }
    }

    /// Equal on what it draws.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row && lhs.outgoing == rhs.outgoing && lhs.query == rhs.query && lhs.current == rhs.current
    }

    @Environment(\.linkMenu) private var linkMenu

    /// The hold menu's sections.
    private var actions: [[HoldItem]] {
        let content = row.message.content
        return [
            [
                HoldItem(title: "Copy", symbol: "doc.on.doc") { UIPasteboard.general.string = plainText(content); Health.shared.say("Copied") },
                HoldItem(title: "Copy as Markdown", symbol: "doc.on.doc.fill") { UIPasteboard.general.string = content; Health.shared.say("Copied") },
            ],
            [HoldItem(title: "Reply", symbol: "arrowshape.turn.up.left", perform: reply), .share([content])],
            row.message.fromUser ? [] : [HoldItem(title: "Show activity", symbol: "clock.arrow.circlepath", perform: details)],
        ]
    }

    var body: some View {
        if row.message.fromUser {
            VStack(alignment: .trailing, spacing: Spacing.x1) {
                HoldCell(corner: Radius.panel, hugs: true, menu: outgoing == nil ? actions : [], spotMenu: linkMenu) {
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    ForEach(row.links) { link in
                        FileLinkView(link: link) { Text(link.name).font(.body) }
                    }
                    if let quote = row.quote { ReplyQuoteBlock(text: quote, onBubble: true) { reveal(quote) } }
                    if !row.blocks.isEmpty { MessageText(blocks: row.blocks, query: query, current: current) }
                }
                .padding(.horizontal, Spacing.x4)
                .padding(.vertical, Spacing.x3)
                .background(Color.sage.opacity(0.24), in: .rect(cornerRadius: Radius.panel, style: .continuous))
                }
                .opacity(outgoing != nil && outgoing?.failure == nil ? 0.6 : 1)
                if let failure = outgoing?.failure {
                    Text("Not sent: \(failure)").font(.caption).foregroundStyle(.lateInk).multilineTextAlignment(.trailing)
                    HStack(spacing: Spacing.x2) {
                        Button("Edit") { outgoing?.edit() }.buttonStyle(.glass)
                        Button("Retry") { outgoing?.retry() }.buttonStyle(.glass)
                    }
                    .font(.footnote.weight(.medium))
                } else if outgoing == nil {
                    time
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 56)
        } else {
            VStack(alignment: .leading, spacing: row.above) {
                HStack(spacing: Spacing.x2) {
                    time.fixedSize()
                    if case .line = row.opening {
                        LinearGradient(colors: [.threadLine, .threadLine.opacity(0)], startPoint: .leading, endPoint: UnitPoint(x: 0.85, y: 0.5))
                            .frame(maxWidth: ThreadSpacing.lineLength)
                            .frame(height: 1)
                            .accessibilityHidden(true)
                    }
                }
                HoldCell(menu: actions, spotMenu: linkMenu) { MessageText(blocks: row.blocks, query: query, current: current).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The message's time, under the owner's bubble and opening the agent's message; the day is the day mark's.
    private var time: some View {
        Text(row.message.createdAt, format: .dateTime.hour().minute())
            .font(.caption)
            .foregroundStyle(.inkMuted)
    }
}
