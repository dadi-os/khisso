import Foundation

/// What the app hands the packet-tunnel extension through the VPN profile's `providerConfiguration`, and the fixed names the two
/// share. The setup code's three fields are all it needs: the node state lives in the app group's container, so no Keychain
/// sharing is involved.
public struct TunnelConfiguration: Equatable, Sendable {
    /// The App Group the app and the extensions share; the node's state lives in its container.
    public static let appGroup = "group.com.dadi.khisso"
    /// The node's state directory inside the app group's container.
    public static let stateDirectoryName = "tailscale"
    /// The extension's bundle identifier.
    public static let providerBundleIdentifier = "com.dadi.khisso.tunnel"
    /// The VPN's name in Settings.
    public static let displayName = "dadi"

    /// The keys of `providerConfiguration`.
    public enum Key {
        /// The Headscale control URL.
        public static let controlURL = "control_url"
        /// This device's name on dadi.
        public static let hostname = "hostname"
        /// The setup code's preauth key, present only until the node has registered.
        public static let authKey = "auth_key"
    }

    /// The Tailscale state file inside the state directory; its presence means the node has registered.
    public static let stateFileName = "tailscaled.state"

    /// The preauth key to hand the tunnel: `key` until the node has saved its identity in `stateDirectory`, nil after, so a
    /// restart never carries an expired key.
    public static func handoffKey(_ key: String, stateDirectory: URL) -> String? {
        FileManager.default.fileExists(atPath: stateDirectory.appendingPathComponent(stateFileName).path) ? nil : key
    }

    /// The Headscale control URL.
    public let controlURL: String
    /// This device's name on dadi.
    public let hostname: String
    /// The preauth key for the first login; nil once the node has registered, so a saved node restarts on its own identity.
    public let authKey: String?

    /// A configuration for `controlURL` and `hostname`, with `authKey` while the device has not registered yet.
    public init(controlURL: String, hostname: String, authKey: String?) {
        self.controlURL = controlURL
        self.hostname = hostname
        self.authKey = authKey
    }

    /// Reads the profile's `providerConfiguration`; a missing control URL or hostname fails with its name.
    public init(providerConfiguration: [String: Any]?) throws {
        guard let providerConfiguration else {
            throw TunnelError.config("the VPN configuration has no provider configuration")
        }
        func required(_ key: String) throws -> String {
            guard let value = providerConfiguration[key] as? String, !value.isEmpty else {
                throw TunnelError.config("\(key) is missing from the VPN configuration")
            }
            return value
        }
        controlURL = try required(Key.controlURL)
        _ = try Self.host(of: controlURL)
        hostname = try required(Key.hostname)
        authKey = (providerConfiguration[Key.authKey] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The dictionary stored in the VPN profile.
    public var providerConfiguration: [String: Any] {
        var out: [String: Any] = [Key.controlURL: controlURL, Key.hostname: hostname]
        if let authKey { out[Key.authKey] = authKey }
        return out
    }

    /// The control server's host, which names the tunnel's remote end.
    public var controlHost: String {
        get throws { try Self.host(of: controlURL) }
    }

    /// The JSON the Go node starts from (`node.Config`), with its state under `stateDirectory`.
    public func nodeConfig(stateDirectory: URL) -> [String: String] {
        [
            "control_url": controlURL,
            "hostname": hostname,
            "auth_key": authKey ?? "",
            "state_dir": stateDirectory.path,
        ]
    }

    /// The host of `controlURL`, or a failure when it has none.
    private static func host(of controlURL: String) throws -> String {
        guard let host = URL(string: controlURL)?.host, !host.isEmpty else {
            throw TunnelError.config("control_url has no host")
        }
        return host
    }
}

/// A failure starting the tunnel. It carries its message across the process boundary, where the app reads it with
/// `fetchLastDisconnectError`.
public enum TunnelError: LocalizedError, CustomNSError {
    case config(String)
    case node(String)

    /// The message shown for the failure.
    public var errorDescription: String? {
        switch self {
        case .config(let message): "dadi tunnel configuration: \(message)"
        case .node(let message): "dadi could not start: \(message)"
        }
    }

    /// The error domain NetworkExtension reports it under.
    public static var errorDomain: String { "com.dadi.tunnel" }

    /// The message, in the form that survives the process boundary.
    public var errorUserInfo: [String: Any] {
        [NSLocalizedDescriptionKey: errorDescription ?? ""]
    }
}
