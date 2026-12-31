import CryptoKit
import Foundation
import os

/// FileDrafts keeps edits the box has not taken yet on the phone: one small file per edited path, written whenever a save
/// is owed and removed when the box answers that it holds those words. A draft carries the version it was edited from,
/// so a save made later, after the app ended or the box came back, still names that version and can never go over
/// something newer.
@MainActor
final class FileDrafts {
    /// Words waiting to be saved, and the version of the file they were made from.
    struct Draft: Codable, Equatable, Sendable {
        var path: String
        var text: String
        var base: FileDoc.Version
    }

    private let folder: URL?
    private var held: [String: Draft] = [:]
    private let log = Logger(subsystem: "Khisso", category: "FileDrafts")

    /// - Parameter folder: where drafts are kept between runs; nil keeps them in memory only (tests, the harness).
    init(folder: URL?) {
        self.folder = folder
        guard let folder else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            if let data = try? Data(contentsOf: file), let draft = try? JSONDecoder().decode(Draft.self, from: data) { held[draft.path] = draft }
        }
    }

    /// Every draft, by path.
    var all: [Draft] { held.values.sorted { $0.path < $1.path } }

    /// The draft of `path`, if one waits.
    func draft(of path: String) -> Draft? { held[path] }

    /// Keeps `draft`, over any earlier one of its path.
    func keep(_ draft: Draft) {
        held[draft.path] = draft
        guard let file = file(of: draft.path) else { return }
        do {
            try JSONEncoder().encode(draft).write(to: file, options: .atomic)
        } catch {
            log.error("draft not kept: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Forgets the draft of `path`: the box holds its words, or they were given up.
    func drop(_ path: String) {
        held[path] = nil
        if let file = file(of: path) { try? FileManager.default.removeItem(at: file) }
    }

    /// Carries the drafts of `from`, a file or everything under a folder, to `to`: the thing was renamed or moved, and
    /// its bytes, so the version each draft names, are the same.
    func moved(from: String, to: String) {
        for draft in all where draft.path == from || draft.path.hasPrefix(from + "/") {
            drop(draft.path)
            keep(.init(path: to + draft.path.dropFirst(from.count), text: draft.text, base: draft.base))
        }
    }

    private func file(of path: String) -> URL? {
        let name = SHA256.hash(data: Data(path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return folder?.appending(path: "\(name).json")
    }
}
