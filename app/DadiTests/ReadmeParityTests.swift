import Foundation
import Testing

/// The README is the capability inventory; these checks keep it from drifting from the code.
@Suite struct ReadmeParityTests {
    private static let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let readme: String = (try? String(contentsOf: app.deletingLastPathComponent().appending(path: "README.md"), encoding: .utf8)) ?? ""

    /// The part of the README under the `## ` heading that starts with `title`, up to the next `## ` heading.
    private static func section(_ title: String) -> String {
        guard let start = readme.range(of: "\n## \(title)") else { return "" }
        let rest = readme[start.upperBound...]
        return String(rest[..<(rest.range(of: "\n## ")?.lowerBound ?? rest.endIndex)])
    }

    /// Every Swift path under `app/`, relative to it, e.g. `Dadi/Features/Thread/ThreadView.swift`.
    private static let sources: [String] = {
        let urls = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        let root = app.path(percentEncoded: false)
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return urls.filter { $0.pathExtension == "swift" && !$0.path(percentEncoded: false).contains("/build/") }.map { String($0.path(percentEncoded: false).dropFirst(prefix.count)) }
    }()

    @Test func theReadmeIsFound() {
        #expect(!Self.section("Capabilities").isEmpty && !Self.section("Shared UI ecosystem").isEmpty)
    }

    @Test func everySourcePathTheCapabilitiesCiteExists() throws {
        let cited = try NSRegularExpression(pattern: #"[A-Za-z0-9_+/]+\.swift"#)
        let text = Self.section("Capabilities")
        let paths = Set(cited.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { (text as NSString).substring(with: $0.range) })
        let missing = paths.filter { path in !Self.sources.contains { $0 == path || $0.hasSuffix("/" + path) } }.sorted()
        #expect(!paths.isEmpty)
        #expect(missing.isEmpty, "the README's Capabilities cite files that do not exist:\n    \(missing.joined(separator: "\n    "))")
    }

    @Test func everyComponentIsListedInTheSharedUIEcosystem() {
        let table = Self.section("Shared UI ecosystem")
        let unlisted = Self.sources.filter { $0.hasPrefix("Dadi/Components/") || $0.hasPrefix("Dadi/Design/") }
            .map { String($0.dropFirst("Dadi/".count)) }
            .filter { !table.contains($0) }
        #expect(unlisted.isEmpty, "add these to the README's Shared UI ecosystem table:\n    \(unlisted.joined(separator: "\n    "))")
    }
}
