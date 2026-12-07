// The xcframework has iOS slices only, so the provider compiles for iOS; `swift test` on the Mac builds this target empty and
// tests DadiTunnelCore.
#if os(iOS)
import Dadi
import DadiTunnelCore
import Foundation
import NetworkExtension
import os

/// The dadi packet-tunnel provider, the iPhone app extension's principal class. It runs dadi's node on the tunnel and applies
/// the addresses, the mesh route and the `*.dadi` DNS the node reports (`TunnelNetwork`). The app writes its configuration
/// (`TunnelConfiguration`) into the VPN profile; the node's state lives in the app group's container.
open class PacketTunnelProvider: NEPacketTunnelProvider {
    /// Messages the app sends through `sendProviderMessage`.
    public enum AppMessage {
        public static let status = Data("status".utf8)
    }

    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.dadi.tunnel", category: "tunnel")
    private let settingsQueue = DispatchQueue(label: "com.dadi.tunnel.settings")
    private var tunnelRemoteAddress = ""

    open override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        do {
            let configuration = try TunnelConfiguration(providerConfiguration: (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration)
            tunnelRemoteAddress = try configuration.controlHost
            let json = try JSONSerialization.data(withJSONObject: configuration.nodeConfig(stateDirectory: try Self.stateDirectory()))
            guard let text = String(data: json, encoding: .utf8) else {
                throw TunnelError.config("node config is not UTF-8")
            }
            let context = Unmanaged.passUnretained(self).toOpaque()
            let result = text.withCString { dadi_start(UnsafeMutablePointer(mutating: $0), onRoutes, onChange, onLog, context) }
            if result != 0 {
                throw TunnelError.node(Self.lastError())
            }
            completionHandler(nil)
        } catch {
            log.error("start failed: \(error.localizedDescription, privacy: .public)")
            completionHandler(error)
        }
    }

    open override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        log.info("stopping, reason \(reason.rawValue, privacy: .public)")
        dadi_stop()
        completionHandler()
    }

    open override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        guard messageData == AppMessage.status else {
            log.error("unknown app message")
            completionHandler?(Self.errorJSON(type: "unknown_message", message: "the tunnel only answers status"))
            return
        }
        guard let status = dadi_status() else {
            let reason = Self.lastError()
            log.error("status failed: \(reason, privacy: .public)")
            completionHandler?(Self.errorJSON(type: "node_not_running", message: reason))
            return
        }
        defer { dadi_free(status) }
        completionHandler?(Data(String(cString: status).utf8))
    }

    /// The node's state directory in the app group's container, which the app also clears on Forget.
    private static func stateDirectory() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TunnelConfiguration.appGroup) else {
            throw TunnelError.config("app group \(TunnelConfiguration.appGroup) is not available to this extension")
        }
        return container.appendingPathComponent(TunnelConfiguration.stateDirectoryName, isDirectory: true)
    }

    /// Applies the node's addresses and routes, with `*.dadi` resolved by MagicDNS.
    fileprivate func apply(routesJSON: String) {
        settingsQueue.async { [self] in
            let settings: NEPacketTunnelNetworkSettings
            do {
                guard let built = try TunnelNetwork.settings(routesJSON: routesJSON, remoteAddress: tunnelRemoteAddress) else {
                    return
                }
                settings = built
            } catch {
                log.error("unreadable route settings \(routesJSON, privacy: .public): \(String(describing: error), privacy: .public)")
                return
            }
            let done = DispatchSemaphore(value: 0)
            setTunnelNetworkSettings(settings) { [log] error in
                if let error {
                    log.error("applying tunnel settings failed: \(error.localizedDescription, privacy: .public)")
                }
                done.signal()
            }
            done.wait()
        }
    }

    fileprivate func logLine(_ line: String) {
        log.info("\(line, privacy: .public)")
    }

    fileprivate func stateChanged() {
        reasserting = false
    }

    /// An app-message reply in the services' `{error:{type,message}}` shape.
    private static func errorJSON(type: String, message: String) -> Data {
        let body = ["error": ["type": type, "message": message]]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            preconditionFailure("a dictionary of strings always serializes")
        }
        return data
    }

    /// The node's most recent failure message. `dadi_last_error` always returns
    /// a C string (empty when the last call succeeded); Swift only sees it as
    /// optional because it is a `char *`.
    private static func lastError() -> String {
        guard let message = dadi_last_error() else {
            preconditionFailure("dadi_last_error always returns a string")
        }
        defer { dadi_free(message) }
        return String(cString: message)
    }
}

/// NetworkExtension drives the provider from its own queues and the node calls
/// back from Go threads; mutable state is confined to `settingsQueue`.
extension PacketTunnelProvider: @unchecked Sendable {}

private func provider(_ context: UnsafeMutableRawPointer?) -> PacketTunnelProvider {
    Unmanaged<PacketTunnelProvider>.fromOpaque(context!).takeUnretainedValue()
}

private let onRoutes: dadi_text_fn = { context, text in
    provider(context).apply(routesJSON: String(cString: text!))
}

private let onChange: dadi_change_fn = { context in
    provider(context).stateChanged()
}

private let onLog: dadi_text_fn = { context, text in
    provider(context).logLine(String(cString: text!))
}
#endif
