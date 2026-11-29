import Foundation

/// The app's Swift sources as text, for the architecture rules.
struct SourceTree {
    /// One source file.
    struct File {
        /// Path under `Dadi/`, e.g. `Features/Thread/ThreadView.swift`.
        let path: String
        let lines: [String]

        /// The top-level folder: `Features`, `Core`, `Components`, `Design`, `Stores`, `Types` or empty for a file at the root.
        var layer: String { path.split(separator: "/").count > 1 ? String(path.split(separator: "/")[0]) : "" }
        /// The domain folder of a Features file, e.g. `Thread`.
        var domain: String? { layer == "Features" ? String(path.split(separator: "/")[1]) : nil }
        var name: String { String(path.split(separator: "/").last ?? "") }
        /// The lines without `//` comments and string contents, so a name in prose or text is not a use.
        var code: [String] { lines.map(Self.stripped) }

        private static func stripped(_ line: String) -> String {
            var out = ""
            var inString = false
            var previous: Character = " "
            for ch in line {
                if !inString, ch == "/", previous == "/" { out.removeLast(); break }
                if ch == "\"", previous != "\\" { inString.toggle(); previous = ch; continue }
                if !inString { out.append(ch) }
                previous = ch
            }
            return out
        }
    }

    /// The app target's folder.
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Dadi")

    /// Every Swift file under `Dadi/`, sorted by path.
    static let files: [File] = {
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        var found: [File] = []
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            let path = String(url.path(percentEncoded: false).dropFirst(root.path(percentEncoded: false).count + 1))
            found.append(File(path: path, lines: text.components(separatedBy: "\n")))
        }
        return found.sorted { $0.path < $1.path }
    }()

    /// The files of `layers` (top-level folder names).
    static func files(in layers: Set<String>) -> [File] { files.filter { layers.contains($0.layer) } }
}
