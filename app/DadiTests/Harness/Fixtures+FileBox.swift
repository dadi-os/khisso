import Foundation
@testable import Khisso

/// FileBox is the stubbed box's home as it stands during one run of the app: what was written, made, moved and trashed
/// since launch, over the fixed fixture files, with Nas's rules (an etag per version, `if_match`, `file_conflict`, a
/// taken name refused) and its `fs_changed` events, pushed down every open /events stream. A few names script what a
/// box does by itself, so the editor can be shown meeting it:
/// - a file whose name holds `handoff` is written by a helper just before the phone's first save of it lands, so that
///   save is refused;
/// - a file whose name holds `shared` is written by a helper five seconds after it is first read;
/// - a file whose name holds `swept` is moved to the trash by a helper ten seconds after it is first read;
/// - with the launch argument `-filesOffline` no write reaches the box (see `StubProtocol`);
/// - a name that begins `new`, `renamed` or `untitled` is not there until it is made, so a new name is free, and a
///   folder made during the run holds only what was put in it.
enum FileBox {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var texts: [String: Data] = [:]
    nonisolated(unsafe) private static var versions: [String: Int] = [:]
    nonisolated(unsafe) private static var removed: Set<String> = []
    nonisolated(unsafe) private static var made: [String: [(name: String, folder: Bool)]] = [:]
    /// The folders made during the run, which hold only what was put in them.
    nonisolated(unsafe) private static var emptied: Set<String> = []
    nonisolated(unsafe) private static var scripted: Set<String> = []
    nonisolated(unsafe) private static var streams: [ObjectIdentifier: URLProtocol] = [:]

    /// Whether writes are cut off for this launch.
    static let offline = CommandLine.arguments.contains("-filesOffline")

    /// Starts the home again from the fixture.
    static func reset() { lock.withLock { (texts, versions, removed, made, emptied, scripted) = ([:], [:], [], [:], [], []) } }

    /// An open /events stream of Nas, which hears the changes from now on.
    static func opened(_ stream: URLProtocol) { lock.withLock { streams[ObjectIdentifier(stream)] = stream } }
    /// The stream closed.
    static func closed(_ stream: URLProtocol) { lock.withLock { streams[ObjectIdentifier(stream)] = nil } }

    private static func name(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }
    private static func parent(_ path: String) -> String { "/" + path.split(separator: "/").dropLast().joined(separator: "/") }
    private static func bytes(_ path: String) -> Data { texts[path] ?? Fixtures.fileBytes(name(path)) }
    private static func etag(_ path: String) -> String { "\(1_000 + (versions[path] ?? 0))-\(bytes(path).count)" }

    private static func absent(_ path: String) -> Bool {
        if removed.contains(path) { return true }
        if texts[path] != nil || made[parent(path)]?.contains(where: { $0.name == name(path) }) == true { return false }
        let lower = name(path).lowercased()
        return emptied.contains(parent(path)) || lower.hasPrefix("new") || lower.hasPrefix("renamed") || lower.hasPrefix("untitled")
    }

    private static func announce(_ path: String, by: String) {
        let at = Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        let line = Data("data: {\"type\":\"fs_changed\",\"path\":\"\(path)\",\"mtime\":1,\"by\":\"\(by)\",\"at\":\"\(at)\"}\n\n".utf8)
        for stream in streams.values { stream.client?.urlProtocol(stream, didLoad: line) }
    }

    private static func helperWrites(_ path: String) {
        let now = String(decoding: bytes(path), as: UTF8.self)
        texts[path] = Data((now + (now.hasSuffix("\n") ? "" : "\n") + "\n## From the helper\n\nBooked the court for 6 pm on Thursday.\n").utf8)
        versions[path, default: 0] += 1
        announce(path, by: "helper:t-9")
    }

    /// GET /fs/stat as the fixture would answer it, put right for what has happened since; nil is a 404.
    static func stat(_ answer: [String: Any]) -> Any? {
        lock.withLock {
            guard let path = answer["path"] as? String, !absent(path) else { return nil }
            var answer = answer
            let folder = made[parent(path)]?.first { $0.name == name(path) }?.folder
            if let folder { answer["kind"] = folder ? "folder" : "file" }
            guard answer["kind"] as? String == "file" else { return answer }
            if texts[path] != nil { answer["size"] = bytes(path).count }
            answer["etag"] = etag(path)
            return answer
        }
    }

    /// GET /fs/raw.
    static func raw(_ path: String) -> Data {
        lock.withLock {
            if name(path).contains("shared"), scripted.insert(path).inserted {
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) { lock.withLock { helperWrites(path) } }
            }
            if name(path).contains("swept"), scripted.insert(path).inserted {
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                    lock.withLock {
                        removed.insert(path)
                        announce(path, by: "helper:t-9")
                    }
                }
            }
            return bytes(path)
        }
    }

    /// GET /fs/list as the fixture would answer it, without what was moved away and with what was made.
    static func list(_ answer: [String: Any]) -> [String: Any] {
        lock.withLock {
            guard let folder = answer["path"] as? String, var entries = answer["entries"] as? [[String: Any]] else { return answer }
            if emptied.contains(folder) { entries = [] }
            entries.removeAll { removed.contains($0["path"] as? String ?? "") }
            for one in made[folder] ?? [] where !entries.contains(where: { $0["name"] as? String == one.name }) {
                entries.append(["name": one.name, "path": "\(folder)/\(one.name)", "kind": one.folder ? "folder" : "file", "size": 0, "modified": Fixtures.ago(0), "mediaType": ""])
            }
            entries = entries.map { entry in
                guard entry["kind"] as? String == "file", let path = entry["path"] as? String else { return entry }
                return entry.merging(["etag": etag(path), "size": texts[path] == nil ? entry["size"] ?? 0 : bytes(path).count]) { _, new in new }
            }
            entries.sort { ($0["kind"] as? String == "folder" ? 0 : 1, ($0["name"] as? String ?? "").lowercased()) < ($1["kind"] as? String == "folder" ? 0 : 1, ($1["name"] as? String ?? "").lowercased()) }
            return ["path": folder, "entries": entries]
        }
    }

    /// POST /fs/write, /fs/mkdir, /fs/move and /fs/trash; nil for any other route.
    static func change(_ route: String, _ body: [String: Any]) -> Any? {
        lock.withLock {
            let by = "user"
            switch route {
            case "/fs/write":
                guard let path = body["path"] as? String else { return StubRefusal.invalid("path is required") }
                if name(path).contains("handoff"), scripted.insert(path).inserted { helperWrites(path) }
                if let named = body["if_match"] as? String, !named.isEmpty, absent(path) || named != etag(path) {
                    return StubRefusal(status: 409, type: "file_conflict", message: "the file changed: it is now \(etag(path)), not \(named)")
                }
                let data = (body["content"] as? String).map { Data($0.utf8) } ?? (body["data"] as? String).flatMap { Data(base64Encoded: $0) } ?? Data()
                if absent(path) { place(path, folder: false) }
                texts[path] = data
                versions[path, default: 0] += 1
                announce(path, by: by)
                return ["bytes": data.count, "etag": etag(path)]
            case "/fs/mkdir":
                guard let path = body["path"] as? String else { return StubRefusal.invalid("path is required") }
                if absent(path) { emptied.insert(path) }
                place(path, folder: true)
                announce(path, by: by)
                return ["path": path]
            case "/fs/move":
                guard let from = body["from"] as? String, let to = body["to"] as? String else { return StubRefusal.invalid("from and to are required") }
                guard !absent(from) || from.contains("/.trash/") else { return StubRefusal.missing("path") }
                guard absent(to) else { return StubRefusal(status: 409, type: "conflict", message: "\(name(to)) is already there") }
                let folder = made[parent(from)]?.first { $0.name == name(from) }?.folder ?? !name(from).contains(".")
                if let data = texts[from] ?? (folder ? nil : Fixtures.fileBytes(name(from))) { texts[to] = data }
                versions[to] = versions[from]
                made[parent(from)]?.removeAll { $0.name == name(from) }
                removed.insert(from)
                place(to, folder: folder)
                announce(from, by: by)
                announce(to, by: by)
                return ["path": to]
            case "/fs/trash":
                guard let path = body["path"] as? String, !absent(path) else { return StubRefusal.missing("path") }
                let lies = "\(FileLink.home)/.trash/2026-12-26/\(name(path))"
                texts[lies] = texts[path]
                versions[lies] = versions[path]
                made[parent(path)]?.removeAll { $0.name == name(path) }
                removed.insert(path)
                announce(path, by: by)
                return ["path": lies]
            default:
                return nil
            }
        }
    }

    /// Puts `path` in its folder's listing.
    private static func place(_ path: String, folder: Bool) {
        removed.remove(path)
        if made[parent(path)]?.contains(where: { $0.name == name(path) }) != true { made[parent(path), default: []].append((name(path), folder)) }
    }
}
