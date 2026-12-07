import Dadi
import Foundation
import Network
import os

/// dadi's node running inside the app (Dadi.xcframework's dadi_app_* calls).
/// Only the app's own traffic reaches dadi, through the node's loopback
/// CONNECT proxy; `session` is the URLSession wired to it.
final class InAppNode: DadiEngine, @unchecked Sendable {
    /// The node's state as the app shows it (node.Status in Go); the connection reads `EngineStatus` of it.
    private struct Status: Decodable {
        let backendState: String
        let lastError: String
    }

    /// Why the node failed, in its own words.
    struct NodeError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "node")

    private let onChange: @Sendable () -> Void
    private var proxied: URLSession!
    /// The session wired to the node's proxy; set before `start` returns.
    var session: URLSession { proxied }

    private init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    /// Whether extensions reach dadi through this engine: only the app’s own traffic does.
    static let reachesExtensions = false

    /// Starts the node with `code` and its state under `stateDirectory()`.
    /// `onChange` runs on a node thread whenever its state, peers or last error
    /// change.
    static func start(code: SetupCode, onChange: @escaping @Sendable () -> Void) throws -> InAppNode {
        let node = InAppNode(onChange: onChange)
        let config: [String: String] = [
            "control_url": code.controlUrl,
            "hostname": code.nodeName,
            "auth_key": code.authKey,
            "state_dir": try stateDirectory().path,
        ]
        let json = String(decoding: try JSONSerialization.data(withJSONObject: config), as: UTF8.self)
        let context = Unmanaged.passUnretained(node).toOpaque()
        let port = json.withCString { dadi_app_start(UnsafeMutablePointer(mutating: $0), nodeChanged, nodeLog, context) }
        guard port > 0, let proxyPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw NodeError(message: lastError())
        }
        var proxy = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: proxyPort))
        proxy.allowFailover = false
        let configuration = URLSessionConfiguration.default
        configuration.proxyConfigurations = [proxy]
        configuration.waitsForConnectivity = false
        node.proxied = URLSession(configuration: configuration)
        return node
    }

    /// The in-app node does not outlive the app, so there is never one to attach to.
    static func attach(onChange: @escaping @Sendable () -> Void) async -> InAppNode? { nil }

    /// Where the node keeps its identity: Application Support/dadi/node.
    static func stateDirectory() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appending(path: "dadi/node", directoryHint: .isDirectory)
    }

    /// Removes the node's state directory; one that does not exist is already removed.
    static func removeState() throws {
        let url = try stateDirectory()
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    /// The in-app node leaves nothing with the system.
    static func removeProfile() {}

    /// The node's current status.
    func status() throws -> EngineStatus {
        guard let raw = dadi_app_status() else {
            throw NodeError(message: Self.lastError())
        }
        defer { dadi_free(raw) }
        let status = try JSONDecoder.snakeCase.decode(Status.self, from: Data(String(cString: raw).utf8))
        return EngineStatus(running: status.backendState == "Running", lastError: status.lastError)
    }

    /// Stops the node and its proxy, cancelling what is in flight through it. The session is cancelled, not invalidated: a
    /// request created on an invalidated session raises an Objective-C exception Swift cannot catch, so one racing the stop
    /// would end the app. The few sessions left this way live until the app exits.
    func stop() {
        session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        dadi_app_stop()
    }

    fileprivate func changed() { onChange() }

    fileprivate static func record(_ line: String) {
        log.info("\(line, privacy: .public)")
    }

    /// dadi_last_error's message; the library always returns a string.
    private static func lastError() -> String {
        let raw = dadi_last_error()!
        defer { dadi_free(raw) }
        return String(cString: raw)
    }
}

private extension JSONDecoder {
    static let snakeCase: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()
}

private let nodeChanged: dadi_change_fn = { context in
    Unmanaged<InAppNode>.fromOpaque(context!).takeUnretainedValue().changed()
}

private let nodeLog: dadi_text_fn = { _, text in
    InAppNode.record(String(cString: text!))
}
