import Foundation

/// ProseBlock is one block of an agent's text as the agent sheet draws it, read the way Thaali's popover reads agent text
/// (`Rich`, `CharterText`): a paragraph, a heading, a list item with its marker and depth, a quote or a code block, with its
/// inline Markdown (bold, italics, code, links) already parsed. Tables and math stay as their source text.
struct ProseBlock: Identifiable, Sendable, Equatable {
    /// What a block is.
    enum Kind: Sendable, Equatable {
        case paragraph
        case heading
        /// A list item: its marker ("•", "3.", "○" or "✓") and how deep it is nested, from 0.
        case item(marker: String, depth: Int)
        case quote
        case code
    }

    let id: Int
    let kind: Kind
    let text: AttributedString

    /// The blocks of `source`, line by line: a blank line ends a paragraph or an item, a line that starts no block of its own
    /// continues the one before it, and a fenced code block is kept as written. Pure, so it runs off the main thread.
    static func parse(_ source: String) -> [ProseBlock] {
        var blocks: [ProseBlock] = []
        var pending: (kind: Kind, lines: [String])?
        var code: [String]?

        func add(_ kind: Kind, _ text: AttributedString) {
            blocks.append(ProseBlock(id: blocks.count, kind: kind, text: text))
        }
        func flush() {
            guard let open = pending else { return }
            add(open.kind, inline(open.lines.joined(separator: " ")))
            pending = nil
        }

        for raw in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if code != nil {
                if trimmed.hasPrefix("```") {
                    add(.code, AttributedString(code!.joined(separator: "\n")))
                    code = nil
                } else {
                    code!.append(line)
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                code = []
            } else if trimmed.isEmpty || trimmed == "---" || trimmed == "***" {
                flush()
            } else if let heading = trimmed.firstMatch(of: #/^#{1,6}\s+(.+)$/#) {
                flush()
                add(.heading, inline(String(heading.output.1)))
            } else if let quote = trimmed.firstMatch(of: #/^>\s?(.*)$/#) {
                flush()
                add(.quote, inline(String(quote.output.1)))
            } else if let item = line.firstMatch(of: #/^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$/#) {
                flush()
                var text = String(item.output.3)
                var marker = item.output.2.first?.isNumber == true ? String(item.output.2.dropLast()) + "." : "•"
                if text.hasPrefix("[ ] ") { marker = "○"; text.removeFirst(4) }
                if text.lowercased().hasPrefix("[x] ") { marker = "✓"; text.removeFirst(4) }
                pending = (.item(marker: marker, depth: min(item.output.1.count / 2, 3)), [text])
            } else if pending != nil {
                pending!.lines.append(trimmed)
            } else {
                pending = (.paragraph, [trimmed])
            }
        }
        if let code { add(.code, AttributedString(code.joined(separator: "\n"))) }
        flush()
        return blocks
    }

    /// `text` with its inline Markdown parsed, bare links worded as the thread words them; the text as written if it does not parse.
    private static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        return (try? AttributedString(markdown: LinkFormat.normalize(text), options: options)) ?? AttributedString(text)
    }
}
