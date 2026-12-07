import Foundation

/// A message as a notification preview, by Hath's rule (`previewOf` in hath/src/runtime/notifications.ts): plain text with
/// markdown marks dropped, links and code reduced to their text, whitespace collapsed, cut at 200 characters with an ellipsis.
enum MessagePreview {
    /// The longest preview.
    static let limit = 200

    /// The preview of `content`; empty when nothing is left.
    static func of(_ content: String) -> String {
        var text = content
        for rule in rules { text = text.replacing(rule.pattern) { match in rule.keepsFirstGroup ? (match.output[1].substring.map(String.init) ?? "") : rule.replacement } }
        let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard plain.utf16.count > limit else { return plain }
        var end = limit - 1
        while end > 0, String(plain.utf16.prefix(end)) == nil { end -= 1 }
        let cut = String(plain.utf16.prefix(end)) ?? ""
        return cut.trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private struct Rule: @unchecked Sendable {
        let pattern: Regex<AnyRegexOutput>
        /// True when the match is replaced by its first group (a link by its text), false by `replacement`.
        let keepsFirstGroup: Bool
        let replacement: String

        init(_ pattern: String, keeping: Bool = false, with replacement: String = "") {
            self.pattern = try! Regex(pattern)
            keepsFirstGroup = keeping
            self.replacement = replacement
        }
    }

    private static let rules = [
        Rule(#"```[^\n]*\n?"#, with: " "),
        Rule(#"!\[([^\]]*)\]\([^)]*\)"#, keeping: true),
        Rule(#"\[([^\]]+)\]\([^)]*\)"#, keeping: true),
        Rule(#"(?m)^\s{0,3}(#{1,6}|>|[-*+]|\d+[.)])\s+"#),
        Rule(#"(\*\*|__|~~|[*_`])"#),
    ]
}
