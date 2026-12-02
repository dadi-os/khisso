import Foundation

/// Weekday names as a reminder's `days` carry them.
enum Weekday: String, Decodable, Sendable, Hashable, CaseIterable {
    case mon, tue, wed, thu, fri, sat, sun
}

/// An agent's own later wake, one-shot or repeating, as GET /agents/:id/reminders lists it (hath/docs/reminders-api.md). The
/// agent sets and changes it (`set_reminder`); Ankur can only cancel it (DELETE /reminders/:id).
struct Reminder: Decodable, Sendable, Hashable, Identifiable {
    /// How a reminder repeats: at set local times (several share one note), on some weekdays or every day, or every so many
    /// minutes, optionally for a number of runs.
    struct Recurrence: Decodable, Sendable, Hashable {
        /// `daily`, `weekly` or `interval`.
        let kind: String
        /// "HH:MM" set times in the box's zone, sorted; nil for an interval.
        let atLocal: [String]?
        /// The weekdays it runs on; nil is every day.
        let days: [Weekday]?
        /// The interval's length; nil for set times.
        let everyMinutes: Int?
        /// How many runs it is set for; nil runs on.
        let maxRuns: Int?
    }

    let id: String
    let agentId: String
    /// The agent's handle for it; nil when it has none.
    let title: String?
    /// What to do when it fires, as the agent wrote it.
    let note: String
    let nextRunAt: Date
    /// How it repeats; nil for a one-shot.
    let recurrence: Recurrence?
    /// How many times it has fired.
    let runs: Int
    /// The job each firing continues; nil opens a fresh job each run.
    let jobId: String?
    let lastRunAt: Date?
    /// False once a repeating reminder has run out or was ended.
    let active: Bool

    private enum CodingKeys: String, CodingKey { case id, agentId, title, note, nextRunAt, recurrence, runs, jobId, lastRunAt, active }

    init(id: String, agentId: String, title: String?, note: String, nextRunAt: Date, recurrence: Recurrence?, runs: Int = 0, jobId: String? = nil, lastRunAt: Date? = nil, active: Bool = true) {
        self.id = id
        self.agentId = agentId
        self.title = title
        self.note = note
        self.nextRunAt = nextRunAt
        self.recurrence = recurrence
        self.runs = runs
        self.jobId = jobId
        self.lastRunAt = lastRunAt
        self.active = active
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        agentId = try c.decode(String.self, forKey: .agentId)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        note = try c.decode(String.self, forKey: .note)
        nextRunAt = try c.decodeInstant(forKey: .nextRunAt)
        recurrence = try c.decodeIfPresent(Recurrence.self, forKey: .recurrence)
        runs = try c.decodeIfPresent(Int.self, forKey: .runs) ?? 0
        jobId = try c.decodeIfPresent(String.self, forKey: .jobId)
        lastRunAt = try c.decodeInstantIfPresent(forKey: .lastRunAt)
        active = try c.decode(Bool.self, forKey: .active)
    }
}

/// GET /agents/:id/reminders: the agent's reminders, next run first, active and ended.
struct Reminders: Decodable, Sendable, Hashable {
    let reminders: [Reminder]
}
