import SwiftUI

/// A message split by the reply encoding thaali and khisso share: `box://` link lines, then the quoted message as
/// `> ` lines, one blank line, then the reply. `QuoteCard.blockquote` writes it.
struct ReplyQuote: Equatable {
    /// The link lines ahead of the quote, joined by newlines; empty when there are none or the message has no quote.
    let links: String
    /// The quoted words with each line's `> ` taken off; nil when the message quotes nothing.
    let quote: String?
    /// What follows the quote, or the whole message when it has none.
    let reply: String

    private static var linkLine: Regex<Substring> { /^!?\[(?:\\.|[^\]\\])*\]\(box:\/\/[^)\s]*\)$/ }

    /// Splits `content`. The quote is the run of `>` lines straight after the link lines and any blank lines, and must
    /// end at a blank line or the end of the text; a blockquote inside the reply is left alone.
    init(_ content: String) {
        let lines = content.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var index = 0
        while index < lines.count, lines[index].wholeMatch(of: Self.linkLine) != nil { index += 1 }
        let linkEnd = index
        while index < lines.count, lines[index].isEmpty { index += 1 }
        let quoteStart = index
        while index < lines.count, lines[index].hasPrefix(">") { index += 1 }
        guard index > quoteStart, index == lines.count || lines[index].isEmpty else {
            links = ""
            quote = nil
            reply = content
            return
        }
        links = lines[..<linkEnd].joined(separator: "\n")
        quote = lines[quoteStart..<index].map { $0.hasPrefix("> ") ? String($0.dropFirst(2)) : String($0.dropFirst(1)) }.joined(separator: "\n")
        reply = index < lines.count ? lines[(index + 1)...].joined(separator: "\n") : ""
    }

    /// The message's text without its quote: the links, then the reply.
    var body: String {
        links.isEmpty ? reply : reply.isEmpty ? links : links + "\n" + reply
    }
}

/// A reply's quote at the top of its bubble, as thaali's `QuoteBlock`: the arrow, then the quoted words in two lines on a
/// quiet card. Tapping it goes to the original message.
struct ReplyQuoteBlock: View {
    let text: String
    /// True inside Ankur's bubble, where the card is a lighter inset.
    let onBubble: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: Spacing.x2) {
                Image(systemName: "arrowshape.turn.up.left.fill")
                    .font(.caption.weight(.semibold))
                    .padding(.top, 2)
                Text(text)
                    .font(.footnote)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(Color.inkMuted)
            .padding(.horizontal, Spacing.x2)
            .padding(.vertical, Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((onBubble ? Color.bone : .sage).opacity(onBubble ? 0.55 : 0.1), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.chip, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reply to: \(text)")
        .accessibilityHint("Goes to the original message")
    }
}

/// A message being replied to, over the composer: who wrote it and its first
/// lines, with a button to drop it.
struct QuoteCard: View {
    let message: DurableMessage
    let author: String
    let dismiss: () -> Void

    /// How much of a message a quote carries.
    private static let quotedCharacters = 280

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.x2) {
            Image(systemName: "arrowshape.turn.up.left.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.sageText)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("Replying to \(author)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.sageText)
                Text(Agent.preview(message.content))
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.inkFaint)
                    .frame(width: 26, height: 26)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Don't quote")
        }
        .padding(.horizontal, Spacing.x3)
        .padding(.vertical, Spacing.x2)
        .frame(maxWidth: 680)
        .frostedBacking(.rect(cornerRadius: 18, style: .continuous))
        .glassEffect(.regular.tint(Color.bone.opacity(0.5)), in: .rect(cornerRadius: 18, style: .continuous))
    }

    /// `content`'s opening as a markdown blockquote, ahead of a reply.
    nonisolated static func blockquote(_ content: String) -> String {
        let text = content.count > quotedCharacters ? String(content.prefix(quotedCharacters)) + "…" : content
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n") + "\n\n"
    }
}

/// `markdown` as the text a reader sees: fence lines, heading and quote marks, emphasis and code
/// marks dropped, links and images kept as their text, and runs of blank lines folded to one.
func plainText(_ markdown: String) -> String {
    let lines = markdown.components(separatedBy: "\n")
        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
        .map { $0.replacing(/^\s*(#{1,6}\s+|>\s?)/, with: "") }
    return lines.joined(separator: "\n")
        .replacing(/!?\[([^\]]*)\]\([^)]*\)/) { String($0.output.1) }
        .replacing(/(\*\*|__)(.+?)\1/) { String($0.output.2) }
        .replacing(/\*([^*\n]+)\*/) { String($0.output.1) }
        .replacing(/`([^`\n]+)`/) { String($0.output.1) }
        .replacing(/\n{3,}/, with: "\n\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

extension Array where Element == DurableMessage {
    /// The messages a thread shows: no notices or utterances.
    var shown: [DurableMessage] { filter { $0.kind != .notice && $0.kind != .utterance } }
}
