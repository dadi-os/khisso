import Foundation
@testable import Khisso

/// A roster modelled on the real one (names from the recorded snapshot) with a chosen number of agents live in
/// Now, so a scene can show every tier of the grid. `roster.txt` holds the count, or `quiet` for nobody live.
extension Fixtures {
    /// One agent of the roster and how it is when it is live, in the order the tiers fill: the first `n` are live at tier `n`.
    private struct Live {
        let id: String
        let state: String
        var activity: String?
        var unread = 0
    }

    private static let live: [Live] = [
        Live(id: "cs-102-specialist", state: "working", activity: "Thinking"),
        Live(id: "cs-101-specialist", state: "waiting", activity: "Waiting on a browser helper (piazza.com)"),
        Live(id: "research-manager", state: "idle", unread: 1),
        Live(id: "cs-104-specialist", state: "working", activity: "Steering a browser helper"),
        Live(id: "finance-specialist", state: "idle", unread: 2),
        Live(id: "cs-103-specialist", state: "working", activity: "Reading gradescope.com"),
        Live(id: "education-specialist", state: "waiting", activity: "Waiting on 6 agents"),
        Live(id: "hum-201-specialist", state: "working", activity: "Thinking"),
        Live(id: "bio-150-specialist", state: "waiting", activity: "Waiting on 2 browser helpers"),
        Live(id: "career-manager", state: "working", activity: "Searching the web for \u{201C}campus career fair\u{201D}"),
        Live(id: "health-specialist", state: "idle", unread: 1),
        Live(id: "networking-specialist", state: "working", activity: "Thinking"),
        Live(id: "coding-manager", state: "working", activity: "Reading gradescope.com", unread: 7),
        Live(id: "schedule-specialist", state: "waiting", activity: "Waiting on career-manager", unread: 120),
        Live(id: "application-example-bank-technology-summer-internship-software-engineering", state: "working", activity: "Thinking", unread: 3),
    ]

    private static let resting: [String] = [
        "application-bot-example-store-software-engineer-intern", "thread-campus-office", "robotics-club-manager",
        "charts-project-manager", "campus-club-manager", "notes-app-manager", "recruiter-specialist",
        "music-project-manager", "dadi-project-manager", "project-manager", "films-project-manager",
        "resume-specialist", "application-manager", "part-time-job-manager",
    ]

    private static let retired: [String] = [
        "campus-registration", "cs-103-specialist-archive-1011", "application-bot-example-referral", "project-manager-archive-1010",
    ]

    /// How many agents are live in Now in this scene; nil when the scene uses the default fixtures.
    static var liveCount: Int? {
        guard let text = try? String(contentsOfFile: "\(shotsDir)/../roster.txt", encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text == "quiet" ? 0 : Int(text)
    }

    /// The tiered roster's agents: the live ones, the resting ones and four retired.
    static func rosterAgents(live count: Int) -> [[String: Any]] {
        func record(_ id: String, active: Bool, presence: [String: Any]) -> [String: Any] {
            ["id": id, "name": id, "system_prompt": "You keep a corner of the owner's life.", "parent_agent_id": NSNull(), "active": active,
             "presence": presence,
             "sessions": ["tasks": [Any]()], "created_at": ago(60 * 24 * 19), "updated_at": ago(3)]
        }
        let liveRecords = live.prefix(count).map { agent -> [String: Any] in
            return record(agent.id, active: true, presence: presence(agent.state, activity: agent.activity, since: 3))
        }
        let rest = (live.dropFirst(count).map(\.id) + resting).map { record($0, active: true, presence: presence("idle")) }
        return liveRecords + rest + retired.map { record($0, active: false, presence: presence("idle")) }
    }

    /// The tiered roster's threads: unread replies for the live agents that have them, and a last message for a few resting ones.
    static func rosterThreads(live count: Int) -> [[String: Any]] {
        func thread(_ id: String, _ message: String, minutes: Double, unread: Int = 0) -> [String: Any] {
            ["agent_id": id, "agent_name": id, "last_message": message, "last_at": ago(minutes), "from_user": false, "unread": unread, "read_seq": 10]
        }
        var threads = live.prefix(count).filter { $0.unread > 0 }.map { thread($0.id, "Both pending charges are expected, and nothing needs your attention before Friday.", minutes: 12, unread: $0.unread) }
        threads += [
            thread("career-manager", "Your move to 4:00 PM is proposed, not yet agreed. Calendar shows your proposal pending for Mon Nov 30.", minutes: 60 * 26),
            thread("films-project-manager", "Both replies are up under u/Ardusa, neither removed. Next sprint is 7:40 PM.", minutes: 60 * 3),
            thread("resume-specialist", "Resume v8 is saved.", minutes: 60 * 75),
            thread("health-specialist", "Thursday is Lower Hypertrophy.", minutes: 60 * 50),
        ].filter { entry in !(threads.contains { $0["agent_id"] as? String == entry["agent_id"] as? String }) && !live.prefix(count).contains { $0.id == entry["agent_id"] as? String } }
        return threads
    }
}
