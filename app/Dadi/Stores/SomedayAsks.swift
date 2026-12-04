import Foundation

/// Asking the agent that keeps a Someday task to give it a day, as thaali does: the words, the one-ask-per-task-and-day
/// guard, and the send through Hath's message post as Ankur. An ask stays pending, shown on the task's row, until the task
/// gains a close date (the planner reloads and it leaves Someday) or `ttl` passes; a failed send is put back with a notice that
/// can retry. One object for the app, so a guard outlives the sheet it was asked from.
@MainActor
@Observable
final class SomedayAsks {
    /// How long an ask stays pending when the task never gains a close date.
    nonisolated static let ttl: TimeInterval = 10 * 60
    /// A title longer than this is cut, so a pasted paragraph does not become the whole message.
    nonisolated static let titleMax = 160

    /// The one pending ask of a task: the agent asked and the day, in the words the row shows.
    struct Pending: Equatable {
        let agentName: String
        let dayLabel: String
        let dayKey: String
        let at: Date

        /// "Asked health-specialist to schedule · Fri, Nov 27".
        var text: String { "Asked \(agentName) to schedule · \(dayLabel)" }
    }

    /// A task title as one line of plain text: runs of space become one, double quotes become single, and a long title is cut with an ellipsis.
    static func cleanTitle(_ title: String) -> String {
        let line = title.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacingOccurrences(of: "\"", with: "'")
        guard line.count > titleMax else { return line }
        return line.prefix(titleMax - 1).trimmingCharacters(in: .whitespaces) + "…"
    }

    /// The day as the app words it, "Fri, Nov 27".
    static func dayLabel(_ day: Date, calendar: Calendar = .current) -> String {
        day.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }

    /// What Ankur says to the agent that keeps a task: `Please schedule "Organize the garage" for Fri, Nov 27.`
    static func message(title: String, day: Date, calendar: Calendar = .current) -> String {
        "Please schedule \"\(cleanTitle(title))\" for \(dayLabel(day, calendar: calendar))."
    }

    /// The local day as `yyyy-MM-dd`, the key an ask is guarded by.
    static func dayKey(_ day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Remembers which task and day have been asked for, so one drop sends once however often it fires.
    struct Guard {
        private var asks: [String: (dayKey: String, at: Date)] = [:]
        private let ttl: TimeInterval

        init(ttl: TimeInterval = SomedayAsks.ttl) {
            self.ttl = ttl
        }

        /// True when this ask may be sent; false when the same task is already waiting on the same day.
        mutating func begin(task: String, dayKey: String, at: Date) -> Bool {
            if live(task, at: at)?.dayKey == dayKey { return false }
            asks[task] = (dayKey, at)
            return true
        }

        /// Forgets an ask that failed, so it can be tried again.
        mutating func release(task: String, dayKey: String) {
            if asks[task]?.dayKey == dayKey { asks[task] = nil }
        }

        /// The day a task is waiting on, or nil when nothing pends or the ask has gone stale.
        func pendingDay(task: String, at: Date) -> String? {
            live(task, at: at)?.dayKey
        }

        private func live(_ task: String, at: Date) -> (dayKey: String, at: Date)? {
            asks[task].flatMap { at.timeIntervalSince($0.at) < ttl ? $0 : nil }
        }
    }

    /// The pending asks by task id, whatever their age; read them through `pending(for:at:)`.
    private(set) var asks: [String: Pending] = [:]
    /// Bumped when an ask is sent, for its haptic.
    private(set) var sent = 0
    /// Bumped when an ask failed, for its haptic.
    private(set) var failed = 0
    /// Why the last ask could not be sent, said on the Someday sheet until an ask goes through.
    private(set) var problem: String?

    private var guardState = Guard()
    private let send: (_ content: String, _ agentId: String) async throws -> Void
    private let notices: Notices

    /// - Parameter send: posts `content` to the agent with this id as Ankur.
    init(send: @escaping (_ content: String, _ agentId: String) async throws -> Void, notices: Notices) {
        self.send = send
        self.notices = notices
    }

    /// An ask through `threads`' message post.
    convenience init(threads: ThreadsStore, notices: Notices) {
        self.init(send: { content, agentId in _ = try await threads.send(content, to: agentId) }, notices: notices)
    }

    /// The ask waiting on `task`, or nil when none was made or it has gone stale.
    func pending(for task: String, at now: Date = .now) -> Pending? {
        guardState.pendingDay(task: task, at: now) == nil ? nil : asks[task]
    }

    /// Asks `agentId` (shown as `agentName`) to schedule the task `title` on `day`. It shows as pending at once; a failed send puts
    /// it back with a notice naming the problem and a Retry, and `problem` says so on the sheet. The same task and day is not sent twice while it waits.
    func ask(task: String, title: String, agentId: String, agentName: String, day: Date, now: Date = .now, calendar: Calendar = .current) async {
        let key = Self.dayKey(day, calendar: calendar)
        guard guardState.begin(task: task, dayKey: key, at: now) else { return }
        let label = Self.dayLabel(day, calendar: calendar)
        asks[task] = Pending(agentName: agentName, dayLabel: label, dayKey: key, at: now)
        do {
            try await send(Self.message(title: title, day: day, calendar: calendar), agentId)
            sent += 1
            problem = nil
            notices.post(Notice(key: "someday-ask-\(task)", title: "Sent to \(agentName)", detail: "\(Self.cleanTitle(title)) · \(label)", symbol: "checkmark.circle.fill"))
        } catch {
            guardState.release(task: task, dayKey: key)
            asks[task] = nil
            failed += 1
            problem = "Couldn't send to \(agentName): \(error.localizedDescription)"
            notices.post(Notice(key: "someday-ask-\(task)", title: "Couldn't send to \(agentName)", detail: error.localizedDescription, symbol: "exclamationmark.triangle.fill", failure: true, action: NoticeAction(title: "Retry") {
                Task { await self.ask(task: task, title: title, agentId: agentId, agentName: agentName, day: day, now: .now, calendar: calendar) }
            }))
        }
    }
}
