import SwiftUI

/// One message in a thread: Ankur's words in a soft sage bubble, opening with the box links and the quote they carry, with
/// its time under it; or the agent's text running the full width as markdown, opened by its time (on a fading line, midway
/// from the agent message before it: ThreadSpacing). No names: it is a 1:1 chat. Holding either lifts it in place with its
/// actions in the system context menu.
struct ThreadMessage: View {
    let message: DurableMessage
    /// How an agent message opens (its time, alone or on the separator line); nil for Ankur's bubbles.
    var opening: ThreadSpacing.Opening?
    /// The thread search's words while it is open, empty otherwise; matches are washed in the text.
    var query = ""
    /// Whether this message holds the search's current match, which is washed more strongly.
    var current = false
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
                if !opening.links.isEmpty || parts.quote != nil || !opening.rest.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.x2) {
                        if !opening.links.isEmpty {
                            VStack(alignment: .leading, spacing: Spacing.x1) {
                                ForEach(Array(opening.links.enumerated()), id: \.offset) { _, link in
                                    FileLink(link: link, ink: .sageText) { Text(link.name).font(.body) }
                                }
                            }
                        }
                        if let quote = parts.quote {
                            ReplyQuoteBlock(text: quote, onBubble: true) { reveal(quote) }
                        }
                        if !opening.rest.isEmpty {
                            Text(ThreadMessage.marked(InlineMarkdown.attributed(opening.rest), query, current))
                                .font(.body)
                                .foregroundStyle(.ink)
                                .tint(.sageText)
                        }
                    }
                    .padding(.horizontal, Spacing.x4)
                    .padding(.vertical, Spacing.x3)
                    .background(Color.sage.opacity(0.24), in: .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.panel, style: .continuous))
                    .contextMenu { actions }
                }
                time(message)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 56)
        } else {
            VStack(alignment: .leading, spacing: opening.map { if case .line(let gap) = $0 { gap } else { ThreadSpacing.gap } } ?? 0) {
                if let opening { head(opening) }
                Group {
                    if searched { Text(ThreadMessage.marked(Self.searchable(message.content), query, current)).font(.body).foregroundStyle(.ink) }
                    else { AgentMarkdown(source: message.content, selectable: false) }
                }
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                    .contextMenu { actions } preview: { preview }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Whether the open search finds its words in this message, which then draws its text with the matches washed.
    private var searched: Bool {
        !query.isEmpty && plainText(message.content).range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// The agent's markdown as styled text that keeps its line breaks, for washing matches in (MarkdownView has no way to mark
    /// a range): bold, italics, code and links stay; lists and tables read as their source lines while the search is open.
    static func searchable(_ markdown: String) -> AttributedString {
        (try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(markdown)
    }

    /// `text` with every occurrence of `query` washed in sage, more strongly in the current match.
    static func marked(_ text: AttributedString, _ query: String, _ current: Bool) -> AttributedString {
        guard !query.isEmpty else { return text }
        var out = text
        var from = out.startIndex
        while from < out.endIndex, let found = out[from...].range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            out[found].backgroundColor = Color.sage.opacity(current ? 0.55 : 0.28)
            from = found.upperBound
        }
        return out
    }

    /// What opens an agent message: its time, and after another agent message a 1 pt line fading out to the right of it.
    private func head(_ opening: ThreadSpacing.Opening) -> some View {
        HStack(spacing: Spacing.x2) {
            time(message).fixedSize()
            if case .line = opening {
                LinearGradient(colors: [.threadLine, .threadLine.opacity(0)], startPoint: .leading, endPoint: UnitPoint(x: 0.85, y: 0.5))
                    .frame(maxWidth: ThreadSpacing.lineLength)
                    .frame(height: 1)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// A message's time, under Ankur's bubble and opening the agent's message; the day is the day mark's.
    private func time(_ message: DurableMessage) -> some View {
        Text(message.createdAt, format: .dateTime.hour().minute())
            .font(.caption)
            .foregroundStyle(.inkMuted)
    }
}
