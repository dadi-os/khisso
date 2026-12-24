import Foundation
import os

/// HathCache keeps Hath's last answers to GET /threads and GET /agents in the app's caches folder, as Hath sent them, so the
/// Agents page paints real agents the moment the app opens and refreshes them in place when Hath answers. Losing the files
/// costs only that first paint; a write that fails is logged and the app goes on.
enum HathCache {
    /// The file the last GET /threads answer is kept in.
    static let threads = "threads.v2.json"
    /// The file the last GET /agents answer is kept in.
    static let agents = "agents.v2.json"

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "cache")

    private static var folder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "hath", directoryHint: .isDirectory)
    }

    /// BRIDGE: removes the caches written before links became `file://`, which could show `box://` text offline. Delete with the
    /// files' last reader once no install holds them.
    private static let purgedLegacy: Void = {
        for name in ["threads.json", "agents.json"] { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
    }()

    /// Keeps `data` as `name`, replacing the last one.
    static func keep(_ data: Data, as name: String) {
        _ = purgedLegacy
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: folder.appending(path: name), options: .atomic)
        } catch {
            log.error("could not keep \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The data kept as `name`, nil when there is none.
    static func read(_ name: String) -> Data? { _ = purgedLegacy; return try? Data(contentsOf: folder.appending(path: name)) }
}
