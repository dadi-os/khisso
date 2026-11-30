import Foundation
@testable import Khisso

/// A roster modelled on the real one (names and icons from the recorded snapshot) with a chosen number of agents live in
/// Now, so a scene can show every tier of the grid. `roster.txt` holds the count, or `quiet` for nobody live.
extension Fixtures {
    /// One agent of the roster and how it is when it is live, in the order the tiers fill: the first `n` are live at tier `n`.
    private struct Live {
        let id: String
        let icon: String
        let state: String
        var activity: String?
        var standing: String?
        var unread = 0
    }

    private static let live: [Live] = [
        Live(id: "cse-300-specialist", icon: "scale", state: "working", activity: "Thinking"),
        Live(id: "cse-431-specialist", icon: "puzzle", state: "waiting", activity: "Waiting on a browser helper (piazza.com)"),
        Live(id: "seas-research-manager", icon: "flask", state: "idle", standing: "needs_input"),
        Live(id: "cse-335-specialist", icon: "code", state: "working", activity: "Steering a browser helper"),
        Live(id: "finance-specialist", icon: "wallet", state: "idle", unread: 2),
        Live(id: "cse-380-specialist", icon: "database", state: "working", activity: "Reading gradescope.com"),
        Live(id: "education-specialist", icon: "graduation-cap", state: "waiting", activity: "Waiting on 6 agents"),
        Live(id: "iah-241-specialist", icon: "music", state: "working", activity: "Thinking"),
        Live(id: "ibio-150-specialist", icon: "leaf", state: "waiting", activity: "Waiting on 2 browser helpers"),
        Live(id: "career-manager", icon: "briefcase", state: "working", activity: "Searching the web for \u{201C}MSU career fair\u{201D}"),
        Live(id: "health-specialist", icon: "heart-pulse", state: "idle", unread: 1),
        Live(id: "networking-specialist", icon: "people", state: "working", activity: "Thinking"),
    ]

    private static let resting: [(String, String)] = [
        ("application-bot-walmart-software-engineer-ii-intern", "cart"), ("thread-rcpd-accommodations", "heart"), ("robostangs-manager", "wrench"),
        ("wizviz-project-manager", "palette"), ("claude-msu-manager", "sparkles"), ("mindmosaic-manager", "brain"), ("recruiter-specialist", "magnifier"),
        ("chello-project-manager", "chat"), ("dadi-project-manager", "rocket"), ("project-manager", "folder"), ("fliks-gg-project-manager", "trophy"),
        ("resume-specialist", "document"), ("application-manager", "checklist"), ("wfs-manager", "building"),
    ]

    private static let retired: [(String, String)] = [
        ("rcpd-registration", "shield"), ("cse-380-specialist-archive-1011", "database"), ("application-bot-ibm-referral", "handshake"), ("project-manager-archive-1010", "folder"),
    ]

    /// How many agents are live in Now in this scene; nil when the scene uses the default fixtures.
    static var liveCount: Int? {
        guard let text = try? String(contentsOfFile: "\(shotsDir)/../roster.txt", encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text == "quiet" ? 0 : Int(text)
    }

    /// The tiered roster's agents: the live ones, the resting ones and four retired.
    static func rosterAgents(live count: Int) -> [[String: Any]] {
        func record(_ id: String, _ icon: String, active: Bool, presence: [String: Any]) -> [String: Any] {
            ["id": id, "name": id, "icon": icon, "system_prompt": "You keep a corner of Ankur's life.", "parent_agent_id": NSNull(), "active": active,
             "running": ["working": presence["state"] as? String == "working", "waiting_on": NSNull(), "job": NSNull()] as [String: Any], "presence": presence,
             "sessions": ["tasks": [Any]()], "created_at": ago(60 * 24 * 19), "updated_at": ago(3)]
        }
        let liveRecords = live.prefix(count).map { agent -> [String: Any] in
            let standing = agent.standing.map { ["status": $0, "seq": 10, "content": "Which afternoon do you want the prep on, Monday or Wednesday?", "at": ago(2)] as [String: Any] }
            return record(agent.id, agent.icon, active: true, presence: presence(agent.state, activity: agent.activity, standing: standing, since: 3))
        }
        let rest = (live.dropFirst(count).map { ($0.id, $0.icon) } + resting).map { record($0.0, $0.1, active: true, presence: presence("idle")) }
        return liveRecords + rest + retired.map { record($0.0, $0.1, active: false, presence: presence("idle")) }
    }

    /// The tiered roster's threads: unread replies for the live agents that have them, and a last message for a few resting ones.
    static func rosterThreads(live count: Int) -> [[String: Any]] {
        func thread(_ id: String, _ message: String, minutes: Double, unread: Int = 0) -> [String: Any] {
            ["agent_id": id, "agent_name": id, "last_message": message, "last_at": ago(minutes), "from_user": false, "unread": unread, "read_seq": 10]
        }
        var threads = live.prefix(count).filter { $0.unread > 0 }.map { thread($0.id, "Both pending charges are expected, and nothing needs your attention before Friday.", minutes: 12, unread: $0.unread) }
        threads += [
            thread("career-manager", "Your move to 4:00 PM is proposed, not yet agreed. Calendar shows your proposal pending for Mon Nov 30.", minutes: 60 * 26),
            thread("fliks-gg-project-manager", "Both replies are up under u/Ardusa, neither removed. Next sprint is 7:40 PM.", minutes: 60 * 3),
            thread("resume-specialist", "Resume v8 is saved.", minutes: 60 * 75),
            thread("health-specialist", "Thursday is Lower Hypertrophy.", minutes: 60 * 50),
        ].filter { entry in !(threads.contains { $0["agent_id"] as? String == entry["agent_id"] as? String }) && !live.prefix(count).contains { $0.id == entry["agent_id"] as? String } }
        return threads
    }
}
