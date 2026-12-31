import SwiftUI
import UIKit
@testable import Khisso

/// Where the harness writes its PNGs and reads its control files (`scenes.txt`, `scenario.txt`, `snapshot.txt`, `live.txt`, `nas.txt`,
/// `router.txt`, `hath.txt`, `planner.txt`), one folder above. `khisso-tools/shots.sh` sets `KHISSO_SHOTS`; without it the folder is
/// in the temporary directory, which is where the smoke scenes of CI write. A relative `KHISSO_SHOTS` is taken inside the temporary
/// directory, for a run on the phone, whose files `khisso-tools/shots-phone.sh` copies in and out of the app's container.
let shotsDir: String = {
    let set = ProcessInfo.processInfo.environment["KHISSO_SHOTS"]
    let dir = set.map { $0.hasPrefix("/") ? $0 : NSTemporaryDirectory() + $0 } ?? NSTemporaryDirectory() + "khisso-harness/shots"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    return dir
}()

/// What the stubbed box remembers between requests inside one scene.
enum HarnessState {
    /// True once POST /tasks/:kind/:id/pause was answered; every task then reads as paused until resumed.
    nonisolated(unsafe) static var paused = false
    /// How many times GET /web/tree has been answered since the scene began.
    nonisolated(unsafe) static var webReads = 0
    /// How many times GET /status has been answered since the scene began.
    nonisolated(unsafe) static var statusReads = 0
    /// `ok`, `flaky` (the first read answers, the rest time out), `dead` (none answers), `quiet` (no errors, no devices), `hang` (the browser tree never answers) or `stale` (the first browser tree read answers, the rest time out).
    /// True when `live.txt` says `1`: yaad and hath reads pass through to the real services, writes are refused.
    static var live: Bool { (try? String(contentsOfFile: "\(shotsDir)/../live.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) == "1" }
    /// Hath's agent state for the rest of the scene, over `hath.txt`: a scene flips it to finish the running block mid-scene.
    nonisolated(unsafe) static var hathOverride: String?
    static var nasMode: String { (try? String(contentsOfFile: "\(shotsDir)/../nas.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ok" }
}

final class StubProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host()?.hasSuffix("dadi") == true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { FileBox.closed(self) }

    override func startLoading() {
        guard let url = request.url, let host = url.host() else { return }
        let path = url.path()
        let streaming = path.hasSuffix("/events") || path.hasSuffix("/changes")
        if HarnessState.live, !streaming, host == "yaad.dadi" || host == "hath.dadi" {
            relayLive(url: url, host: host, path: path)
            return
        }
        let routerMode = (try? String(contentsOfFile: "\(shotsDir)/../router.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ok"
        if request.httpMethod == "POST", host == "hath.dadi", path == "/router" {
            if routerMode == "hang" { return }
            if routerMode == "fail" {
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 502, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"error":{"type":"upstream_unreachable","message":"The router could not reach its model."}}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
                return
            }
        }
        if host == "nas.dadi", path == "/status", ["flaky", "dead"].contains(HarnessState.nasMode) {
            HarnessState.statusReads += 1
            if HarnessState.nasMode == "dead" || HarnessState.statusReads > 1 {
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 504, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"error":{"type":"gateway_timeout","message":"the request timed out after 10 s."}}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
                return
            }
        }
        if host == "nas.dadi", path == "/web/tree" {
            if HarnessState.nasMode == "hang" { return }
            HarnessState.webReads += 1
            if HarnessState.nasMode == "stale", HarnessState.webReads > 1 {
                client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 504, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"error":{"type":"gateway_timeout","message":"the request timed out after 10 s."}}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
                return
            }
        }
        // `-filesOffline`: no write of a file reaches the box in this launch.
        if host == "nas.dadi", path == "/fs/write", FileBox.offline {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        // A path under a folder named `unreachable` is the box not answering.
        if host == "nas.dadi", url.absoluteString.contains("unreachable") {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        if host == "chaavi.dadi", Fixtures.vaultMode == "hang", path == "/v1/items" { return }
        if host == "ghar.dadi", Fixtures.gharMode == "hang", path == "/devices" { return }
        if host == "yaad.dadi", Fixtures.plannerMode == "hang", path.hasPrefix("/planner") { return }
        let body: Any? = streaming ? nil : Fixtures.response(host: host, method: request.httpMethod ?? "GET", path: path, body: request.httpMethod == "GET" ? queryItems(url) : bodyData())
        let refusal = body as? StubRefusal
        let status = refusal?.status ?? (body == nil && !streaming ? 404 : 200)
        let sent = request.httpMethod == "GET" ? "" : " \(String(decoding: (try? JSONSerialization.data(withJSONObject: bodyData())) ?? Data(), as: UTF8.self))"
        let line = "\(request.httpMethod ?? "") \(host)\(path)\(sent) -> \(status)\n"
        if let handle = FileHandle(forWritingAtPath: "\(shotsDir)/requests.log") { handle.seekToEndOfFile(); handle.write(Data(line.utf8)); handle.closeFile() }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": streaming ? "text/event-stream" : "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if streaming {
            client?.urlProtocol(self, didLoad: Data(": ok\n\n".utf8))
            if host == "nas.dadi" { FileBox.opened(self) }
            return
        }
        let refused = refusal.map { Data(#"{"error":{"type":"\#($0.type)","message":"\#($0.message)"}}"#.utf8) }
        let data = refused ?? body as? Data ?? body.flatMap { try? JSONSerialization.data(withJSONObject: $0) } ?? Data(#"{"error":{"type":"not_found","message":"no fixture"}}"#.utf8)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// Live mode: reads of the real yaad.dadi and hath.dadi go through; every write is refused.
    private func relayLive(url: URL, host: String, path: String) {
        let method = request.httpMethod ?? "GET"
        let reads: Set<String> = ["/planner/plans", "/planner/tasks", "/counts"]
        guard method == "GET" || (method == "POST" && host == "yaad.dadi" && reads.contains(path)) else {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 403, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(#"{"error":{"type":"refused","message":"Writes are refused in live mode."}}"#.utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        var forwarded = URLRequest(url: url)
        forwarded.httpMethod = method
        forwarded.httpBody = request.httpBody ?? (request.httpBodyStream == nil ? nil : try? JSONSerialization.data(withJSONObject: bodyData()))
        forwarded.setValue("application/json", forHTTPHeaderField: "Content-Type")
        URLSession(configuration: .ephemeral).dataTask(with: forwarded) { [weak self] data, response, error in
            guard let self else { return }
            if let response { self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed) }
            if let data { self.client?.urlProtocol(self, didLoad: data) }
            if let error { self.client?.urlProtocol(self, didFailWithError: error) } else { self.client?.urlProtocolDidFinishLoading(self) }
        }.resume()
    }

    /// A GET's query as a dictionary, so a fixture can answer by `path=` as it answers a write by its body.
    private func queryItems(_ url: URL) -> [String: Any] {
        Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func bodyData() -> [String: Any] {
        if let data = request.httpBody { return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:] }
        guard let stream = request.httpBodyStream else { return [:] }
        stream.open()
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        stream.close()
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}
