import Foundation

/// Whether an engine's node is up, and its last failure in words, as the connection reads it.
struct EngineStatus: Equatable, Sendable {
    /// The node is up; whether dadi answers through it is for the connection to check.
    let running: Bool
    /// The most recent failure, empty when there is none.
    let lastError: String
}

/// How a build reaches dadi: the in-app node (only the app's own traffic) or the device VPN (the whole phone, and the
/// extensions). The connection drives either one the same way.
protocol DadiEngine: AnyObject, Sendable {
    /// Whether the engine carries the whole phone's traffic, so an extension can reach dadi too.
    static var reachesExtensions: Bool { get }
    /// What the service clients send through: a session wired to the node's proxy, or the plain one the VPN routes.
    var session: URLSession { get }

    /// Starts reaching dadi with `code`. `onChange` runs on any thread whenever the engine's state or last error changes.
    static func start(code: SetupCode, onChange: @escaping @Sendable () -> Void) throws -> Self
    /// The engine already running from before this launch (the VPN the system brought up), or nil when there is none.
    static func attach(onChange: @escaping @Sendable () -> Void) async -> Self?
    /// Deletes the saved node, so the next setup code registers a fresh device.
    static func removeState() throws
    /// Deletes what the system holds for this device's connection, when it holds any.
    static func removeProfile()

    /// The engine's current state.
    func status() throws -> EngineStatus
    /// Stops reaching dadi, and stays stopped until the next `start`.
    func stop()
}

// The engine this build uses is chosen when it is compiled: `DADI_VPN` (from `Signing.xcconfig`, with the Network Extension
// entitlement) selects the device VPN; without it the app runs the in-app node, as under a free Personal Team. This is the
// one place the choice is made; nothing else in the app tests the flag.
#if DADI_VPN
/// The device VPN, this build's engine.
typealias Engine = TunnelEngine
#else
/// The in-app node, this build's engine.
typealias Engine = InAppNode
#endif
