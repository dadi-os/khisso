import Foundation

/// The box as the System page and its drawer share it: its status, every
/// device on dadi but the box, its helper tasks, and the latest errors in the logs. The page
/// reads it on its own pace while it is open.
@MainActor
@Observable
final class SystemStore {
    /// The box's own node, which is the box itself rather than a device on it.
    private static let boxNode = "os"

    /// How many recent errors the page lists.
    private static let errorCount = 8

    private let nas: NasClient

    /// Moves each time Nas announces a task change and each time its stream (re)connects.
    private(set) var changes = 0
    private(set) var status: NasStatus?
    private(set) var devices: [NasClientDevice] = []
    /// Every browser and terminal helper task that is not asleep, newest activity first.
    private(set) var tasks: [NasTask] = []
    private(set) var errors: [NasLogEntry] = []
    private(set) var problem: String?
    /// The HTTP status of the failed read, when the box answered with one.
    private(set) var problemStatus: Int?
    /// When the shown status was read.
    private(set) var lastRead: Date?

    init(nas: NasClient) {
        self.nas = nas
    }

    /// True while every module's health check passes.
    var healthy: Bool {
        guard let status else { return false }
        return status.services.allSatisfy(\.healthy)
    }

    /// Reads the box's status, the devices (online first) and the helper tasks.
    func load() async {
        do {
            async let nextStatus = nas.status()
            async let nextDevices = nas.devices()
            async let nextTasks = nas.tasks()
            let (s, d, t) = try await (nextStatus, nextDevices, nextTasks)
            status = s
            devices = d.filter { $0.nodeName != Self.boxNode }.sorted { ($0.online ? 0 : 1, $0.nodeName) < ($1.online ? 0 : 1, $1.nodeName) }
            tasks = Self.awake(t)
            problem = nil
            problemStatus = nil
            lastRead = .now
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
            problemStatus = (error as? ServiceError)?.status
        }
    }

    /// The tasks System shows: working, idle, paused, asking and stopped ones, newest activity first. Asleep ones are
    /// left out of the page, its tiles and its counts.
    nonisolated static func awake(_ tasks: [NasTask]) -> [NasTask] {
        tasks.filter { $0.status != "asleep" }.sorted { $0.lastActivity > $1.lastActivity }
    }

    /// Reads the latest errors in the logs.
    func loadErrors() async {
        do {
            errors = try await nas.logs(level: "error", limit: Self.errorCount)
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Follows Nas's change stream until cancelled.
    func follow() async {
        await ReconnectingStream(name: "Nas", open: nas.changes).run(connected: { changes += 1 }, received: { _ in changes += 1 })
    }

    /// Every helper task, as Nas lists it now.
    func fetchTasks() async throws -> [NasTask] { try await nas.tasks() }

    /// Pauses a helper task.
    func pause(_ task: NasTask) async throws -> NasTask { try await LocalNotice.watching("task.pause", "Couldn’t pause the helper") { try await nas.pause(task) } }

    /// Resumes a paused helper task, with a note for it when given.
    func resume(_ task: NasTask, note: String?) async throws -> NasTask { try await LocalNotice.watching("task.resume", "Couldn’t resume the helper") { try await nas.resume(task, note: note) } }

    /// Stops a helper task.
    func stop(_ task: NasTask) async throws -> NasTask { try await LocalNotice.watching("task.stop", "Couldn’t stop the helper") { try await nas.stop(task) } }

    /// The last `lines` lines of terminal `id`.
    func terminalCapture(_ id: String, lines: Int) async throws -> String { try await nas.terminalCapture(id, lines: lines) }

    /// Interrupts a browser run: the helper stops after the action it is in.
    func interrupt(_ task: NasTask) async throws -> NasTask { try await LocalNotice.watching("task.interrupt", "Couldn’t interrupt the helper") { try await nas.interrupt(route: task.route) } }

    /// The box's status for the watch.
    func fetchStatus() async throws -> NasStatus { try await nas.status() }
}
