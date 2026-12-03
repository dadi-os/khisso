import Foundation
import Observation
import os

/// This device's connection to dadi, the one model every screen reads: its setup code, the in-app node, and whether Hath
/// answers through it. At launch a device with a saved setup code joins by itself; an attempt that has not reached dadi
/// within `attemptLimit` stops as `failed`, and the mark offers power and Forget. Once online, a drop is retried quietly
/// for as long as it lasts. Power off stops the node and is remembered across launches; a failed attempt is not. While the
/// app is in front, `watch` keeps asking, so a box that restarts or a node that wakes from suspension comes back without a
/// tap. The node is the only part that knows how dadi is reached: a device-level VPN that replaces it drives these states.
@MainActor
@Observable
final class Connection {
    /// What the app can show and do right now.
    enum State: Equatable {
        /// No setup code saved; the Join screen asks for one.
        case needsSetup
        /// The node is starting or logging in, or Hath has not answered yet. `detail` is the last error while it retries,
        /// for the log, never a screen.
        case connecting(detail: String?)
        /// Hath answered `/health` through the node.
        case online
        /// An attempt did not reach dadi within `attemptLimit`; the node is stopped until power or the mark asks again.
        case failed
        /// Ankur powered dadi off on this device; the node stays stopped, across launches, until he powers it on.
        case off
    }

    private(set) var state: State = .connecting(detail: nil) {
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

    /// Loads the saved setup code and starts the node, or asks for a code; stays off while powered off.
    func start() {
        #if DEBUG && targetEnvironment(simulator)
        if LiveReadOnly.active {
            nodeName = "simulator (read-only)"
            services = Services(session: LiveReadOnly.session())
            if state != .online { state = .connecting(detail: nil) }
            return
        }
        #endif
        do {
            guard let code = try SetupStore.load() else {
                state = .needsSetup
                return
            }
            guard !Self.poweredOff else {
                state = .off
                return
            }
            if attemptStarted == nil && state != .online { attemptStarted = .now }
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
            state = .needsSetup
        } catch {
            log.error("forgetting this device failed, joining again with the saved code: \(error.localizedDescription, privacy: .public)")
            start()
        }
    }

    /// Takes the node down and brings it back up on the saved setup code: the minute-long silence restart, a node that failed
    /// to start, and a fresh request (`reconnect`) all go through here. A node that reports running can still hold a dead
    /// path to the box after it restarts, and only a new node finds the box again.
    func restartNode() {
        stopNode()
        start()
    }

    /// A fresh attempt to join dadi, from the power button, the દાદી mark or the Reconnecting line: the waits start over and
    /// the node is taken down and up at once. Nothing while powered off: only power brings it back.
    func reconnect() {
        guard state != .needsSetup, state != .online, state != .off else { return }
        log.info("reconnecting on request")
        attemptStarted = .now
        startWait = Self.firstStartWait
        nextStart = nil
        unansweredSince = nil
        misses = 0
        restartNode()
    }

    /// Powers dadi on from the mark: forgets power off and starts a fresh attempt.
    func powerOn() {
        Self.poweredOff = false
        log.info("powered on")
        attemptStarted = nil
        if state == .off { state = .connecting(detail: nil) }
        reconnect()
    }

    /// Powers dadi off on this device: stops the node and remembers it across launches.
    func powerOff() {
        Self.poweredOff = true
        log.info("powered off")
        stopNode()
        attemptStarted = nil
        startFailed = false
        nextStart = nil
        state = .off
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
            case .needsSetup, .failed, .off:
                wait = Self.connectingEvery
            case .connecting, .online:
                if state != .online, let attemptStarted, ContinuousClock.now - attemptStarted >= Self.attemptLimit {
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
                wait = state == .online ? Self.onlineEvery : Self.connectingEvery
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
        state = .connecting(detail: nil)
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
                state = .connecting(detail: status.lastError.isEmpty ? nil : status.lastError)
                return
            }
            checkHath()
        } catch {
            state = .connecting(detail: error.localizedDescription)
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
            let online = state == .online
            do {
                _ = try await hath.health(timeout: online ? Self.onlineTimeout : Self.connectingTimeout)
                misses = 0
                unansweredSince = nil
                awaitingFirstAnswerAfterForeground = false
                attemptStarted = nil
                if state != .online { state = .online }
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
                        state = .connecting(detail: "dadi isn't answering: \(error.localizedDescription)")
                    }
                } else if ContinuousClock.now - since >= Self.quietBeforeSaying {
                    state = .connecting(detail: "dadi isn't answering yet: \(error.localizedDescription)")
                }
            }
        } while recheck && state != .online
    }

    /// Keeps what Home needs across states: when it went quiet, that it was online, and which services it is live on.
    private func stateChanged(from old: State) {
        switch state {
        case .online:
            everOnline = true
            interruptedAt = nil
        case .needsSetup:
            everOnline = false
            interruptedAt = nil
        case .connecting:
            if old == .online { interruptedAt = .now }
        case .failed, .off:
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
        state = .failed
    }

    /// The node did not start: it stays connecting and is started again after a wait that doubles each time, logged.
    private func startFailedNow(_ error: Error) {
        let wait = startFailed ? Self.startWait(after: startWait) : Self.firstStartWait
        startFailed = true
        startWait = wait
        nextStart = .now + wait
        log.error("the node did not start (again in \(wait.components.seconds, privacy: .public) s): \(error.localizedDescription, privacy: .public)")
        state = .connecting(detail: error.localizedDescription)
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
