import Foundation
@preconcurrency import Highlightr

/// CodeColors colours a code block by its language, once, while its message is parsed: the same text in the light and the
/// dark theme, with no fonts of its own, so the block is drawn in its final colours the first time it shows.
enum CodeColors {
    /// One block's code in both themes.
    struct Pair: Sendable, Equatable {
        let light: AttributedString
        let dark: AttributedString
    }

    private struct Engines {
        let light: Highlightr
        let dark: Highlightr
        /// The languages the highlighter knows, by lowercased name.
        let languages: [String: String]
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var engines: Engines?

    /// `code` coloured as `language`; nil when the highlighter does not know the language. Safe from any thread.
    static func colored(_ code: String, as language: String) -> Pair? {
        lock.lock()
        defer { lock.unlock() }
        if engines == nil, let light = Highlightr(), let dark = Highlightr() {
            _ = light.setTheme(to: "xcode")
            _ = dark.setTheme(to: "atom-one-dark")
            engines = Engines(light: light, dark: dark, languages: Dictionary(light.supportedLanguages().map { ($0.lowercased(), $0) }, uniquingKeysWith: { first, _ in first }))
        }
        guard let engines, let name = engines.languages[language.lowercased()],
              let light = plain(engines.light.highlight(code, as: name)), let dark = plain(engines.dark.highlight(code, as: name)) else { return nil }
        return Pair(light: light, dark: dark)
    }

    /// The highlighter's text without its fonts, which the block sets itself.
    private static func plain(_ colored: NSAttributedString?) -> AttributedString? {
        guard let colored else { return nil }
        let text = NSMutableAttributedString(attributedString: colored)
        text.removeAttribute(.font, range: NSRange(location: 0, length: text.length))
        return AttributedString(text)
    }
}
