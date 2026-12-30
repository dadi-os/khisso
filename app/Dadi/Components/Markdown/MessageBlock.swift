import Markdown
import SwiftUI

/// MessageSpan is a run of a block's inline text: styled words (bold, italics, code, strikethrough and links already on
/// them), a piece of inline math as its TeX, or the glyph that stands before a link's words.
enum MessageSpan: Sendable, Equatable {
    case text(AttributedString)
    case math(String)
    case glyph(LinkGlyph)
}

/// LinkGlyph is what a link in a message points at, which picks the small quiet glyph before its words (thaali's
/// `.chat-link__glyph`): a page on the web, a file or folder on the box, an agent, or a tab.
enum LinkGlyph: Sendable, Equatable {
    case web
    case file(path: String, folder: Bool)
    case agent(String)
    case tab(String)

    /// What `url` points at; nil for a target that is none of these, whose link has no glyph.
    init?(_ url: URL) {
        let href = url.absoluteString
        if let link = FileLink(href: href) { self = .file(path: link.path, folder: link.folder) }
        else if let link = TabLink(href: href) { self = .tab(link.id) }
        else if let link = AgentLink(href: href) { self = .agent(link.id) }
        else if LinkFormat.parseHTTP(href) != nil { self = .web }
        else { return nil }
    }
}

/// MessageBlock is one block of a message's Markdown, ready to draw without any more reading of its source: a paragraph, a
/// heading, a list item, code, a table, display math, an image or a rule. Lists and quotes are flattened: a block carries how
/// deep it is nested and whether it is quoted, so a message is one flat column of blocks whose heights add up.
struct MessageBlock: Identifiable, Sendable, Equatable {
    /// What a block is.
    enum Kind: Sendable, Equatable {
        case paragraph([MessageSpan])
        case heading(level: Int, [MessageSpan])
        /// A list item's first paragraph with its marker: "•", "3.", "○" or "✓".
        case item(marker: String, [MessageSpan])
        /// Code as written, with its colours for light and dark when its language is known.
        case code(String, language: String?, colored: CodeColors.Pair?)
        case table(header: [[MessageSpan]], rows: [[[MessageSpan]]])
        /// Display math, as its TeX.
        case math(String)
        case image(URL, alt: String)
        case rule
    }

    /// The language code is set in ("no linguistic content"), so a wrapped line of it is never hyphenated: a reader
    /// must not see a character the code does not have.
    static let codeLanguage = "zxx"

    /// The block's place in its message.
    let id: Int
    let kind: Kind
    /// How deep in lists the block is; what follows an item's first paragraph inside it is one deeper than the item.
    var depth = 0
    /// Whether the block is inside a quote.
    var quoted = false

    /// The blocks of `source`. Bare links are worded first (``LinkFormat``) and math is found by thaali's rule
    /// (``MathDelimiters``), so prices stay prices. With `breaks`, a single line break is kept, as the owner's own typed lines
    /// need. `folder` is the box folder the source is a file of: a picture it names by a relative path is then that file on
    /// the box. Pure, so it runs off the main thread.
    static func parse(_ source: String, breaks: Bool = false, folder: String? = nil) -> [MessageBlock] {
        var math: [String] = []
        let hidden = MathDelimiters.pieces(source).map { piece -> String in
            switch piece {
            case .text(let text): return text
            case .dollar: return "\\$"
            case .math(let tex, let delimiter):
                math.append(tex)
                let display = delimiter == .doubleDollar || delimiter == .bracket
                return "\(display ? Reader.display : Reader.inline)\(math.count - 1)\(Reader.close)"
            }
        }.joined()
        var reader = Reader(math: math, breaks: breaks, folder: folder)
        for child in Document(parsing: LinkFormat.normalize(hidden)).children { reader.block(child, depth: 0, quoted: false) }
        return reader.blocks
    }

    /// The texts the block is drawn from, in the order they are drawn: what a search looks in, so what it counts is what it
    /// washes. Math and pictures hold none.
    var pieces: [String] {
        if case .code(let code, _, _) = kind { return [code] }
        return texts.map { String($0.characters) }
    }

    /// The block's inline texts with their links, in the order they are drawn; none for code, math and pictures.
    var texts: [AttributedString] {
        let words: ([MessageSpan]) -> [AttributedString] = { spans in
            spans.compactMap { if case .text(let text) = $0 { text } else { nil } }
        }
        switch kind {
        case .paragraph(let spans), .heading(_, let spans), .item(_, let spans): return words(spans)
        case .table(let header, let rows): return ([header] + rows).flatMap { $0.flatMap(words) }
        case .code, .math, .image, .rule: return []
        }
    }

    /// The block's words alone, for search and for reading aloud.
    var plain: String {
        let words: ([MessageSpan]) -> String = { spans in
            spans.map { if case .text(let text) = $0 { String(text.characters) } else { "" } }.joined()
        }
        switch kind {
        case .paragraph(let spans), .heading(_, let spans), .item(_, let spans): return words(spans)
        case .code(let code, _, _): return code
        case .table(let header, let rows): return ([header] + rows).map { $0.map(words).joined(separator: " ") }.joined(separator: "\n")
        case .math(let tex): return tex
        case .image(_, let alt): return alt
        case .rule: return ""
        }
    }
}

/// Reader walks a parsed document into blocks.
private struct Reader {
    /// Private-use marks that stand in for a math span while the Markdown around it is parsed: opener, index, closer.
    static let inline: Character = "\u{E000}", display: Character = "\u{E002}", close: Character = "\u{E001}"

    let math: [String]
    let breaks: Bool
    let folder: String?
    var blocks: [MessageBlock] = []

    /// Where a picture's `source` is: a web address, a `file://` link to the box, or a path beside the file being read.
    private func picture(_ source: String) -> URL? {
        if let web = LinkFormat.parseHTTP(source) { return web }
        if let link = FileLink(href: source) { return URL(string: link.href) }
        guard let folder, !source.contains("://"), !source.hasPrefix("#"), let named = source.removingPercentEncoding else { return nil }
        var parts: [Substring] = []
        for part in ((named.hasPrefix("/") ? "" : folder + "/") + named).split(separator: "/") where part != "." {
            if part == ".." { parts = parts.dropLast() } else { parts.append(part) }
        }
        return URL(string: FileLink(path: "/" + parts.joined(separator: "/"), folder: false).href)
    }

    private mutating func add(_ kind: MessageBlock.Kind, _ depth: Int, _ quoted: Bool) {
        blocks.append(MessageBlock(id: blocks.count, kind: kind, depth: depth, quoted: quoted))
    }

    /// Adds `node` and what it holds; `marker` is the list marker its first paragraph takes.
    mutating func block(_ node: any Markup, depth: Int, quoted: Bool, marker: String? = nil) {
        switch node {
        case let paragraph as Paragraph:
            if paragraph.childCount == 1, let image = paragraph.child(at: 0) as? Markdown.Image, let url = image.source.flatMap(picture) {
                add(.image(url, alt: image.plainText), depth, quoted)
                return
            }
            let spans = self.spans(paragraph)
            if spans.count == 1, case .math(let tex) = spans[0], marker == nil, displayed(paragraph) {
                add(.math(tex), depth, quoted)
            } else if let marker {
                add(.item(marker: marker, spans), depth, quoted)
            } else {
                add(.paragraph(spans), depth, quoted)
            }
        case let heading as Heading:
            add(.heading(level: heading.level, spans(heading)), depth, quoted)
        case let code as CodeBlock:
            let text = code.code.hasSuffix("\n") ? String(code.code.dropLast()) : code.code
            let language = code.language.flatMap { $0.isEmpty ? nil : $0 }
            add(.code(text, language: language, colored: language.flatMap { CodeColors.colored(text, as: $0) }), depth, quoted)
        case is ThematicBreak:
            add(.rule, depth, quoted)
        case is BlockQuote:
            for child in node.children { block(child, depth: depth, quoted: true) }
        case let list as UnorderedList:
            for item in list.listItems { self.item(item, marker: "•", depth: depth, quoted: quoted) }
        case let list as OrderedList:
            for (index, item) in list.listItems.enumerated() { self.item(item, marker: "\(Int(list.startIndex) + index).", depth: depth, quoted: quoted) }
        case let table as Markdown.Table:
            let reader = self
            let header = Array(table.head.cells).map { reader.spans($0) }
            add(.table(header: header, rows: Array(table.body.rows).map { row in Array(row.cells).map { reader.spans($0) } }), depth, quoted)
        case let html as HTMLBlock:
            add(.paragraph([.text(AttributedString(html.rawHTML.trimmingCharacters(in: .whitespacesAndNewlines)))]), depth, quoted)
        default:
            for child in node.children { block(child, depth: depth, quoted: quoted) }
        }
    }

    /// A list item: its first paragraph takes the marker (a task's box in place of the list's own), the rest sit one deeper.
    private mutating func item(_ item: ListItem, marker: String, depth: Int, quoted: Bool) {
        let mark = item.checkbox.map { $0 == .checked ? "✓" : "○" } ?? marker
        for (index, child) in item.children.enumerated() {
            if index == 0, child is Paragraph {
                block(child, depth: depth, quoted: quoted, marker: mark)
            } else {
                if index == 0 { add(.item(marker: mark, []), depth, quoted) }
                block(child, depth: depth + 1, quoted: quoted)
            }
        }
    }

    /// Whether `paragraph` is one display math span and nothing else.
    private func displayed(_ paragraph: Paragraph) -> Bool {
        paragraph.plainText.trimmingCharacters(in: .whitespaces).first == Self.display
    }

    /// The inline content of `node` as spans.
    private func spans(_ node: any Markup) -> [MessageSpan] {
        var out: [MessageSpan] = []
        var run = AttributedString()
        func flush() {
            if !run.characters.isEmpty { out.append(.text(run)); run = AttributedString() }
        }
        func write(_ text: String, _ intent: InlinePresentationIntent, _ link: URL?) {
            var rest = text[...]
            while let open = rest.firstIndex(where: { $0 == Self.inline || $0 == Self.display }),
                  let close = rest[open...].firstIndex(of: Self.close), let index = Int(rest[rest.index(after: open)..<close]), math.indices.contains(index) {
                piece(String(rest[..<open]))
                flush()
                out.append(.math(math[index]))
                rest = rest[rest.index(after: close)...]
            }
            piece(String(rest))
            func piece(_ words: String) {
                guard !words.isEmpty else { return }
                var part = AttributedString(words)
                if !intent.isEmpty { part.inlinePresentationIntent = intent }
                if intent.contains(.code) {
                    part.languageIdentifier = MessageBlock.codeLanguage
                    part.foregroundColor = Color.sageDeep
                    part.backgroundColor = Color.sage.opacity(0.12)
                }
                part.link = link
                run += part
            }
        }
        func walk(_ node: any Markup, _ intent: InlinePresentationIntent, _ link: URL?) {
            switch node {
            case let text as Markdown.Text: write(text.string, intent, link)
            case is Emphasis: for child in node.children { walk(child, intent.union(.emphasized), link) }
            case is Strong: for child in node.children { walk(child, intent.union(.stronglyEmphasized), link) }
            case is Strikethrough: for child in node.children { walk(child, intent.union(.strikethrough), link) }
            case let code as InlineCode: write(code.code, intent.union(.code), link)
            case let target as Markdown.Link:
                let url = target.destination.flatMap { URL(string: $0) }
                if let glyph = url.flatMap(LinkGlyph.init) {
                    flush()
                    out.append(.glyph(glyph))
                }
                // A link to a tab with no words of its own carries its address, which is worded when it is drawn.
                if target.childCount == 0, let url, TabLink(href: url.absoluteString) != nil { write(url.absoluteString, intent, url) }
                for child in node.children { walk(child, intent, url ?? link) }
            case let image as Markdown.Image: write(image.plainText.isEmpty ? "image" : image.plainText, intent, image.source.flatMap(picture) ?? link)
            case is SoftBreak: write(breaks ? "\n" : " ", intent, link)
            case is LineBreak: write("\n", intent, link)
            case let html as InlineHTML: write(html.rawHTML.lowercased().hasPrefix("<br") ? "\n" : html.rawHTML, intent, link)
            case let symbol as SymbolLink: write(symbol.destination ?? "", intent.union(.code), link)
            default: for child in node.children { walk(child, intent, link) }
            }
        }
        for child in node.children { walk(child, [], nil) }
        flush()
        return out
    }
}
