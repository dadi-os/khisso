import Foundation
import Observation
import os

/// This device's connection to dadi, the one model every screen reads: its setup code, the in-app node, and whether Hath
/// answers through it. Its states move only through `State.next(on:)`. A launch (and a power off) checks whether the tunnel
/// is up, without starting it: up goes straight in; down rests as `disconnected` (or `off`) until power or the mark asks.
/// An attempt that has not reached dadi within `attemptLimit` stops as `failed`. Once connected, a drop is retried quietly
/// for as long as it lasts. Power off stops the node and is remembered across launches; a failed attempt is not. While the
/// app is in front, `watch` keeps asking, so a box that restarts or a node that wakes from suspension comes back without a
/// tap. The node is the only part that knows how dadi is reached: the device-level VPN that replaces it drives these states.
@MainActor
@Observable
final class Connection {
    /// What the app can show and do right now.
    enum State: Equatable {
        /// No setup code saved; the Join screen asks for one.
        case needsSetup
        /// Asking whether the tunnel is up, without starting it: at launch and after a power off.
        case checking
        /// Hath answered `/health` through the tunnel.
        case connected
        /// The tunnel is down and nothing is reaching for it; power or the mark starts an attempt.
        case disconnected
        /// An attempt is reaching for dadi, or a connection that dropped is coming back. `detail` is the last error while it
        /// retries, for the log, never a screen.
        case connecting(detail: String?)
        /// An attempt did not reach dadi within `attemptLimit`; down until power or the mark asks again.
        case failed
        /// Ankur powered dadi off on this device; down, across launches, until he powers it on.
        case off

        /// The state after `event`; an event a state does not answer leaves it as it is.
        func next(on event: Event) -> State {
            switch (self, event) {
            case (_, .forgot): .needsSetup
            case (_, .joined): .connecting(detail: nil)
            case (_, .launched(let joined)): joined ? .checking : .needsSetup
            case (.needsSetup, _): .needsSetup
            case (_, .poweredOff): .checking
            case (.checking, .checked(let up, let poweredOff)): up && !poweredOff ? .connected : poweredOff ? .off : .disconnected
            case (.connected, .connect): .connected
            case (_, .connect): .connecting(detail: nil)
            case (.checking, .reached), (.connecting, .reached): .connected
            case (.connecting, .timedOut): .failed
            case (.connected, .lost(let detail)), (.connecting, .lost(let detail)): .connecting(detail: detail)
            default: self
            }
        }
    }

    /// What moves the state.
    enum Event: Equatable {
        /// The app launched; `joined` when a setup code is saved.
        case launched(joined: Bool)
        /// The tunnel check answered: `up`, and whether dadi is powered off here (then it rests off, never connects).
        case checked(up: Bool, poweredOff: Bool)
        /// Power, the mark or the watch asked for a fresh attempt.
        case connect
        /// Hath answered through the tunnel.
        case reached
        /// An attempt ran past `attemptLimit`.
        case timedOut
        /// The tunnel or Hath stopped answering, with the last error.
        case lost(detail: String?)
        /// Ankur powered dadi off; the app checks the tunnel again and rests off.
        case poweredOff
        /// A setup code was saved.
        case joined
        /// This device's setup code was deleted.
        case forgot
    }

    private(set) var state: State = .checking {
        didSet { stateChanged(from: oldValue) }
    }
    /// dadi's services over this device's node; set once the node is running.
    private(set) var services: Services?
    /// This device's name on dadi.
    private(set) var nodeName: String?
    /// Whether this launch has been online yet: until it has, the full-screen connecting view is shown; after, Home stays on screen.
    private(set) var everOnline = false
    /// When an online connection stopped hearing from dadi; nil while online or before it has ever been online.
    private(set) var interruptedAt: Date?

    private var node: InAppNode?
    /// When the attempt in progress began; nil once it reached dadi, so a later drop is retried without a bound.
    private var attemptStarted: ContinuousClock.Instant?
    /// The node could not start and is started again after `startWait`, which grows with each failure.
    private var startFailed = false
    private var startWait = Connection.firstStartWait
    private var nextStart: ContinuousClock.Instant?
    private var checking = false
    /// The node changed while a check was running, so another follows it.
    private var recheck = false
    /// Health checks missed in a row while online.
    private var misses = 0
    /// When Hath last stopped answering; nil while it answers.
    private var unansweredSince: ContinuousClock.Instant?
    /// The app just returned to the foreground and Hath has not answered since.
    /// iOS suspends the node in the background, so a miss now means a stale
    /// node, not a dropped request, and the node restarts at once.
    private var awaitingFirstAnswerAfterForeground = false

    /// How often an online connection checks Hath, and how long one check waits.
    private static let onlineEvery: Duration = .seconds(10)
    private static let onlineTimeout: TimeInterval = 6
    /// How often a connection that is not online yet checks Hath, and how long
    /// one check waits: short, so the moment the node can reach the box the
    /// app is online, not one backoff later.
    private static let connectingEvery: Duration = .seconds(1)
    private static let connectingTimeout: TimeInterval = 3
    /// The first wait before a node that failed to start is started again, doubled after each failure up to `longestStartWait`.
    static let firstStartWait: Duration = .seconds(1)
    static let longestStartWait: Duration = .seconds(15)
    /// Checks missed in a row before an online connection says it is reconnecting.
    private static let allowedMisses = 2
    /// How long Hath may be quiet while connecting before the screen says so.
    private static let quietBeforeSaying: Duration = .seconds(5)
    /// How long Hath may be quiet before the node is restarted.
    private static let restartAfter: Duration = .seconds(60)
    /// How long the launch check waits for Hath through a running tunnel.
    private static let checkTimeout: TimeInterval = 2
    /// How long one attempt to reach dadi lasts before it stops as `failed`.
    static let attemptLimit: Duration = .seconds(20)
    /// Where power off is remembered.
    private static let poweredOffKey = "connection.poweredOff"
    private let log = Logger(subsystem: "com.dadi.khisso", category: "connection")

    /// A connection that is started by `start`.
    init() {}

    /// A connection that only shows `state` until started, for the screenshot tour's held screens.
    init(showing state: State) {
        self.state = state
    }

    /// Whether Ankur powered dadi off on this device.
    static var poweredOff: Bool {
        get { UserDefaults.standard.bool(forKey: poweredOffKey) }
        set { UserDefaults.standard.set(newValue, forKey: poweredOffKey) }
    }

    /// Moves the state on `event`, logged.
    private func apply(_ event: Event) {
        let next = state.next(on: event)
        guard next != state else { return }
        log.info("\(String(describing: self.state), privacy: .public) → \(String(describing: next), privacy: .public) on \(String(describing: event), privacy: .public)")
        state = next
    }

    /// At launch: asks for a setup code when none is saved, else checks whether the tunnel is up without starting it.
    func start() {
        #if DEBUG && targetEnvironment(simulator)
        if LiveReadOnly.active {
            nodeName = "simulator (read-only)"
            services = Services(session: LiveReadOnly.session())
            apply(.launched(joined: true))
            apply(.connect)
            return
        }
        #endif
        do {
            let code = try SetupStore.load()
            nodeName = code?.nodeName
            apply(.launched(joined: code != nil))
        } catch {
            log.error("reading the setup code: \(error.localizedDescription, privacy: .public)")
            apply(.launched(joined: false))
        }
        Task { await checkTunnel() }
    }

    /// Answers `checking`: up when a running tunnel reaches Hath within `checkTimeout`. The in-app node does not outlive the
    /// app, so a cold launch finds it down; the device VPN that replaces it will often be up.
    func checkTunnel() async {
        guard state == .checking else { return }
        var up = false
        if node != nil, let hath = services?.hath {
            up = (try? await hath.health(timeout: Self.checkTimeout)) != nil
        }
        apply(.checked(up: up, poweredOff: Self.poweredOff))
    }

    /// Starts the node on the saved setup code; a node that does not start is started again after a growing wait.
    private func startNode() {
        do {
            guard let code = try SetupStore.load() else { return apply(.forgot) }
            try run(code)
            startFailed = false
            startWait = Self.firstStartWait
            nextStart = nil
        } catch {
            startFailedNow(error)
        }
    }

    /// Saves a pasted setup code as this device's identity and joins dadi with
    /// it. Any earlier node state is removed so the code's key registers a
    /// fresh device.
    func join(pasted: String) throws {
        let code = try SetupCode(pasted: pasted)
        stopNode()
        dropServices()
        try FileManager.default.removeItemIfPresent(at: try Self.stateDirectory())
        try SetupStore.save(code)
        Self.poweredOff = false
        attemptStarted = .now
        apply(.joined)
        do {
            try run(code)
        } catch {
            startFailedNow(error)
        }
    }

    /// Stops the node and deletes this device's setup code and node state.
    func forget() {
        Self.poweredOff = false
        attemptStarted = nil
        stopNode()
        dropServices()
        do {
            try SetupStore.delete()
            try FileManager.default.removeItemIfPresent(at: try Self.stateDirectory())
            startFailed = false
            nextStart = nil
            apply(.forgot)
        } catch {
            log.error("forgetting this device failed, joining again with the saved code: \(error.localizedDescription, privacy: .public)")
            start()
        }
    }

    /// Takes the node down and brings it back up on the saved setup code: the minute-long silence restart, a node that failed
    /// to start, and a fresh request (`connect`) all go through here. A node that reports running can still hold a dead
    /// path to the box after it restarts, and only a new node finds the box again.
    func restartNode() {
        stopNode()
        startNode()
    }

    /// A fresh attempt to reach dadi, bounded by `attemptLimit`: from the power orb, the દાદી mark, the Reconnecting line or
    /// the watch. Powers dadi on when it was off. Nothing before joining or while connected.
    func connect() {
        guard state != .needsSetup, state != .connected, state != .checking else { return }
        Self.poweredOff = false
        attemptStarted = .now
        startWait = Self.firstStartWait
        nextStart = nil
        unansweredSince = nil
        misses = 0
        apply(.connect)
        restartNode()
    }

    /// Powers dadi off on this device: stops the node, remembers it across launches, and checks the tunnel again, which
    /// rests off.
    func powerOff() {
        guard state != .needsSetup else { return }
        Self.poweredOff = true
        stopNode()
        attemptStarted = nil
        startFailed = false
        nextStart = nil
        apply(.poweredOff)
        Task { await checkTunnel() }
    }

    /// The wait before the next start after one that failed after `wait`: twice as long, up to `longestStartWait`.
    static func startWait(after wait: Duration) -> Duration {
        min(wait * 2, longestStartWait)
    }

    /// Checks Hath until cancelled: every ten seconds while online and every
    /// second while not, starting again a node that failed to start (after its
    /// growing wait), and taking down and up one Hath has not answered through
    /// for a minute.
    func watch() async {
        while !Task.isCancelled {
            let wait: Duration
            switch state {
            case .needsSetup, .checking, .disconnected, .failed, .off:
                wait = Self.connectingEvery
            case .connecting, .connected:
                if state != .connected, let attemptStarted, ContinuousClock.now - attemptStarted >= Self.attemptLimit {
                    attemptFailed()
                    wait = Self.connectingEvery
                    break
                }
                if startFailed {
                    if let nextStart, ContinuousClock.now >= nextStart { restartNode() }
                    wait = Self.connectingEvery
                    break
                }
                if let since = unansweredSince, ContinuousClock.now - since >= Self.restartAfter {
                    log.info("restarting the node after a minute without an answer from Hath")
                    unansweredSince = nil
                    misses = 0
                    restartNode()
                }
                await check()
                wait = state == .connected ? Self.onlineEvery : Self.connectingEvery
            }
            do { try await Task.sleep(for: wait) } catch { return }
        }
    }

    /// Checks Hath again when the app returns to the foreground. A node iOS
    /// suspended answers nothing, so if this first check is missed the node is
    /// restarted at once instead of after a minute.
    func refresh() {
        guard node != nil else { return }
        awaitingFirstAnswerAfterForeground = true
        nodeChanged()
    }

    private func run(_ code: SetupCode) throws {
        unansweredSince = nil
        awaitingFirstAnswerAfterForeground = false
        misses = 0
        nodeName = code.nodeName
        let started = try InAppNode.start(code: code, stateDirectory: try Self.stateDirectory()) { [weak self] in
            Task { @MainActor in self?.nodeChanged() }
        }
        node = started
        if let services {
            services.transport.replace(with: started.session)
        } else {
            services = Services(session: started.session)
        }
        log.info("node started as \(code.nodeName, privacy: .public)")
    }

    private func nodeChanged() {
        guard let node else { return }
        do {
            let status = try node.status()
            guard status.running else {
                apply(.lost(detail: status.lastError.isEmpty ? nil : status.lastError))
                return
            }
            checkHath()
        } catch {
            apply(.lost(detail: error.localizedDescription))
            log.error("node status: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Asks Hath for `/health` in the background; one check runs at a time.
    private func checkHath() {
        Task { await check() }
    }

    /// Asks Hath for `/health`. A check asked for while one runs is not
    /// dropped: it runs as soon as that one ends, so the node coming up mid-check
    /// is noticed at once. While connecting, a miss is only spoken after a few
    /// quiet seconds; while online it is forgiven until `allowedMisses` in a
    /// row, since one dropped request is not a lost box.
    private func check() async {
        guard let hath = services?.hath else { return }
        guard !checking else {
            recheck = true
            return
        }
        checking = true
        defer { checking = false }
        repeat {
            recheck = false
            let online = state == .connected
            do {
                _ = try await hath.health(timeout: online ? Self.onlineTimeout : Self.connectingTimeout)
                misses = 0
                unansweredSince = nil
                awaitingFirstAnswerAfterForeground = false
                attemptStarted = nil
                apply(.reached)
            } catch is CancellationError {
                return
            } catch {
                if awaitingFirstAnswerAfterForeground {
                    awaitingFirstAnswerAfterForeground = false
                    log.info("restarting the node: Hath did not answer after the app returned to the foreground")
                    restartNode()
                    return
                }
                misses += 1
                let since = unansweredSince ?? .now
                unansweredSince = since
                log.error("hath health: \(error.localizedDescription, privacy: .public)")
                if online {
                    if misses >= Self.allowedMisses {
                        apply(.lost(detail: "dadi isn't answering: \(error.localizedDescription)"))
                    }
                } else if ContinuousClock.now - since >= Self.quietBeforeSaying {
                    apply(.lost(detail: "dadi isn't answering yet: \(error.localizedDescription)"))
                }
            }
        } while recheck && state != .connected
    }

    /// Keeps what Home needs across states: when it went quiet, that it was online, and which services it is live on.
    private func stateChanged(from old: State) {
        switch state {
        case .connected:
            everOnline = true
            interruptedAt = nil
        case .connecting:
            if old == .connected { interruptedAt = .now }
        case .needsSetup, .checking, .disconnected, .failed, .off:
            everOnline = false
            interruptedAt = nil
        }
    }

    /// Stops the node. The services stay: their transport still points at the stopped node's session, so requests fail as
    /// ordinary errors until the next node replaces it.
    private func stopNode() {
        node?.stop()
        node = nil
    }

    /// Drops this device's services, for a new identity: what was built on them belongs to the old one.
    private func dropServices() {
        services = nil
    }

    /// The attempt ran out of time: the node stops and the mark offers power and Forget.
    private func attemptFailed() {
        log.error("dadi did not answer within \(Self.attemptLimit.components.seconds, privacy: .public) s; stopping until asked again")
        stopNode()
        attemptStarted = nil
        startFailed = false
        nextStart = nil
        apply(.timedOut)
    }

    /// The node did not start: it stays connecting and is started again after a wait that doubles each time, logged.
    private func startFailedNow(_ error: Error) {
        let wait = startFailed ? Self.startWait(after: startWait) : Self.firstStartWait
        startFailed = true
        startWait = wait
        nextStart = .now + wait
        log.error("the node did not start (again in \(wait.components.seconds, privacy: .public) s): \(error.localizedDescription, privacy: .public)")
        apply(.lost(detail: error.localizedDescription))
    }

    /// Where the node keeps its identity: Application Support/dadi/node.
    static func stateDirectory() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appending(path: "dadi/node", directoryHint: .isDirectory)
    }
}

private extension FileManager {
    /// Removes `url`; a path that does not exist is already removed.
    func removeItemIfPresent(at url: URL) throws {
        guard fileExists(atPath: url.path) else { return }
        try removeItem(at: url)
    }
}
