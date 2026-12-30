import Foundation
import Testing
@testable import Khisso

struct FileContentTests {
    @Test func aNameSaysHowAFileIsRead() {
        #expect(FileContent.kind(of: "gym plan.md") == .markdown)
        #expect(FileContent.kind(of: "budget.csv") == .sheet(","))
        #expect(FileContent.kind(of: "export.TSV") == .sheet("\t"))
        #expect(FileContent.kind(of: "LandingLog.swift") == .code("swift"))
        #expect(FileContent.kind(of: "compose.yml") == .code("yaml"))
        #expect(FileContent.kind(of: "Dockerfile") == .code("dockerfile"))
        #expect(FileContent.kind(of: "notes.txt") == .text)
        #expect(FileContent.kind(of: "LICENSE") == .text)
        #expect(FileContent.kind(of: "lease.pdf") == .other)
        #expect(FileContent.kind(of: "photo.jpg") == .other)
    }

    @Test func aSheetBecomesATableWithQuotedCellsWhole() throws {
        let block = try #require(FileContent.sheet("Charge,Amount,Note\nRent,\"$1,000.00\",\"He said \"\"fine\"\"\"\nGym,$24.99\n", separator: ","))
        guard case .table(let header, let rows) = block.kind else { Issue.record("not a table"); return }
        #expect(block.plain == "Charge Amount Note\nRent $1,000.00 He said \"fine\"\nGym $24.99 ")
        #expect(header.count == 3 && rows.count == 2 && rows[1].count == 3, "a short row is filled out")
    }

    @Test func aSheetTooLargeOrWithOneColumnIsNotATable() {
        #expect(FileContent.sheet("one\ntwo\n", separator: ",") == nil)
        #expect(FileContent.sheet(String(repeating: "a,b\n", count: FileContent.sheetLimit.rows + 1), separator: ",") == nil)
        #expect(FileContent.sheet("", separator: ",") == nil)
    }

    @Test func textIsCutIntoNumberedLinesAndCodeKeepsItsColours() {
        let plain = FileContent.lines("first\n\nthird\n", language: nil)
        #expect(plain.map(\.id) == [1, 2, 3])
        #expect(plain.map { String($0.light.characters) } == ["first", "", "third"])
        let code = FileContent.lines("let a = 1\n    return a", language: "swift")
        #expect(code.map { String($0.dark.characters) } == ["let a = 1", "    return a"])
        #expect(code[0].light.runs.count > 1, "a known language is coloured, so its line is more than one run")
        #expect(FileContent.indent(of: code[1].light) == 4)
        #expect(FileContent.indent(of: AttributedString(String(repeating: " ", count: 40) + "x")) == FileContent.indentLimit)
    }

    @Test func aLinkCarriesTheLinesItPointsAt() throws {
        let range = try #require(FileLink(href: "file:///var/home/ankur/Projects/a%20b/Card.tsx#L40-L52"))
        #expect(range.path == "/var/home/ankur/Projects/a b/Card.tsx" && range.lines == 40...52)
        #expect(range.href == "file:///var/home/ankur/Projects/a%20b/Card.tsx#L40-L52")
        #expect(FileLink(href: "file:///a/b.md#L7")?.lines == 7...7)
        #expect(FileLink(href: "file:///a/b.md#L7")?.href == "file:///a/b.md#L7")
        #expect(FileLink(href: "file:///a/b.md#intro")?.lines == nil)
        #expect(FileLink(href: "file:///a/b.md#L9-L3")?.lines == nil)
        #expect(FileLink(href: "file:///a/folder/#L3")?.lines == nil, "a folder has no lines")
        #expect(FileLink(href: "file:///a/b.md")?.lines == nil)
    }

    @Test func aTextFileIsReadByItsKindAndALargeOneSaysSo() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let report = folder.appending(path: "report.md")
        try Data("# Title\n\n| a | b |\n| - | - |\n| 1 | 2 |\n".utf8).write(to: report)
        guard case .markdown(let blocks) = await FileContent.read(report, name: "report.md", size: 40) else { Issue.record("not Markdown"); return }
        #expect(blocks.count == 2)
        guard case .tooBig(let size) = await FileContent.read(report, name: "huge.log", size: FileContent.textLimit + 1) else { Issue.record("not too big"); return }
        #expect(size == FileContent.textLimit + 1)
        guard case .pdf = await FileContent.read(report, name: "lease.pdf", size: 40) else { Issue.record("a PDF is PDFKit's"); return }
        guard case .preview = await FileContent.read(report, name: "photo.heic", size: 40) else { Issue.record("a picture is the previewer's"); return }
    }

    @Test func wordsAreFoundInLinesAndInADocumentsBlocks() {
        let lines: FileContent = .lines(FileContent.lines("let café = 1\nprint(cafe)\nreturn\n", language: nil), language: nil as String?)
        #expect(lines.matches("CAFE").map(\.unit) == [1, 2], "case and accents are ignored")
        #expect(FileContent.lines(FileContent.lines("total = total + 1\n", language: nil), language: nil).matches("total") == [FindMatch(unit: 1, index: 0), FindMatch(unit: 1, index: 1)])
        #expect(lines.matches("  ") == [] && lines.matches("zebra") == [])
        #expect(FileContent.markdown(MessageBlock.parse("# Plan\n\nSquat today.\n\n- squat again\n- rest")).matches("squat").map(\.unit) == [1, 2])
        #expect(FileContent.tooBig(9).matches("a") == [])
    }

    @Test func aDocumentsPicturesAreFilesBesideIt() {
        let blocks = MessageBlock.parse("![Chart](charts/progress%20one.png)\n\n![Up](../up.png)\n\n![Web](https://example.com/a.png)\n\n![Whole](file:///var/home/ankur/Photos/a.jpg)", folder: "/var/home/ankur/Documents")
        let pictures = blocks.compactMap { block -> String? in if case .image(let url, _) = block.kind { url.absoluteString } else { nil } }
        #expect(pictures == ["file:///var/home/ankur/Documents/charts/progress%20one.png", "file:///var/home/ankur/up.png", "https://example.com/a.png", "file:///var/home/ankur/Photos/a.jpg"])
        #expect(MessageBlock.parse("![Chart](charts/progress.png)").map(\.plain) == ["Chart"], "a message has no folder, so a relative picture is its words")
    }

    @Test func inlineCodeIsNeverHyphenated() throws {
        guard case .paragraph(let spans) = try #require(MessageBlock.parse("Run `offsets.indices.fractionLength` now.").first).kind, case .text(let text) = try #require(spans.first) else { Issue.record("not text"); return }
        let code = try #require(text.runs.first { $0.inlinePresentationIntent == .code })
        #expect(code.languageIdentifier == MessageBlock.codeLanguage)
        #expect(text.runs.first?.languageIdentifier == nil)
    }

    @Test func aFoundPathSaysTheFolderItIsIn() {
        #expect(FileSearch.place(of: "/var/home/ankur/Documents/Receipts/gym receipt.pdf") == "Home › Documents › Receipts")
        #expect(FileSearch.place(of: "/var/home/ankur/lease.pdf") == "Home")
    }
}
