#if DEBUG && targetEnvironment(simulator)
import Foundation
import os

/// The simulator's direct transport, for looking at the app over real dadi data without joining the mesh. `-liveReadOnly`
/// sends plain HTTP to the services the Mac already reaches; `-snapshot <dir>` serves a recorded snapshot instead
/// (`khisso-tools/snapshot.sh`), with its dates moved to today. Either way every write is refused here, before it leaves
/// the app: the refusal is a 403 `read_only_live_mode`, which the app's own error and toast paths show. Not compiled into
/// device or Release builds.
enum LiveReadOnly {
    /// The error type of a refused write.
    static let refusalType = "read_only_live_mode"

    /// True when the app was launched with `-liveReadOnly`.
    static var enabled: Bool { CommandLine.arguments.contains("-liveReadOnly") }

    /// The snapshot folder named by `-snapshot`, or set by the screenshot harness.
    nonisolated(unsafe) static var snapshot: URL? = {
        let arguments = CommandLine.arguments
        guard let at = arguments.firstIndex(of: "-snapshot"), arguments.indices.contains(at + 1) else { return nil }
        return URL(fileURLWithPath: arguments[at + 1], isDirectory: true)
    }()

    /// The box file or folder named by `-openFile <file:// link>`, which the first screen that opens links shows at once:
    /// how a run looks at one real file without a message that links it.
    static var fileToOpen: String? {
        let arguments = CommandLine.arguments
        guard let at = arguments.firstIndex(of: "-openFile"), arguments.indices.contains(at + 1) else { return nil }
        return arguments[at + 1]
    }

    /// Whether the app runs on this transport instead of the node.
    static var active: Bool { enabled || snapshot != nil }

    /// The query endpoints that are POSTs: Yaad's planner reads and Nas's search by name send their question in the body
    /// and change nothing.
    private static let readPosts: Set<String> = ["yaad.dadi/planner/plans", "yaad.dadi/planner/tasks", "nas.dadi/fs/find"]

    /// Whether a request may leave the app: reads, and the planner's query POSTs.
    static func allows(method: String, host: String, path: String) -> Bool {
        switch method.uppercased() {
        case "GET", "HEAD": true
        case "POST": readPosts.contains(host + path)
        default: false
        }
    }

    /// A session that refuses writes (and serves the snapshot when there is one); reads go to `http://<service>.dadi`.
    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.protocolClasses = [GuardProtocol.self]
        return URLSession(configuration: configuration)
    }

    static let log = Logger(subsystem: "com.dadi.khisso", category: "live-read-only")

    /// Appends one line to `live-requests.log` in the app's temporary folder, so a run can show what it sent.
    static func record(_ line: String) {
        let url = URL.temporaryDirectory.appending(path: "live-requests.log", directoryHint: .notDirectory)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data((line + "\n").utf8))
    }
}

/// Refuses writes to `*.dadi`, and with a snapshot serves every read from it. Without a snapshot, allowed requests are not
/// claimed and go to the network as usual (they are logged as they are asked about).
final class GuardProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url, let host = url.host(), host.hasSuffix(".dadi") else { return false }
        let method = request.httpMethod ?? "GET"
        let allowed = LiveReadOnly.allows(method: method, host: host, path: url.path())
        LiveReadOnly.record("\(allowed ? "SEND" : "REFUSED") \(method) \(host)\(url.path())")
        return !allowed || LiveReadOnly.snapshot != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let host = url.host() else { return }
        let method = request.httpMethod ?? "GET"
        guard LiveReadOnly.allows(method: method, host: host, path: url.path()) else {
            LiveReadOnly.log.error("refused \(method, privacy: .public) \(host, privacy: .public)\(url.path(), privacy: .public): read-only live mode")
            reply(url, 403, error: (LiveReadOnly.refusalType, "Read-only live mode: \(method) \(host)\(url.path()) was not sent."))
            return
        }
        guard let directory = LiveReadOnly.snapshot else { return }
        if url.path().hasSuffix("/events") || url.path().hasSuffix("/changes") {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(": snapshot\n\n".utf8))
            return
        }
        do {
            let body = try Snapshot(directory: directory).response(host: host, method: method, path: url.path(), body: requestBody())
            reply(url, 200, body: body)
        } catch let missing as Snapshot.Missing {
            reply(url, 404, error: ("not_found", "No snapshot file for \(missing.file)."))
        } catch {
            reply(url, 500, error: ("snapshot_unreadable", error.localizedDescription))
        }
    }

    private func requestBody() -> [String: Any] {
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var collected = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                collected.append(buffer, count: n)
            }
            data = collected
        }
        return data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }

    private func reply(_ url: URL, _ status: Int, body: Data? = nil, error: (type: String, message: String)? = nil) {
        let payload = body ?? (try? JSONSerialization.data(withJSONObject: ["error": ["type": error?.type ?? "", "message": error?.message ?? ""]])) ?? Data()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: payload)
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// A recorded snapshot folder: `<service>/<path>.json` per read, plus `manifest.json` with `taken_at`. Answers are the
/// recorded bytes with every date moved by whole days so the snapshot's day is today.
struct Snapshot {
    /// A read the snapshot has no file for.
    struct Missing: Error { let file: String }

    let directory: URL

    /// The answer to a request, from the snapshot.
    func response(host: String, method: String, path: String, body: [String: Any]) throws -> Data {
        let shift = try dayShift()
        let service = String(host.dropLast(".dadi".count))
        var file = service + path + ".json"
        if method == "POST", path == "/planner/tasks" {
            let key = (body["on"] as? String).flatMap { Self.shiftDate($0, days: -shift) } ?? "someday"
            file = "yaad/planner/tasks/\(key).json"
        }
        let url = directory.appending(path: file, directoryHint: .notDirectory)
        guard let data = try? Data(contentsOf: url) else { throw Missing(file: file) }
        var json = try JSONSerialization.jsonObject(with: data)
        if method == "POST", path == "/planner/plans", var object = json as? [String: Any] {
            object["items"] = (object["items"] as? [[String: Any]] ?? []).map { Self.moved($0, days: shift) as! [String: Any] }.filter { Self.overlaps($0, body) }
            json = object
        } else {
            json = Self.moved(json, days: shift)
        }
        return try JSONSerialization.data(withJSONObject: json)
    }

    /// Whole days between the snapshot's day and today.
    private func dayShift() throws -> Int {
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: directory.appending(path: "manifest.json"))) as? [String: Any]
        guard let text = manifest?["taken_at"] as? String, let taken = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) else { throw Missing(file: "manifest.json taken_at") }
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: taken), to: calendar.startOfDay(for: .now)).day!
    }

    private static func overlaps(_ plan: [String: Any], _ query: [String: Any]) -> Bool {
        let parse = { (value: Any?) in (value as? String).flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) } }
        guard let start = parse(plan["start_at"]) else { return false }
        return start < (parse(query["to"]) ?? .distantFuture) && (parse(plan["end_at"]) ?? start) >= (parse(query["from"]) ?? .distantPast)
    }

    /// `json` with every date-time and date string moved by `days`.
    private static func moved(_ json: Any, days: Int) -> Any {
        if let array = json as? [Any] { return array.map { moved($0, days: days) } }
        if let object = json as? [String: Any] { return object.mapValues { moved($0, days: days) } }
        guard let text = json as? String, text.count >= 10, text.count <= 35, text.first == "2" else { return json }
        return shiftInstant(text, days: days) ?? shiftDate(text, days: days) ?? text
    }

    private static func shiftDate(_ text: String, days: Int) -> String? {
        guard text.count == 10, let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return nil }
        return Calendar.current.date(byAdding: .day, value: days, to: date)!.formatted(.iso8601.year().month().day())
    }

    /// An ISO 8601 instant moved by `days`, written in the style it came in: milliseconds or whole seconds, its offset.
    private static func shiftInstant(_ text: String, days: Int) -> String? {
        for fractional in [true, false] {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
            guard let date = formatter.date(from: text) else { continue }
            if !text.hasSuffix("Z"), let offset = text.suffix(6).first.flatMap({ "+-".contains($0) ? $0 : nil }), let hours = Int(text.suffix(5).prefix(2)), let minutes = Int(text.suffix(2)) {
                formatter.timeZone = TimeZone(secondsFromGMT: (offset == "-" ? -1 : 1) * (hours * 3600 + minutes * 60))
            }
            return formatter.string(from: Calendar.current.date(byAdding: .day, value: days, to: date)!)
        }
        return nil
    }
}
#endif
