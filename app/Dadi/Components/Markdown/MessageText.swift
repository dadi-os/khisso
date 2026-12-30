import SwiftUI

/// MessageText draws a message's parsed blocks (``MessageBlock``): the one way text written in Markdown is shown, the owner's
/// and an agent's alike. It reads nothing and waits for nothing, so its height is final the first time it is laid out:
/// paragraphs and headings, list items with hanging markers at their depth, quotes behind a sage bar, code in its colours
/// with a copy button, tables that scroll sideways when too wide, math typeset inline and on its own line, and pictures in
/// a box of a set height. Compact sets it at footnote size, for reference text such as a charter.
///
/// A link is thaali's `.chat-link`: words in the link ink (thaali's `--sage-text`) with no underline, after a small glyph in quiet grey at half strength
/// (a link mark for the web, the file's type, an agent's mark, the tab's kind). Pressed, its words turn to the ink colour
/// for a moment as it opens. A link to a file that is gone, a tab that is closed or an agent that is retired is struck
/// through and muted. It opens through whatever `openURL` the view sits under.
struct MessageText: View {
    let blocks: [MessageBlock]
    var compact = false
    /// For a whole document: its blocks are laid out as they come into view rather than all at once; a scroll view
    /// around it can go to a block by its id.
    var lazy = false
    /// Words being searched for, washed in sage wherever the text holds them.
    var query = ""
    /// The match the search is on, by block and occurrence, washed more strongly than the rest.
    var current: FindMatch?

    @Environment(\.openURL) private var openURL
    @Environment(\.linkWords) private var linkWords
    @Environment(\.linkMenu) private var linkMenu
    @Environment(WebStore.self) private var web: WebStore?
    @Environment(AgentsStore.self) private var agents: AgentsStore?
    @Environment(FilesStore.self) private var files: FilesStore?
    /// The link being opened, drawn in the ink colour until `flash` has run.
    @State private var pressed: URL?
    @State private var flash = 0.0
    /// The linked paths Nas says are gone.
    @State private var gone: Set<String> = []

    @ScaledMetric(relativeTo: .body) private var indent: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var mathSize: CGFloat = 17

    var body: some View {
        column {
            ForEach(blocks) { block in
                let previous = block.id > 0 ? blocks[block.id - 1] : nil
                let gap = previous.map { self.gap(block, after: $0) } ?? 0
                let joined = block.quoted && previous?.quoted == true
                held(block)
                    .padding(.leading, block.quoted ? Spacing.x3 : 0)
                    .padding(.top, joined ? gap : 0)
                    .overlay(alignment: .leading) {
                        if block.quoted { Capsule().fill(.sageLine).frame(width: 3) }
                    }
                    .padding(.top, joined ? 0 : gap)
                    .padding(.leading, CGFloat(block.depth) * indent)
            }
        }
        .font(compact ? .footnote : .body)
        .foregroundStyle(.ink)
        .tint(.linkInk)
        .lineSpacing(compact ? 2 : 3)
        .modifier(LinkSpots(on: linkMenu != nil && !lazy))
        .environment(\.openURL, OpenURLAction { url in
            pressed = url
            withAnimation(Motion.eased(0.16)) { flash += 1 } completion: { pressed = nil }
            linkWords?(Self.words(of: url, in: blocks))
            openURL(url)
            return .handled
        })
        .task(id: blocks.count) {
            let links = Self.links(blocks)
            if let files {
                for case .file(let path, _) in links where await BoxFiles.gone(path, files: files) { gone.insert(path) }
            }
        }
    }

    /// Every box path the blocks link to.
    nonisolated static func filePaths(_ blocks: [MessageBlock]) -> [String] {
        links(blocks).compactMap { if case .file(let path, _) = $0 { path } else { nil } }
    }

    /// The words of the first link to `url` in the blocks; empty when it has none of its own (its address stands for them).
    nonisolated static func words(of url: URL, in blocks: [MessageBlock]) -> String {
        for piece in blocks.lazy.flatMap(\.texts) {
            let words = piece.runs.filter { $0.link == url }.map { String(piece[$0.range].characters) }.joined()
            if !words.isEmpty { return words == url.absoluteString ? "" : words }
        }
        return ""
    }

    /// What every link in the blocks points at, in reading order.
    nonisolated static func links(_ blocks: [MessageBlock]) -> [LinkGlyph] {
        func glyphs(_ spans: [MessageSpan]) -> [LinkGlyph] {
            spans.compactMap { if case .glyph(let glyph) = $0 { glyph } else { nil } }
        }
        return blocks.flatMap { block -> [LinkGlyph] in
            switch block.kind {
            case .paragraph(let spans), .heading(_, let spans), .item(_, let spans): glyphs(spans)
            case .table(let header, let rows): ([header] + rows).flatMap { $0.flatMap(glyphs) }
            default: []
            }
        }
    }

    /// The tab `id` as the tab list holds it.
    private func tab(_ id: String) -> WebTab? { web?.tree?.tabs.first { $0.id == id } }

    /// The symbol before a link's words.
    private func symbol(_ glyph: LinkGlyph) -> String {
        switch glyph {
        case .web: "link"
        case .file(let path, let folder): FileSymbol.of(path: path, folder: folder)
        case .agent: "person.crop.circle"
        case .tab(let id): TabLink.symbol(of: tab(id)?.kind ?? "web")
        }
    }

    /// Whether what `url` points at is known to be gone: a removed file, a closed tab, a retired agent.
    private func isDead(_ url: URL) -> Bool {
        switch LinkGlyph(url) {
        case .file(let path, _): gone.contains(path)
        // Closed is said only of a list that was read and is not out of date.
        case .tab(let id): web?.tree != nil && web?.problem == nil && tab(id) == nil
        case .agent(let id): agents?.isRetired(id) ?? false
        default: false
        }
    }

    /// `words` with the pressed link in the ink colour, dead links struck through, and a tab link that came with no words
    /// of its own (its address stands in for them) worded by the page's title, else the tab's name.
    private func marked(_ words: AttributedString) -> AttributedString {
        var words = words
        for run in words.runs.reversed() {
            guard let url = run.link else { continue }
            if let link = TabLink(href: url.absoluteString), String(words[run.range].characters) == url.absoluteString {
                let name = tab(link.id)?.linkWords ?? "Tab"
                words.replaceSubrange(run.range, with: AttributedString(name, attributes: run.attributes))
                continue
            }
            if isDead(url) {
                words[run.range].strikethroughStyle = .single
                words[run.range].foregroundColor = .inkMuted
            } else if url == pressed {
                words[run.range].foregroundColor = .ink
            }
        }
        return words
    }

    /// The space above `block`: close between the items of a list, wider above a heading.
    private func gap(_ block: MessageBlock, after previous: MessageBlock) -> CGFloat {
        if case .heading = block.kind { return compact ? Spacing.x3 : Spacing.x4 }
        if case .item = block.kind, case .item = previous.kind { return compact ? Spacing.x1 : 6 }
        if block.depth > 0, block.depth >= previous.depth { return compact ? Spacing.x1 : 6 }
        return compact ? 6 : 10
    }

    @ViewBuilder
    private func row(_ block: MessageBlock) -> some View {
        switch block.kind {
        case .paragraph(let spans):
            text(spans, mark: mark(block)).foregroundStyle(block.quoted ? Color.inkMuted : .ink)
        case .heading(let level, let spans):
            text(spans, mark: mark(block)).font(heading(level))
        case .item(let marker, let spans):
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(marker)
                    .fontWeight(marker == "•" ? .bold : .regular)
                    .foregroundStyle(marker == "•" ? Color.sageDeep : .inkMuted)
                    .monospacedDigit()
                    .padding(.trailing, Spacing.x1)
                    .frame(minWidth: indent, alignment: .leading)
                text(spans, mark: mark(block))
            }
        case .code(let code, let language, let colored):
            MessageCode(code: code, language: language, colored: colored, compact: compact, query: query, current: mark(block))
        case .table(let header, let rows):
            ViewThatFits(in: .horizontal) {
                table(header, rows, wide: nil, mark: mark(block))
                table(header, rows, wide: Self.wideCell / 2, mark: mark(block)).fixedSize(horizontal: true, vertical: false)
                ScrollView(.horizontal) { table(header, rows, wide: Self.wideCell, mark: mark(block)) }.scrollIndicators(.hidden)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            }
        case .math(let tex):
            if let drawn = MathImage.drawn(tex, size: mathSize, display: true) {
                ScrollView(.horizontal) { Image(uiImage: drawn.image) }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .accessibilityLabel(UnicodeMath.expression(tex))
            } else {
                Text(verbatim: tex).monospaced()
            }
        case .image(let url, let alt):
            MessagePicture(url: url, alt: alt)
        case .rule:
            Rectangle().fill(.rule).frame(height: 1).padding(.vertical, Spacing.x1)
        }
    }

    /// A block's row. In a document, which no hold cell stands around, a block with links is its own: a hold on a link
    /// lifts the link with its menu, and a hold anywhere else does nothing.
    @ViewBuilder
    private func held(_ block: MessageBlock) -> some View {
        if lazy, let linkMenu, block.texts.contains(where: { $0.runs.contains { $0.link != nil } }) {
            HoldCell(corner: Radius.chip, menu: [], spotMenu: linkMenu) { row(block).modifier(LinkSpots(on: true)).modifier(LinkShields()).frame(maxWidth: .infinity, alignment: .leading) }
        } else {
            row(block)
        }
    }

    /// The blocks' column: a plain stack for a message, whose height must be final when it is first shown, a lazy one for a
    /// document.
    @ViewBuilder
    private func column(@ViewBuilder _ rows: () -> some View) -> some View {
        if lazy { LazyVStack(alignment: .leading, spacing: 0, content: rows) } else { VStack(alignment: .leading, spacing: 0, content: rows) }
    }

    /// Which of `block`'s occurrences is the current match; nil when the search is on another block or none.
    private func mark(_ block: MessageBlock) -> Int? { current?.unit == block.id ? current?.index : nil }

    private func heading(_ level: Int) -> Font {
        if compact { return .footnote.weight(.semibold) }
        return switch level {
        case 1: .title3.weight(.semibold)
        case 2, 3: .headline
        default: .subheadline.weight(.semibold)
        }
    }

    /// One block's inline text: its words, with any math set into the line at the text's size.
    /// `mark` is which occurrence of the searched words in these spans is the current match, if one is.
    private func text(_ spans: [MessageSpan], mark: Int? = nil) -> Text {
        if spans.count == 1, case .text(let words) = spans[0] { return FindMatch.washed(words, query, current: mark).linkMarked }
        var before = 0
        let linked = spans.contains { if case .glyph = $0 { true } else { false } }
        return spans.reduce(Text(verbatim: "")) { whole, span in
            switch span {
            case .text(let words):
                let washed = FindMatch.washed(linked ? marked(words) : words, query, current: mark.map { $0 - before })
                if mark != nil { before += FindMatch.count(of: query, in: String(words.characters)) }
                return Text("\(whole)\(washed.linkMarked)")
            case .glyph(let glyph):
                let size = mathSize * (compact ? 0.65 : 0.76)
                guard let drawn = GlyphImage.drawn(symbol(glyph), size: size) else { return whole }
                let mark: Text = Text(Image(uiImage: drawn)).baselineOffset(-size * 0.14).foregroundStyle(Color.inkMuted.opacity(0.5)).accessibilityLabel("")
                return Text("\(whole)\(mark)\u{2060}\u{202F}\u{2060}")
            case .math(let tex):
                guard let drawn = MathImage.drawn(tex, size: mathSize, display: false) else { return Text("\(whole)\(Text(verbatim: tex).monospaced())") }
                return Text("\(whole)\(Text(Image(uiImage: drawn.image)).baselineOffset(-drawn.descent))")
            }
        }
    }

    /// A table with a rule between its rows and around it. `wide` is the width a long cell wraps at: none when the
    /// table fits as written, a narrow one to make it fit, and `wideCell` in the table that scrolls sideways.
    private func table(_ header: [[MessageSpan]], _ rows: [[[MessageSpan]]], wide: CGFloat?, mark: Int?) -> some View {
        // How many occurrences stand before each cell, so the current match is found in the cell that holds it.
        var before = 0
        let starts = mark == nil ? [] : ([header] + rows).map { row in
            row.map { cell in
                defer { before += cell.reduce(0) { if case .text(let words) = $1 { $0 + FindMatch.count(of: query, in: String(words.characters)) } else { $0 } } }
                return before
            }
        }
        let at: (Int, Int) -> Int? = { row, column in mark.map { $0 - starts[row][column] } }
        return Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { cell($1, wide: wide, mark: at(0, $0)).fontWeight(.semibold).background(.boneRaised) }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Rectangle().fill(.rule).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { cell($1, wide: wide, mark: at(index + 1, $0)) }
                }
            }
        }
        .font(compact ? .caption : .subheadline)
        .clipShape(.rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.rule) }
    }

    /// The width a long cell wraps at in a table that scrolls sideways; half of it when that makes the table fit.
    private static let wideCell: CGFloat = 240

    /// Whether a cell's words run past what fits on one line of `wideCell`.
    private static func isLong(_ spans: [MessageSpan]) -> Bool {
        spans.reduce(0) { if case .text(let words) = $1 { $0 + words.characters.count } else if case .glyph = $1 { $0 + 2 } else { $0 + 8 } } > 28
    }

    private func cell(_ spans: [MessageSpan], wide: CGFloat?, mark: Int?) -> some View {
        text(spans, mark: mark)
            .frame(width: Self.isLong(spans) ? wide : nil, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, Spacing.x2)
            .padding(.horizontal, Spacing.x3)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
