import Foundation
import UniformTypeIdentifiers

/// FileContent is a file read into what the file popover draws: Markdown as the blocks a message is made of, a
/// comma- or tab-separated sheet as a table, code as coloured lines, other text as lines that wrap, and anything else
/// (pictures, office documents, sound, film) left to the system's previewer; a PDF is drawn by PDFKit, which shows in a
/// popover at once where the previewer stayed blank. Text is never handed to the previewer,
/// which shows Markdown and code as plain text.
enum FileContent: Sendable {
    case markdown([MessageBlock])
    /// Numbered lines; `language` is the highlighter's name when the file is code, nil for plain text.
    case lines([Line], language: String?)
    /// A text file too large to draw (over ``textLimit``), with its size.
    case tooBig(Int64)
    case pdf(URL)
    case preview(URL)

    /// One line of a text file in its colours for light and dark.
    struct Line: Identifiable, Sendable {
        /// The line's number, from 1.
        let id: Int
        let light: AttributedString
        let dark: AttributedString
    }

    /// Whether the file is text the app draws itself, which is what can be edited.
    var isText: Bool {
        switch self {
        case .markdown, .lines: true
        case .tooBig, .pdf, .preview: false
        }
    }

    /// Whether the file called `name` is anything but prose (Markdown and `.txt`): code, a sheet, a log, a dotfile. It is
    /// edited in the monospaced face with none of the keyboard's help with words, so what is typed is what is saved.
    func isCode(named name: String) -> Bool {
        switch Self.kind(of: name) {
        case .markdown: false
        case .text: !["txt", "text"].contains(name.split(separator: ".").last.map { $0.lowercased() } ?? "") || !name.contains(".")
        case .code, .sheet, .other: true
        }
    }

    /// Every occurrence of `query`, case and accents ignored, in reading order: by line in text and code, by block in a
    /// document.
    func matches(_ query: String) -> [FindMatch] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return [] }
        switch self {
        case .markdown(let blocks): return FindMatch.all(in: blocks, for: words)
        case .lines(let lines, _):
            return lines.flatMap { line in (0..<FindMatch.count(of: words, in: String(line.light.characters))).map { FindMatch(unit: line.id, index: $0) } }
        case .tooBig, .pdf, .preview: return []
        }
    }

    /// How many spaces a line of code opens with, which a wrapped line keeps as its indent, up to ``indentLimit``.
    static func indent(of line: AttributedString) -> Int {
        min(indentLimit, line.characters.prefix { $0 == " " }.count + 4 * line.characters.prefix { $0 == "\t" }.count)
    }

    /// The deepest indent a wrapped line keeps, in columns: deeper code would leave no room for itself on a phone.
    static let indentLimit = 16

    /// How a file's name says it is read.
    enum Kind: Equatable {
        case markdown
        /// Rows of cells split by this character.
        case sheet(Character)
        /// The highlighter's name of the language.
        case code(String)
        case text
        case other
    }

    /// The largest text file drawn, as on thaali.
    static let textLimit: Int64 = 2 * 1024 * 1024
    /// The largest file coloured: beyond it the highlighter takes too long, and the code is drawn plain.
    static let colorLimit = 200_000
    /// The most rows and columns a sheet is drawn as a table with; a larger one reads as text.
    static let sheetLimit = (rows: 400, columns: 12)

    private static let languages: [String: String] = [
        "swift": "swift", "py": "python", "js": "javascript", "mjs": "javascript", "cjs": "javascript", "jsx": "javascript", "ts": "typescript",
        "tsx": "typescript", "go": "go", "rs": "rust", "json": "json", "yaml": "yaml", "yml": "yaml", "toml": "ini", "ini": "ini", "conf": "ini",
        "cfg": "ini", "sh": "bash", "bash": "bash", "zsh": "bash", "html": "xml", "htm": "xml", "xml": "xml", "plist": "xml", "svg": "xml",
        "css": "css", "scss": "scss", "sql": "sql", "c": "c", "h": "c", "cpp": "cpp", "cc": "cpp", "hpp": "cpp", "m": "objectivec",
        "java": "java", "kt": "kotlin", "rb": "ruby", "php": "php", "lua": "lua", "r": "r", "pl": "perl", "diff": "diff", "patch": "diff",
        "tex": "latex", "gradle": "gradle", "dockerfile": "dockerfile", "makefile": "makefile",
    ]

    /// How the file called `name` is read.
    static func kind(of name: String) -> Kind {
        let ext = name.contains(".") ? (name.split(separator: ".").last.map { $0.lowercased() } ?? "") : name.lowercased()
        if ["md", "markdown", "mdx"].contains(ext) { return .markdown }
        if ext == "csv" { return .sheet(",") }
        if ext == "tsv" { return .sheet("\t") }
        if let language = languages[ext] { return .code(language) }
        if ["txt", "text", "log", "env", "gitignore"].contains(ext) || !name.contains(".") { return .text }
        return UTType(filenameExtension: ext)?.conforms(to: .text) == true ? .text : .other
    }

    /// Reads the downloaded file at `url`, called `name` and `size` bytes long, off the main thread. `folder` is the box
    /// folder it is in, where a Markdown file's pictures are looked for.
    static func read(_ url: URL, name: String, size: Int64, folder: String? = nil) async -> FileContent {
        let kind = kind(of: name)
        if kind == .other { return name.lowercased().hasSuffix(".pdf") ? .pdf(url) : .preview(url) }
        if size > textLimit { return .tooBig(size) }
        return await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return .preview(url) }
            switch kind {
            case .markdown: return .markdown(MessageBlock.parse(text, folder: folder))
            case .sheet(let separator): return sheet(text, separator: separator).map { .markdown([$0]) } ?? .lines(lines(text, language: nil), language: nil)
            case .code(let language): return .lines(lines(text, language: language), language: language)
            case .text, .other: return .lines(lines(text, language: nil), language: nil)
            }
        }.value
    }

    /// `text` as numbered lines, coloured as `language` when it is known and the text is within ``colorLimit``.
    static func lines(_ text: String, language: String?) -> [Line] {
        let body = text.hasSuffix("\n") ? String(text.dropLast()) : text
        if let language, body.utf8.count <= colorLimit, let colored = CodeColors.colored(body, as: language) {
            let light = split(colored.light), dark = split(colored.dark)
            if light.count == dark.count { return zip(light, dark).enumerated().map { Line(id: $0.offset + 1, light: $0.element.0, dark: $0.element.1) } }
        }
        return body.split(separator: "\n", omittingEmptySubsequences: false).enumerated().map {
            let line = AttributedString(String($0.element))
            return Line(id: $0.offset + 1, light: line, dark: line)
        }
    }

    /// A coloured text cut at its line breaks.
    private static func split(_ text: AttributedString) -> [AttributedString] {
        var lines: [AttributedString] = [], start = text.startIndex
        for index in text.characters.indices where text.characters[index] == "\n" {
            lines.append(AttributedString(text[start..<index]))
            start = text.characters.index(after: index)
        }
        return lines + [AttributedString(text[start...])]
    }

    /// A separated sheet as a table block, its first row the header; nil when it is empty, ragged beyond repair or larger
    /// than ``sheetLimit``. A quoted cell may hold the separator, line breaks and doubled quotes.
    static func sheet(_ text: String, separator: Character) -> MessageBlock? {
        var rows: [[String]] = [[]], cell = "", quoted = false, wasQuote = false
        for character in text {
            if quoted {
                if character == "\"" { quoted = false; wasQuote = true } else { cell.append(character) }
                continue
            }
            if character == "\"" {
                if wasQuote { cell.append("\"") }
                quoted = true
            } else if character == separator {
                rows[rows.count - 1].append(cell); cell = ""
            } else if character == "\n" || character == "\r\n" {
                rows[rows.count - 1].append(cell); cell = ""
                rows.append([])
            } else if character != "\r" {
                cell.append(character)
            }
            wasQuote = false
        }
        if !cell.isEmpty || !(rows.last ?? []).isEmpty { rows[rows.count - 1].append(cell) }
        rows.removeAll { $0.isEmpty || $0 == [""] }
        guard let header = rows.first, header.count > 1, header.count <= sheetLimit.columns, rows.count <= sheetLimit.rows else { return nil }
        let cells: ([String]) -> [[MessageSpan]] = { row in
            (0..<header.count).map { [.text(AttributedString($0 < row.count ? row[$0] : ""))] }
        }
        return MessageBlock(id: 0, kind: .table(header: cells(header), rows: rows.dropFirst().map(cells)))
    }
}
