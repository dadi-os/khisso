import Foundation
import SwiftUI
import Testing
@testable import Khisso

/// Markdown read into the blocks every text is drawn from.
struct MessageBlockTests {
    private func words(_ spans: [MessageSpan]) -> String {
        spans.map { if case .text(let text) = $0 { String(text.characters) } else { "⟨math⟩" } }.joined()
    }

    private func kinds(_ source: String) -> [String] {
        MessageBlock.parse(source).map { block in
            switch block.kind {
            case .paragraph(let spans): "p:\(words(spans))"
            case .heading(let level, let spans): "h\(level):\(words(spans))"
            case .item(let marker, let spans): "\(String(repeating: ">", count: block.depth))\(marker) \(words(spans))"
            case .code(let code, let language, _): "code(\(language ?? "")):\(code)"
            case .table(let header, let rows): "table:\(header.map(words).joined(separator: "|")) x\(rows.count)"
            case .math(let tex): "math:\(tex)"
            case .image(let url, let alt): "image:\(alt) \(url.absoluteString)"
            case .rule: "rule"
            }
        }
    }

    @Test func paragraphsHeadingsAndRules() {
        #expect(kinds("# Title\n\nOne line\nstill the same paragraph.\n\n---\n\nNext.") == ["h1:Title", "p:One line still the same paragraph.", "rule", "p:Next."])
    }

    @Test func theOwnersLineBreaksAreKept() {
        #expect(kinds("first\nsecond") == ["p:first second"])
        #expect(MessageBlock.parse("first\nsecond", breaks: true).map(\.plain) == ["first\nsecond"])
    }

    @Test func inlineStylesAndLinksRideOnTheText() throws {
        guard case .paragraph(let spans) = try #require(MessageBlock.parse("A **bold** and `code` and [the syllabus](https://example.com/s).").first).kind else { Issue.record("not a paragraph"); return }
        let text = spanWords(spans)
        let runs = text.runs.map { (String(text[$0.range].characters), $0.inlinePresentationIntent, $0.link) }
        #expect(runs.first { $0.0 == "bold" }?.1 == .stronglyEmphasized)
        #expect(runs.first { $0.0 == "code" }?.1 == .code)
        #expect(runs.first { $0.0 == "the syllabus" }?.2 == URL(string: "https://example.com/s"))
        #expect(spans.count == 3, "the words before the link, its glyph, and the link's words with what follows")
    }

    @Test func aBareAddressIsWordedAsItsHostAndPath() throws {
        guard case .paragraph(let spans) = try #require(MessageBlock.parse("See https://cs.example.edu/101/quiz.").first).kind else { Issue.record("not text"); return }
        let text = spanWords(spans)
        #expect(String(text.characters) == "See cs.example.edu/101/quiz.")
        #expect(text.runs.contains { $0.link == URL(string: "https://cs.example.edu/101/quiz") })
    }

    @Test func listsNestWithTheirMarkersAndTaskBoxes() {
        let source = "1. Review\n   - BFS\n     - edges\n2. Practice\n\n   Dijkstra first.\n\n- [x] Book\n- [ ] Print"
        #expect(kinds(source) == ["1. Review", ">• BFS", ">>• edges", "2. Practice", "p:Dijkstra first.", "✓ Book", "○ Print"])
        #expect(MessageBlock.parse(source)[4].depth == 1, "an item's second paragraph sits under its text")
    }

    @Test func codeKeepsItsTextAndIsColouredWhenItsLanguageIsKnown() throws {
        let blocks = MessageBlock.parse("```swift\nlet a = 1\n```\n\n```\nplain\n```\n\n```nosuchlanguage\nx\n```")
        guard case .code(let code, let language, let colored) = blocks[0].kind else { Issue.record("not code"); return }
        #expect(code == "let a = 1" && language == "swift")
        #expect(colored.map { String($0.light.characters) } == "let a = 1" && colored.map { String($0.dark.characters) } == "let a = 1", "colouring never changes the text")
        guard case .code(_, let none, let plain) = blocks[1].kind, case .code(_, _, let unknown) = blocks[2].kind else { Issue.record("not code"); return }
        #expect(none == nil && plain == nil && unknown == nil)
    }

    @Test func tablesKeepTheirCells() {
        #expect(kinds("| Charge | Amount |\n| --- | ---: |\n| Spotify | $11.99 |\n| Gym | **$24.99** |") == ["table:Charge|Amount x2"])
    }

    @Test func aBareWwwAddressLinksAsHttps() throws {
        guard case .paragraph(let spans) = try #require(MessageBlock.parse("Also www.example.org/a, and mywww.example stays.").first).kind else { Issue.record("not text"); return }
        let text = spanWords(spans)
        #expect(String(text.characters) == "Also example.org/a, and mywww.example stays.")
        #expect(text.runs.filter { $0.link != nil }.map(\.link) == [URL(string: "https://www.example.org/a")])
    }

    @Test func plainInlineMathIsSetAndShellNamesAreNot() {
        #expect(kinds("The recurrence is $T(n) = 2T(n/2) + n$, so") == ["p:The recurrence is ⟨math⟩, so"])
        #expect(kinds("Set $HOME and $PATH, or $HOME/$USER.") == ["p:Set $HOME and $PATH, or $HOME/$USER."])
        #expect(kinds("From $5 (was $8) to $20.") == ["p:From $5 (was $8) to $20."])
    }

    @Test func mathFollowsThaalisRuleSoPricesStayPrices() {
        #expect(kinds("It costs $5 less than the $20 plan.") == ["p:It costs $5 less than the $20 plan."])
        #expect(kinds("So $x^2$ grows.") == ["p:So ⟨math⟩ grows."])
        #expect(kinds("Then:\n\n$$T(n) = \\Theta(n \\log n)$$") == ["p:Then:", "math:T(n) = \\Theta(n \\log n)"])
        #expect(kinds("`$x^2$` stays code") == ["p:$x^2$ stays code"])
    }

    @Test func quotesAreFlaggedAndPicturesAreBlocks() {
        let blocks = MessageBlock.parse("> Nothing is saved.\n\n![The statement](https://example.com/s.png)\n\nAn inline ![icon](https://example.com/i.png) is a link.")
        #expect(blocks.map(\.quoted) == [true, false, false])
        #expect(kinds("![The statement](https://example.com/s.png)") == ["image:The statement https://example.com/s.png"])
        #expect(blocks[2].plain == "An inline icon is a link.")
    }

    @MainActor
    @Test func aTextIsParsedOncePerKeyAndSource() async {
        let cache = MessageCache()
        #expect(cache.blocks("t/1", "Hello **there**") == nil)
        await cache.prepare([.init(key: "t/1", source: "Hello **there**"), .init(key: "t/2", source: "a\nb", breaks: true)])
        #expect(cache.blocks("t/1", "Hello **there**")?.map(\.plain) == ["Hello there"])
        #expect(cache.blocks("t/2", "a\nb")?.map(\.plain) == ["a\nb"])
        #expect(cache.blocks("t/1", "Hello again") == nil, "an edited text is parsed again")
    }
}

/// A thread's held history as the rows it draws.
struct ThreadRowTests {
    private func message(_ seq: Int, mine: Bool, _ content: String, at minutes: Double) -> ThreadItem {
        .message(DurableMessage(seq: seq, fromAgentId: mine ? nil : "a", toAgentId: mine ? "a" : nil, content: content, kind: .message,
                                createdAt: Date(timeIntervalSince1970: 1_800_000_000 + minutes * 60)))
    }

    private func rows(_ items: [ThreadItem]) -> [ThreadRow] {
        ThreadRow.rows(items) { _, text in MessageBlock.parse(text) }
    }

    @Test func aDayOpensWithItsMarkAndMessagesKeepTheThreadsRhythm() {
        let rows = rows([message(1, mine: true, "When is the quiz?", at: 0), message(2, mine: false, "Thursday.", at: 1), message(3, mine: false, "At 1:40.", at: 2),
                         message(4, mine: false, "A much later and much longer answer that is certainly not a one-liner in a burst of quick replies.", at: 60 * 30)])
        #expect(rows.map(\.id).map { $0.hasPrefix("d") ? "day" : $0 } == ["day", "m1", "m2", "m3", "day", "m4"])
        guard case .day(_, let first) = rows[0], case .day(_, let second) = rows[4], case .message(let mine) = rows[1], case .message(let answer) = rows[2],
              case .message(let burst) = rows[3], case .message(let nextDay) = rows[5] else { Issue.record("unexpected rows"); return }
        #expect(first && !second)
        #expect(mine.opening == nil && answer.opening == .time, "after the owner's bubble an agent message opens with its time alone")
        #expect(burst.opening == .line(gap: ThreadSpacing.burst) && burst.above == ThreadSpacing.burst, "quick one-liners close up")
        #expect(nextDay.opening == .time && nextDay.above == ThreadSpacing.gap)
    }

    @Test func theOwnersMessageIsSplitIntoItsLinksQuoteAndWords() {
        let content = "[a.png](file:///var/home/ankur/Inbox/a.png)\n> the quoted line\n\nmy answer\nsecond line"
        guard case .message(let row)? = rows([message(1, mine: true, content, at: 0)]).last else { Issue.record("no message"); return }
        #expect(row.links.map(\.name) == ["a.png"])
        #expect(row.quote == "the quoted line")
        #expect(row.blocks.map(\.plain) == ["my answer second line"], "the test parses without breaks; the thread asks for them")
        let texts = ThreadRow.texts([message(1, mine: true, content, at: 0), message(2, mine: false, "Hi", at: 1)], agentId: "a")
        #expect(texts.map(\.key) == ["a/1", "a/2"] && texts.map(\.breaks) == [true, false] && texts[0].source == "my answer\nsecond line")
    }

    /// A full page of long, rich messages (lists, a table, code, math) is measured and laid out in well under the time of
    /// the push that brings a thread in, since the thread draws a page whole rather than lazily. Printed, so a run shows it.
    @MainActor
    @Test func aPageOfRichMessagesLaysOutWithinAPush() async {
        let rich = [Fixtures.richLists, Fixtures.richTable, Fixtures.richCode, Fixtures.richMath, String(repeating: "A long paragraph of an agent's answer that wraps over several lines on a phone. ", count: 8)]
        let items = (0..<ThreadView.page).map { message($0, mine: $0 % 4 == 3, rich[$0 % rich.count], at: Double($0) * 7) }
        let parse = ContinuousClock().now
        let rows = await ThreadRow.build(items, agentId: "layout-test")
        let parsed = ContinuousClock().now - parse
        let column = VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                if case .message(let message) = row { ThreadMessage(row: message).padding(.top, message.above) }
            }
        }
        func layout() -> (CGSize, Duration) {
            let host = UIHostingController(rootView: column)
            let start = ContinuousClock().now
            let size = host.sizeThatFits(in: CGSize(width: 370, height: CGFloat.infinity))
            host.view.frame = CGRect(origin: .zero, size: size)
            host.view.layoutIfNeeded()
            return (size, ContinuousClock().now - start)
        }
        let (size, cold) = layout()  // the first pass also loads fonts and typesets the math once
        let (_, took) = layout()
        print("THREAD PAGE: \(rows.count) rows, \(Int(size.height)) pt, parsed off the main thread in \(parsed), laid out in \(cold) cold and \(took) warm")
        #expect(size.height > 10_000)
        #expect(took < .milliseconds(400))
    }

    @MainActor
    @Test func rowsAreBuiltOnlyOnceTheirWordsAreParsed() async {
        let rows = await ThreadRow.build([message(7, mine: true, "one\ntwo", at: 0), message(8, mine: false, "**Done.**", at: 1)], agentId: "row-build-test")
        #expect(rows.compactMap { if case .message(let row) = $0 { row.blocks.map(\.plain) } else { nil } } == [["one\ntwo"], ["Done."]])
    }

    @Test func aLinkCarriesTheGlyphOfWhatItPointsAt() {
        let blocks = MessageBlock.parse("[notes](file:///var/home/ankur/Documents/notes.md), [Photos](file:///var/home/ankur/Photos/), [the tab](tab://t-9), [career](agent://career-manager), https://example.org/a and [mail](mailto:a@b.c).")
        guard case .paragraph(let spans) = blocks[0].kind else { Issue.record("not a paragraph"); return }
        let glyphs = spans.compactMap { if case .glyph(let glyph) = $0 { glyph } else { nil } }
        #expect(glyphs == [.file(path: "/var/home/ankur/Documents/notes.md", folder: false), .file(path: "/var/home/ankur/Photos", folder: true), .tab("t-9"), .agent("career-manager"), .web])
        #expect(MessageText.filePaths(blocks) == ["/var/home/ankur/Documents/notes.md", "/var/home/ankur/Photos"])
        #expect(blocks[0].plain.contains("mail"), "a link to anything else is its words, with no glyph")
    }

    @Test func searchedWordsAreWashedWhereverTheyStandAndTheCurrentOneMore() {
        let washed = FindMatch.washed(AttributedString("The renewal and the Renewal fee"), "renewal", current: 1)
        let marks = washed.runs.filter { $0.backgroundColor != nil }
        #expect(marks.count == 2)
        #expect(marks.first?.backgroundColor != marks.last?.backgroundColor && marks.last?.foregroundColor != nil && marks.first?.foregroundColor == nil)
        #expect(FindMatch.washed(AttributedString("nothing here"), "renewal", current: 0).runs.allSatisfy { $0.backgroundColor == nil })
        #expect(FindMatch.washed(AttributedString("renewal"), "").runs.allSatisfy { $0.backgroundColor == nil })
    }

    @Test func aSearchCountsEveryOccurrenceInWhatABlockDraws() {
        let blocks = MessageBlock.parse("Total and **total**.\n\n```swift\nlet total = 1\nprint(total)\n```\n\n| Item | Total |\n| --- | --- |\n| total | 3 |\n\n![total](https://example.com/total.png)")
        #expect(FindMatch.all(in: blocks, for: "total").map { [$0.unit, $0.index] } == [[0, 0], [0, 1], [1, 0], [1, 1], [2, 0], [2, 1]], "a picture holds no words to find")
        #expect(FindMatch.count(of: "aa", in: "aaaa") == 2 && FindMatch.count(of: "", in: "a") == 0 && FindMatch.count(of: "É", in: "cafe e") == 2)
    }

    @Test func aLinksOwnWordsAreFoundForItsFault() throws {
        let blocks = MessageBlock.parse("See [the course page](tab://t-9) and [](tab://t-3).")
        #expect(MessageText.words(of: try #require(URL(string: "tab://t-9")), in: blocks) == "the course page")
        #expect(MessageText.words(of: try #require(URL(string: "tab://t-3")), in: blocks) == "", "an address is not a name")
    }

    @Test func aSearchKnowsItsWordsOnlyWhileOpenAndWhereItStands() {
        let matches = [3, 8, 8].enumerated().map { ThreadSearch.Match(seq: $1, at: FindMatch(unit: 0, index: $0 == 2 ? 1 : 0)) }
        var find = ThreadFind(searching: false, query: " renewal ", matches: matches, found: matches[1])
        #expect(find.words.isEmpty)
        find.searching = true
        #expect(find.words == "renewal")
        #expect(find.count.count == 3 && find.count.index == 1)
    }
}

/// The words of `spans` as one text, glyphs and math left out.
private func spanWords(_ spans: [MessageSpan]) -> AttributedString {
    spans.reduce(into: AttributedString()) { if case .text(let text) = $1 { $0 += text } }
}
