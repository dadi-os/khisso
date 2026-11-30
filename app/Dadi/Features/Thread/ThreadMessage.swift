import SwiftUI

/// One message in a thread: Ankur's words in a sage bubble, with the files and quote they carry, or the agent's text running
/// the full width as markdown with its time and, on its newest message, what it leaves open. Holding either lifts it in
/// place with its actions in the system context menu.
struct ThreadMessage: View {
    let message: DurableMessage
    /// True for the first message of a run from one side, which gets the room above and, for the agent, its name.
    let opensGroup: Bool
    let agentName: String
    /// What the agent's newest message leaves open, for the tag on that message.
    let standing: Standing?
    /// Scrolls to the message a tapped reply quote led to.
    let reveal: (String) -> Void
    /// Quotes this message in the composer.
    let reply: () -> Void
    /// Opens the agent's sheet, where its activity is.
    let details: () -> Void

    /// The agent text's width, which its lifted preview keeps.
    @State private var width: CGFloat = 360

    /// The agent's message as holding it lifts it: on the page's own surface (plain text lifted alone shows the thread through
    /// it), at its width in the thread, its first screenful when it is long, as Messages lifts a long bubble.
    private var preview: some View {
        AgentMarkdown(source: message.content, selectable: false)
            .frame(width: width, alignment: .leading)
            .padding(Spacing.x4)
            .frame(maxHeight: 460, alignment: .top)
            .clipped()
            .background(Color(.systemBackground))
    }

    /// What holding a message offers.
    @ViewBuilder
    private var actions: some View {
        Button { UIPasteboard.general.string = plainText(message.content) } label: { Label("Copy", systemImage: "doc.on.doc") }
        Button { UIPasteboard.general.string = message.content } label: { Label("Copy as Markdown", systemImage: "doc.on.doc.fill") }
        Button { reply() } label: { Label("Reply", systemImage: "arrowshape.turn.up.left") }
        ShareLink(item: message.content) { Label("Share", systemImage: "square.and.arrow.up") }
        if !message.fromUser {
            Button(action: details) { Label("Show activity", systemImage: "clock.arrow.circlepath") }
        }
    }

    @ViewBuilder
    var body: some View {
        if message.fromUser {
            let parts = ReplyQuote(message.content)
            let opening = BoxLink.leading(in: parts.body)
            VStack(alignment: .trailing, spacing: Spacing.x1) {
                ForEach(Array(opening.links.enumerated()), id: \.offset) { _, link in
                    FileChip(link: link) { Text(link.name).font(.footnote.weight(.medium)).foregroundStyle(.ink).lineLimit(1) }
                }
                if parts.quote != nil || !opening.rest.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.x2) {
                        if let quote = parts.quote {
                            ReplyQuoteBlock(text: quote, onSage: true) { reveal(quote) }
                        }
                        if !opening.rest.isEmpty {
                            Text(InlineMarkdown.attributed(opening.rest))
                                .font(.body)
                                .foregroundStyle(.bone)
                                .tint(.bone)
                        }
                    }
                    .padding(.horizontal, Spacing.x4)
                    .padding(.vertical, Spacing.x2 + Spacing.x1 / 2)
                    .background(Color.sageDeep.gradient, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contextMenu { actions }
                }
                time(message)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 56)
            .padding(.top, opensGroup ? Spacing.x5 : Spacing.x3)
        } else {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                if opensGroup {
                    Text(agentName).font(.footnote.weight(.semibold)).foregroundStyle(.inkMuted)
                }
                AgentMarkdown(source: message.content, selectable: false)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    .contextMenu { actions } preview: { preview }
                HStack(spacing: Spacing.x2) {
                    time(message)
                    if let tag = standingTag(message) { tag }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, opensGroup ? Spacing.x6 : Spacing.x4)
        }
    }

    /// The tag on the agent's newest message when it is parked on Ankur's answer or blocked.
    private func standingTag(_ message: DurableMessage) -> Text? {
        guard let standing, standing.seq == message.seq else { return nil }
        let blocked = standing.kind == .blocked
        return Text(blocked ? "Blocked" : "Needs your input")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(blocked ? Color.lateInk : Color.tideText)
    }

    /// A message's time under it, as thaali marks each message, so one message
    /// is easy to tell from the next.
    private func time(_ message: DurableMessage) -> some View {
        Text(message.createdAt, format: .dateTime.hour().minute())
            .font(.caption2)
            .foregroundStyle(.inkFaint)
    }
}
