import DadiTunnelCore
import Foundation
import NetworkExtension
import os

/// The device VPN engine: dadi's node runs in the packet-tunnel extension, which the system lists as a VPN named dadi, so the
/// whole phone and the other extensions reach `*.dadi`. The app installs the VPN profile from the saved setup code, turns the
/// tunnel on and off, and reads its status; Connect On Demand brings it back by itself until the owner powers off, which saves the
/// profile with on demand disabled. The service clients use a plain session, since the system routes `*.dadi`.
final class TunnelEngine: DadiEngine, @unchecked Sendable {
    /// A plain session: the tunnel carries `*.dadi`, so no proxy is involved.
    let session: URLSession

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "tunnel")
    /// Profile changes and starts run one after another, in the order the connection asked.
    private static let lane = Lane()

    private let onChange: @Sendable () -> Void
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let manager = OSAllocatedUnfairLock<NETunnelProviderManager?>(uncheckedState: nil)

    /// What the engine knows of the tunnel.
    private struct State {
        var phase = TunnelPhase.off
        var lastError = ""
        var observer: NSObjectProtocol?
    }

    private init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    deinit {
        if let observer = state.withLockUnchecked({ $0.observer }) { NotificationCenter.default.removeObserver(observer) }
    }

    /// Whether extensions reach dadi through this engine: the VPN carries the whole phone.
    static let reachesExtensions = true

    /// Installs or updates the VPN profile for `code`, with on demand enabled, and starts the tunnel. It returns at once; the
    /// profile and the tunnel come up behind it and `status()` follows them.
    static func start(code: SetupCode, onChange: @escaping @Sendable () -> Void) throws -> TunnelEngine {
        let engine = TunnelEngine(onChange: onChange)
        lane.enqueue { await engine.up(code) }
        return engine
    }

    /// The tunnel the system already brought up (on demand), waiting a few seconds for one that is still starting.
    static func attach(onChange: @escaping @Sendable () -> Void) async -> TunnelEngine? {
        guard let existing = try? await loadManager(), existing.isEnabled else { return nil }
        let engine = TunnelEngine(onChange: onChange)
        engine.bind(existing)
        for _ in 0..<50 where engine.phase == .starting { try? await Task.sleep(for: .milliseconds(100)) }
        guard engine.phase == .running else {
            engine.unbind()
            return nil
        }
        return engine
    }

    /// The node's state is in the app group's container, where the extension keeps it.
    static func stateDirectory() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TunnelConfiguration.appGroup) else {
            throw TunnelError.config("app group \(TunnelConfiguration.appGroup) is not available to the app")
        }
        return container.appendingPathComponent(TunnelConfiguration.stateDirectoryName, isDirectory: true)
    }

    /// Removes the node's state once the tunnel before it has stopped.
    static func removeState() throws {
        let url = try stateDirectory()
        lane.enqueue {
            do {
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            } catch {
                log.error("removing the node state failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Removes the VPN profile once the tunnel before it has stopped.
    static func removeProfile() {
        lane.enqueue {
            do {
                try await loadManager()?.removeFromPreferences()
            } catch {
                log.error("removing the VPN profile failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// The tunnel's state: running once the extension is up.
    func status() throws -> EngineStatus {
        state.withLock { EngineStatus(running: $0.phase == .running, lastError: $0.lastError) }
    }

    /// Stops the tunnel and saves the profile with on demand disabled, so the system does not bring it back.
    func stop() {
        session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        Self.lane.enqueue { await self.down() }
    }

    private var phase: TunnelPhase { state.withLock { $0.phase } }

    private func up(_ code: SetupCode) async {
        do {
            let manager = try await Self.loadManager() ?? NETunnelProviderManager()
            let key = TunnelConfiguration.handoffKey(code.authKey, stateDirectory: try Self.stateDirectory())
            let configuration = TunnelConfiguration(controlURL: code.controlUrl, hostname: code.nodeName, authKey: key)
            try TunnelProfile.apply(configuration, enabled: true, to: manager)
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
            bind(manager)
            try manager.connection.startVPNTunnel()
            Self.log.info("tunnel start requested for \(code.nodeName, privacy: .public)")
        } catch {
            fail(error)
        }
    }

    private func down() async {
        do {
            guard let manager = try await Self.loadManager() else { return }
            manager.isOnDemandEnabled = false
            try await manager.saveToPreferences()
            manager.connection.stopVPNTunnel()
            for _ in 0..<50 where TunnelPhase(manager.connection.status) != .off { try? await Task.sleep(for: .milliseconds(100)) }
            unbind()
        } catch {
            fail(error)
        }
    }

    /// Follows `manager`'s connection status.
    private func bind(_ manager: NETunnelProviderManager) {
        unbind()
        self.manager.withLockUnchecked { $0 = manager }
        let observer = NotificationCenter.default.addObserver(forName: .NEVPNStatusDidChange, object: manager.connection, queue: nil) { [weak self] note in
            guard let self, let connection = note.object as? NEVPNConnection else { return }
            self.update(from: connection)
        }
        state.withLockUnchecked { $0.observer = observer }
        update(from: manager.connection)
    }

    private func unbind() {
        manager.withLock { $0 = nil }
        if let observer = state.withLockUnchecked({ let o = $0.observer; $0.observer = nil; return o }) { NotificationCenter.default.removeObserver(observer) }
    }

    /// Takes the connection's status; a tunnel that went down reports why.
    private func update(from connection: NEVPNConnection) {
        let phase = TunnelPhase(connection.status)
        state.withLock { $0.phase = phase }
        if phase == .off {
            connection.fetchLastDisconnectError { [weak self] error in
                guard let self, let error else { return }
                self.state.withLock { $0.lastError = error.localizedDescription }
                Self.log.error("tunnel stopped: \(error.localizedDescription, privacy: .public)")
                self.onChange()
            }
        } else {
            state.withLock { $0.lastError = "" }
        }
        onChange()
    }

    private func fail(_ error: Error) {
        Self.log.error("tunnel: \(error.localizedDescription, privacy: .public)")
        state.withLock { $0.lastError = error.localizedDescription }
        onChange()
    }

    /// This app's VPN profile, or nil when none is installed.
    private static func loadManager() async throws -> NETunnelProviderManager? {
        try await NETunnelProviderManager.loadAllFromPreferences().first {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == TunnelConfiguration.providerBundleIdentifier
        }
    }

    /// Runs operations one after another, in the order they were queued.
    private final class Lane: Sendable {
        private let tail = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

        /// Queues `operation` behind everything queued before it.
        func enqueue(_ operation: @escaping @Sendable () async -> Void) {
            tail.withLock { previous in
                let before = previous
                previous = Task {
                    await before?.value
                    await operation()
                }
            }
        }
    }
}
