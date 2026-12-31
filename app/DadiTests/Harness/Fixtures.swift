import SwiftUI
import UIKit
@testable import Khisso

/// The design boards' typed fixtures, shifted so "now" is the clock's now; the app and the boards then show the same data.
enum BoardFixtures {
    /// The design boards' `fixtures.json`: `KHISSO_BOARD_FIXTURES`, else the one in the workspace's `design-overhaul-2026-11-01`. Without
    /// the file (as in CI) every route answers from its inline fixture below.
    static let path = ProcessInfo.processInfo.environment["KHISSO_BOARD_FIXTURES"]
        ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "design-overhaul-2026-11-01/khisso/data/fixtures.json").path(percentEncoded: false)
    nonisolated(unsafe) static let root: [String: Any] = { (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any]) ?? [:] }()
    static let delta: TimeInterval = {
        guard let iso = root["now"] as? String, let at = try? Date(iso, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)) else { return 0 }
        return Date.now.timeIntervalSince(at)
    }()
    static func shift(_ any: Any) -> Any {
        if let a = any as? [Any] { return a.map(shift) }
        if let d = any as? [String: Any] { return d.mapValues(shift) }
        if let s = any as? String, s.count >= 20, s.count <= 30, s.hasPrefix("20"), s.contains("T"), let at = try? Date(s, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)) {
            return at.addingTimeInterval(delta).formatted(Fixtures.iso)
        }
        return any
    }
    static var scenario: String { (try? String(contentsOfFile: "\(shotsDir)/../scenario.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "normal" }
    static var normal: [String: Any] { (root[scenario] as? [String: Any]) ?? [:] }
    static func get(_ key: String) -> Any? { normal[key].map(shift) }
}

enum Fixtures {
    nonisolated(unsafe) static let iso = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    static func at(_ hour: Int, _ minute: Int = 0, day: Int = 0) -> String {
        let base = Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: .now))!
        return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: base)!.formatted(iso)
    }
    static func ago(_ minutes: Double) -> String { Date.now.addingTimeInterval(-minutes * 60).formatted(iso) }
    static func dayString(_ day: Int) -> String {
        Calendar.current.date(byAdding: .day, value: day, to: .now)!.formatted(.iso8601.year().month().day())
    }

    static func response(host: String, method: String, path: String, body: [String: Any]) -> Any? {
        switch (host, method, path) {
        case ("hath.dadi", "POST", "/messages"): return plannerMode == "sendfail" || hathMode == "longsendfail" ? nil : ["to_agent_id": body["to_agent_id"] ?? "", "content": body["content"] ?? "", "seq": 100_000, "created_at": ago(0)]
        case ("hath.dadi", "GET", "/threads") where liveCount != nil: return ["threads": threads]
        case ("hath.dadi", "GET", "/threads") where hathMode == "longunread" && BoardFixtures.get("threads") is [[String: Any]]:
            return ["threads": (BoardFixtures.get("threads") as? [[String: Any]] ?? []).map { $0.merging(["read_seq": 14]) { _, new in new } }]
        case ("hath.dadi", "GET", "/threads") where BoardFixtures.get("threads") != nil: return ["threads": BoardFixtures.get("threads")!]
        case ("nas.dadi", "GET", "/tasks") where hathMode == "longworking": return threadTools
        case ("nas.dadi", "GET", "/tasks") where BoardFixtures.get("nasTasks") != nil:
            guard let tasks = BoardFixtures.get("nasTasks") as? [[String: Any]] else { return BoardFixtures.get("nasTasks")! }
            return tasks.map { task in
                var shown = task
                if task["kind"] as? String == "browser" { shown["active_url"] = "https://www.chase.com/personal/checking/" }
                if HarnessState.paused { shown["status"] = "paused" }
                return shown
            }
        case ("nas.dadi", "POST", let p) where p.hasSuffix("/pause") || p.hasSuffix("/resume"):
            HarnessState.paused = p.hasSuffix("/pause")
            let address = "task/" + p.dropFirst("/tasks/".count).split(separator: "/").dropLast().joined(separator: "/")
            let task = (BoardFixtures.get("nasTasks") as? [[String: Any]])?.first { $0["task"] as? String == address }
            return task.map { $0.merging(["status": HarnessState.paused ? "paused" : "working"]) { _, new in new } } ?? [String: Any]()
        case ("hath.dadi", "POST", let p) where p.hasSuffix("/halt"): return [String: Any]()
        case ("nas.dadi", "GET", let p) where p.hasSuffix("/capture"): return ["output": ((BoardFixtures.root["terminal"] as? [String: Any])?["output"] as? String) ?? ""]
        case ("nas.dadi", "GET", "/status") where BoardFixtures.get("nasStatus") != nil: return BoardFixtures.get("nasStatus")!
        case ("hath.dadi", "POST", "/router"): return ["messages": [["to_agent_id": "finance-specialist", "content": "Move the rent reminder to the 28th.", "seq": 3, "created_at": ago(0)]]]
        case ("hath.dadi", "GET", "/router"):
            let mode = (try? String(contentsOfFile: "\(shotsDir)/../router.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            return ["routing": mode == "running"]
        case ("hath.dadi", "GET", "/threads"): return ["threads": threads]
        case ("hath.dadi", "GET", "/agents"): return ["agents": agents]
        case ("hath.dadi", "POST", let p) where p.hasSuffix("/stop"): return ["stopped_tasks": [Any](), "halt_failed": [Any]()]
        case ("hath.dadi", "DELETE", _): return ["cancelled": true]
        case ("hath.dadi", "GET", let p) where p.hasSuffix("/messages"): return ["messages": messages]
        case ("hath.dadi", "GET", let p) where p.hasSuffix("/reminders"): return hathMode == "noreminders" ? ["reminders": [Any]()] : reminders
        case ("hath.dadi", "GET", let p) where p.hasSuffix("/thread"): return threadPage(before: body["before"] as? String)
        case ("hath.dadi", "GET", let p) where p.hasPrefix("/agents/"):
            return agents[0]
        case ("hath.dadi", "POST", let p) where p.hasSuffix("/read"): return ["agent_id": p.split(separator: "/").dropLast().last.map(String.init) ?? "x", "read_seq": 10_000, "unread": 0]
        case ("yaad.dadi", _, _) where plannerMode == "fail" && !path.hasSuffix("/events"): return nil
        case ("yaad.dadi", "POST", "/planner/plans"): return ["items": plannerPlans(body: body)]
        case ("yaad.dadi", "POST", "/planner/tasks"): return ["items": tasks(body: body)]
        case ("yaad.dadi", "PUT", "/planner/tasks/done"): return plannerMode == "writefail" ? nil : ["task_id": body["task_id"] ?? "", "done": body["done"] ?? false]
        case ("yaad.dadi", "PUT", "/planner/plans/attended"): return plannerMode == "writefail" ? nil : ["plan_id": body["plan_id"] ?? "", "attended": body["attended"] ?? NSNull()]
        case ("yaad.dadi", "PUT", "/planner/plans/rsvp"): return plannerMode == "writefail" ? nil : ["plan_id": body["plan_id"] ?? "", "rsvp": body["rsvp"] ?? NSNull()]
        case ("yaad.dadi", "GET", "/counts"): return ["total": 320, "kinds": ["person": 72, "memory": 124, "place": 57, "plan": 64, "task": 63]]
        case ("ghar.dadi", "POST", let p) where p.hasSuffix("/command"): return gharMode == "refuse" ? nil : [String: Any]()
        case ("ghar.dadi", "GET", "/devices"): return gharMode == "fail" ? nil : ["devices": devices]
        case ("chaavi.dadi", "GET", "/v1/items"): return vaultMode == "fail" ? nil : ["items": vaultItems]
        case ("chaavi.dadi", "POST", let p) where p.hasSuffix("/reveal"): return ["value": "stub-secret-not-real"]
        case ("chaavi.dadi", "POST", let p) where p.hasSuffix("/totp"): return ["code": "482913", "period": 30, "remaining": 22]
        case ("chaavi.dadi", "GET", "/v1/folders"): return ["folders": [["id": "f1", "name": "School"], ["id": "f2", "name": "Development"], ["id": "f3", "name": "Development/films-site/infra"]]]
        case ("chaavi.dadi", "POST", "/v1/generate"): return ["password": "kx7-Wqp4-Rm2t-Vh9a-Lp3e"]
        case ("nas.dadi", "GET", "/fs/stat") where (body["path"] as? String ?? "").contains("/removed/"): return nil
        case ("nas.dadi", "GET", "/fs/stat"):
            let path = body["path"] as? String ?? "/", name = path.split(separator: "/").last.map(String.init) ?? "/"
            let file = name.contains(".")
            return FileBox.stat(["name": name, "path": path, "kind": file ? "file" : "folder", "size": file ? (name == "huge.log" ? 3_400_000 : name == "big.md" ? 1_050_000 : fileBytes(name).count) : 0, "modified": ago(60), "mediaType": ""])
        case ("nas.dadi", "GET", "/fs/raw") where (body["path"] as? String ?? "").contains("/missing/"): return nil
        case ("nas.dadi", "GET", "/fs/raw"): return FileBox.raw(body["path"] as? String ?? "")
        case ("nas.dadi", "POST", let route) where ["/fs/write", "/fs/mkdir", "/fs/move", "/fs/trash"].contains(route): return FileBox.change(route, body)
        case ("nas.dadi", "POST", "/fs/find"):
            let query = (body["query"] as? String ?? "").lowercased(), near = body["near"] as? String ?? ""
            let all = ["\(near)/lease.pdf", "\(near)/2026", "\(near)/2026/gym receipt.pdf", "/var/home/ankur/Documents/gym plan.md", "/var/home/ankur/School/CS 101/lease-notes.md",
                       "/var/home/ankur/Projects/thaali/src/features/web/file/ide/release.ts", "/var/home/ankur/Photos/2026/gym"]
            return ["indexing": false, "entries": all.filter { ($0.split(separator: "/").last ?? "").lowercased().contains(query) }.map { ["path": $0, "is_dir": !($0.split(separator: "/").last ?? "").contains(".")] }]
        case ("nas.dadi", "GET", "/fs/list"):
            let path = body["path"] as? String ?? "/"
            return FileBox.list(["path": path, "entries": [["Receipts", "folder", 0], ["budget.csv", "file", 412], ["gym plan.md", "file", 2_140], ["handoff.md", "file", 251], ["shared.md", "file", 251], ["swept.md", "file", 251], ["LandingPage.swift", "file", 3_870], ["lease.pdf", "file", 482_000], ["move-in photos.jpg", "file", 2_300_000], ["notes.txt", "file", 310], ["big.md", "file", 1_050_000], ["huge.log", "file", 3_400_000]].map { entry in
                ["name": entry[0], "path": "\(path)/\(entry[0])", "kind": entry[1], "size": entry[2], "modified": ago(60 * 30), "mediaType": ""] as [String: Any]
            }])
        case ("nas.dadi", "GET", "/web/tree"): return HarnessState.nasMode == "dead" ? nil : WebBox.tree
        case ("nas.dadi", let method, let p) where method != "GET" && p.hasPrefix("/web/"): return WebBox.write(method, p, body)
        case ("nas.dadi", "GET", "/status"): return status
        case ("nas.dadi", "GET", "/clients") where HarnessState.nasMode == "quiet": return ["clients": [Any]()]
        case ("nas.dadi", "GET", "/logs") where HarnessState.nasMode == "quiet": return ["entries": [Any]()]
        case ("nas.dadi", "GET", "/clients"): return ["clients": [["node_name": "phone", "online": true, "pending": false, "ip_addresses": ["100.64.0.4"]], ["node_name": "laptop", "online": true, "pending": false, "ip_addresses": ["100.64.0.3"]]]]
        case ("nas.dadi", "GET", "/logs"): return ["entries": [["time": ago(42), "service": "hath", "level": "error", "msg": "lane failed: credit balance too low", "code": "lane_failed", "raw": "{}"]]]
        case ("nas.dadi", "GET", "/browsers"): return [["id": 4, "healthy": true]]
        case ("nas.dadi", "GET", "/terminals"): return [Any]()
        default: return nil
        }
    }

    static var threads: [[String: Any]] {
        if let count = liveCount { return rosterThreads(live: count) }
        return [
            ["agent_id": "cs-101-specialist", "agent_name": "cs-101-specialist", "last_message": "The Graph Algorithms quiz is **Thursday, Nov 19** at 1:40 PM.", "last_at": ago(4), "from_user": false, "unread": hathMode == "longunread" ? 8 : 0, "read_seq": hathMode == "longunread" ? 14 : 10],
            ["agent_id": "networking-specialist", "agent_name": "networking-specialist", "last_message": "8 invites are ready for tomorrow at 8 AM.", "last_at": ago(70), "from_user": false, "unread": 2],
            ["agent_id": "efficiency-specialist", "agent_name": "efficiency-specialist", "last_message": "Prep placed Mon and Wed afternoons.", "last_at": ago(180), "from_user": false, "unread": 1],
            ["agent_id": "health-specialist", "agent_name": "health-specialist", "last_message": "Thursday is Lower Hypertrophy.", "last_at": ago(60 * 26), "from_user": false, "unread": 0],
            ["agent_id": "research-manager", "agent_name": "research-manager", "last_message": "Team meeting stays Thursday 3 to 5.", "last_at": ago(60 * 50), "from_user": true, "unread": 0],
            ["agent_id": "resume-specialist", "agent_name": "resume-specialist", "last_message": "Resume v8 is saved.", "last_at": ago(60 * 75), "from_user": false, "unread": 0],
            ["agent_id": "coding-manager", "agent_name": "coding-manager", "last_message": "Workspace cleanup is done.", "last_at": ago(60 * 80), "from_user": false, "unread": 0],
        ]
    }

    /// The scene's agent state: working, waiting, idle or long (a long thread) (file `hath.txt`).
    static var hathMode: String { HarnessState.hathOverride ?? (try? String(contentsOfFile: "\(shotsDir)/../hath.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "working" }

    /// Hath writes whole seconds with an offset.
    static func iso(_ fractional: String) -> String { fractional.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression) }

    /// A presence as Hath serves it.
    static func presence(_ state: String, activity: String? = nil, waitingOn: [[String: Any]] = [], since: Double? = nil) -> [String: Any] {
        ["state": state, "activity": activity ?? NSNull(), "waiting_on": waitingOn, "since": since.map { ago($0) } ?? NSNull()]
    }

    static var browserTarget: [String: Any] { ["kind": "helper", "task": "task/browser/4", "helper": "browser", "status": "working", "host": "cs.example.edu"] }

    /// The browsers and terminals the fixture thread's agent holds in `longworking`: a browser at work, a terminal at work,
    /// an idle terminal, and another agent's browser, which its pill does not show.
    static var threadTools: [[String: Any]] {
        func tool(_ kind: String, _ id: String, owner: String = "cs-101-specialist", status: String, minutes: Double, url: String? = nil) -> [String: Any] {
            var task: [String: Any] = ["task": "task/\(kind)/\(id)", "kind": kind, "owner": owner, "purpose": kind == "browser" ? "Read the course page for the next quiz date." : "Run the homework's tests.",
                                       "status": status, "resource": kind == "browser" ? "1" : id, "state": "At work", "last_activity": ago(minutes)]
            if kind == "browser" { task["tab"] = "t-\(id)" }
            if let url { task["active_url"] = url }
            return task
        }
        return [tool("browser", "3f2a91", status: "working", minutes: 0.2, url: "https://cs.example.edu/101/schedule"),
                tool("terminal", "t4", status: "working", minutes: 2),
                tool("terminal", "t2", status: "idle", minutes: 23),
                tool("browser", "8ecaaf", owner: "finance-specialist", status: "working", minutes: 1, url: "https://www.chase.com/")]
    }

    static var agents: [[String: Any]] {
        if let count = liveCount { return rosterAgents(live: count) }
        let mode = hathMode
        var main = presence("idle")
        switch mode {
        case "working", "emptyworking", "wokenlong", "longworking":
            main = presence("working", activity: "Reading cs.example.edu", since: 4)
        case "waiting":
            main = presence("waiting", activity: "Waiting on efficiency-specialist and a browser helper (cs.example.edu)", waitingOn: [["kind": "agent", "agent_id": "efficiency-specialist"], browserTarget], since: 6)
        default: break
        }
        func record(_ id: String, _ presence: [String: Any]) -> [String: Any] {
            ["id": id, "name": id, "system_prompt": "You keep CS 101: lectures, quizzes, homework and their dates.\n\n## Rules\n- Answer from the course page first.", "parent_agent_id": NSNull(), "active": true,
             "presence": presence, "sessions": ["tasks": [["id": "task/browser/4"]]], "created_at": ago(60 * 24 * 19), "updated_at": ago(3)]
        }
        // The links thread points at a retired agent.
        let retired: [[String: Any]] = mode == "longlinks" ? [record("project-manager-archive", presence("idle")).merging(["active": false]) { _, new in new }] : []
        return retired + [record("cs-101-specialist", main),
                record("networking-specialist", presence("working", activity: "Searching the web for \u{201C}campus career fair\u{201D}", since: 1)),
                record("efficiency-specialist",
                       presence("waiting", activity: "Waiting on a browser helper (cs.example.edu)", waitingOn: [browserTarget], since: 5))]
    }

    static var reminders: [String: Any] {
        ["reminders": [
            ["id": "r1", "agent_id": "cs-101-specialist", "title": "Weekly course review", "note": "Read the course page, update due dates in memory and message the owner only about changes.", "next_run_at": iso(at(9, 0, day: 1)), "recurrence": ["kind": "weekly", "at_local": ["09:00"], "days": ["mon", "tue", "wed", "thu", "fri"], "every_minutes": NSNull(), "max_runs": NSNull()], "runs": 12, "last_run_at": iso(ago(60 * 22)), "active": true, "created_at": ago(9000)],
            ["id": "m1", "agent_id": "cs-101-specialist", "title": NSNull(), "note": "Check the lab slot", "next_run_at": iso(at(16, 0)), "recurrence": NSNull(), "runs": 0, "last_run_at": NSNull(), "active": true, "created_at": ago(600)],
        ]]
    }

    static var messages: [[String: Any]] {
        if hathMode.hasPrefix("empty") { return [] }
        if hathMode.hasPrefix("long") {
            let links = "Sources: https://cs.example.edu/101/schedule/week-11/graph-algorithms-quiz-practice and [the syllabus](https://example.com/syllabus), also www.example.org/a, <https://example.net/x>, [mail](mailto:prof@example.edu), `https://code.example`."
            let short = "Both pending charges are expected. The Spotify renewal lands on the 3rd and the gym is monthly, so nothing needs your attention before Friday."
            let base = hathMode.hasPrefix("longwork") ? 60 : 26
            let extra = hathMode.hasPrefix("longplus") ? Int(hathMode.dropFirst("longplus".count)) ?? 0 : 0
            return (1...(base + extra)).map { (n: Int) -> [String: Any] in
                let mine = n % 3 == 0
                let rich: String? = hathMode == "longrich" ? [20: richTable, 22: richCode, 23: richMath, 25: richLists][n] : hathMode == "longlinks" && n == base ? richLinks : hathMode == "longunread" && n == 24 ? "> Both pending charges are expected. The Spotify renewal\n\nAnd the gym?" : nil
                let content = rich ?? (n > base ? (mine ? "And the gym?" : "Arrived \(n - base): the renewal posted this morning, **$11.99**, and the budget still has $412 left for the month.") : n % 4 == 0 ? links : mine ? "Check the statement against the budget." : short)
                let from: Any = mine ? NSNull() : "cs-101-specialist"
                let to: Any = mine ? "cs-101-specialist" : NSNull()
                return ["seq": n, "from_agent_id": from, "to_agent_id": to, "content": content, "kind": "message", "created_at": ago(max(0.2, Double(61 - n) * 11))]
            }
        }
        let base: [[String: Any]] = [
            ["seq": 7, "from_agent_id": NSNull(), "to_agent_id": "cs-101-specialist", "content": "When is my next CS 101 quiz?", "kind": "message", "created_at": ago(9)],
            ["seq": 8, "from_agent_id": "cs-101-specialist", "to_agent_id": NSNull(), "content": "The Graph Algorithms quiz is **Thursday, Nov 19** at 1:40 PM, the last 40 minutes of lecture.\n\n- BFS and DFS\n- Shortest paths\n- Minimum spanning trees", "attachments": [["id": "att1", "filename": "Topic V practice quiz.pdf", "media_type": "application/pdf", "size_bytes": 245_000, "description": NSNull()]], "kind": "message", "created_at": ago(8)],
            ["seq": 9, "from_agent_id": NSNull(), "to_agent_id": "cs-101-specialist", "content": "Put 3 hours of prep on my week", "kind": "message", "created_at": ago(4)],
        ]
        return base
    }

    /// Rich Markdown for `longrich`: a table, code, math and nested lists, as an agent writes them.
    /// Its picture is asked of this Mac, where the bench may run a slow server to show a picture loading late; with none it fails to load.
    static let richTable = "## This month\n\nThree charges posted since Friday:\n\n| Charge | Amount | Status |\n| --- | ---: | --- |\n| Spotify | $11.99 | Expected |\n| Gym membership | $24.99 | Expected |\n| Electricity, autopay for the apartment | $80.00 | **New**, higher than last month |\n\n> Nothing is saved until you choose.\n\n![The statement](http://127.0.0.1:8765/statement.png)"
    static let richCode = "The script reads the statement and sums it:\n\n```swift\nlet charges = statement.lines.filter { $0.posted }\nlet total = charges.reduce(0) { $0 + $1.amount }\nprint(\"Total: \\(total)\")\n```\n\nRun it with `swift run budget --month 12`; it wrote to [budget.csv](file:///var/home/ankur/Documents/budget.csv)."
    static let richMath = "The recurrence is $T(n) = 2T(n/2) + n$, so by the master theorem:\n\n$$T(n) = \\Theta(n \\log n)$$\n\nThat costs $5 less than the $20 plan, for any $n$ and slope $m$."
    /// One link of each kind on its own line, for `longlinks`: a file, a folder, a page of his own, tabs with no words (a
    /// page, a file tab, a terminal), a closed tab, an agent, a retired one, one that never was, a web page, a file the box
    /// does not answer for, a removed file.
    /// The bytes of a fixture file on the box, by its name's ending: a Markdown report, a sheet, Swift code, plain text, a
    /// one-page PDF and a picture.
    static func fileBytes(_ name: String) -> Data {
        switch name.split(separator: ".").last.map({ $0.lowercased() }) ?? "" {
        case "md" where name == "big.md":
            let section = "## Week %d\n\nFour days this week, **push, pull, legs, rest**, with the long run on Sunday and `swift run budget --month %d` after it.\n\n- Squat 5x5, then the accessory work\n- Row 4x8\n  - slow on the way down\n\n| Lift | Sets | Load |\n| --- | --- | ---: |\n| Squat | 5x5 | 225 |\n| Row | 4x8 | 135 |\n\n```swift\nlet total = lifts.reduce(0) { $0 + $1.load }\nprint(total)\n```\n\n"
            return Data(("# Training log\n\n" + (1...2600).map { String(format: section, $0, $0) }.joined()).utf8)
        case "md": return Data(("# Gym plan\n\nFour days a week, **push, pull, legs, rest**. Progress is in [budget.csv](file:///var/home/ankur/Documents/budget.csv).\n\n![Progress chart](charts/progress.png)\n\n![Last year](missing/2025.png)\n\n" + richTable + "\n\n" + richCode + "\n\n" + richMath + "\n\n" + richLists).utf8)
        case "csv": return Data("Charge,Amount,Status,Note\nSpotify,$11.99,Expected,\"Renews on the 3rd, monthly\"\nGym membership,$24.99,Expected,Monthly\nElectricity,$80.00,New,\"Autopay for the apartment\"\nRent,\"$1,000.00\",Due Jan 1,Autopay\n".utf8)
        case "swift": return Data(((1...7).map { part in "import SwiftUI\n\n/// LandingPage\(part) shows where a thread lands and how far it rests from its end, one line for each frame that changed.\nstruct LandingPage\(part): View {\n    let offsets: [Double]\n    @State private var shown = false\n\n    var body: some View {\n        VStack(alignment: .leading, spacing: 8) {\n            ForEach(offsets.indices, id: \\.self) { index in\n                Text(\"frame \\(index): \\(offsets[index], format: .number.precision(.fractionLength(1))) pt from the end\")\n                    .foregroundStyle(offsets[index] == 0 ? .green : .orange)\n            }\n            if shown { Text(\"Settled\").font(.headline) }\n        }\n        .task { shown = offsets.last == 0 } // the last frame decides\n    }\n}\n" }).joined(separator: "\n").utf8)
        case "pdf":
            return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
                context.beginPage()
                ("Lease agreement" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 28)])
                ("This lease is made between the landlord and the tenant for the apartment at 12 Example Street, for twelve months from the first of January." as NSString)
                    .draw(in: CGRect(x: 72, y: 130, width: 468, height: 300), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
            }
        case "jpg", "png":
            return UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).jpegData(withCompressionQuality: 0.8) { context in
                UIColor(red: 0.62, green: 0.71, blue: 0.56, alpha: 1).setFill(); context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
                UIColor(red: 0.98, green: 0.98, blue: 0.97, alpha: 1).setFill(); context.fill(CGRect(x: 120, y: 160, width: 560, height: 320))
                UIColor(red: 0.36, green: 0.42, blue: 0.32, alpha: 1).setFill(); context.cgContext.fillEllipse(in: CGRect(x: 320, y: 240, width: 160, height: 160))
            }
        default: return Data("Call the leasing office before Friday.\n\nAsk about:\n- the parking permit, which is still the old plate\n- whether the January autopay pulls the full balance or last month's amount, because the statement and the portal disagree\n\nOffice hours are 9 to 5.\n".utf8)
        }
    }

    static let richLinks = "Where it all is:\n\n- [budget.csv](file:///var/home/ankur/Documents/budget.csv)\n- [Receipts](file:///var/home/ankur/Documents/Receipts/)\n- [Piazza](tab://t-2)\n- [](tab://t-5)\n- [](tab://t-file)\n- [](tab://t-term)\n- [the course page](tab://closed-tab)\n- [efficiency-specialist](agent://efficiency-specialist)\n- [old planner](agent://project-manager-archive)\n- [old helper](agent://nobody-here)\n- https://example.org/a\n- [offline.md](file:///var/home/ankur/unreachable/offline.md)\n- [gone.md](file:///var/home/ankur/Documents/removed/gone.md)\n- [paging.pdf](file:///var/home/ankur/Documents/paging.pdf)\n- [gym plan.md](file:///var/home/ankur/Documents/gym%20plan.md)\n- [LandingPage.swift:21](file:///var/home/ankur/Documents/LandingPage.swift#L21-L24)"
    static let richLists = "Plan for the quiz:\n\n1. Review graph search\n   - BFS and its queue\n   - DFS and its stack\n     - edge types\n2. Practice shortest paths\n\n   Dijkstra first, then Bellman-Ford.\n3. Sleep\n\n- [x] Book the room\n- [ ] Print the practice quiz\n\n---\n\nDone ~~on Tuesday~~ by *Wednesday*."

    static var schedules: [[String: Any]] {
        [
            ["id": "s1", "from_agent_id": "efficiency-specialist", "to_agent_id": "cs-101-specialist", "content": "Collect Tuesday's lecture notes into the session.", "run_at": at(14, 0, day: 2), "interval_minutes": 10080, "created_at": ago(9000)],
            ["id": "s2", "from_agent_id": "cs-101-specialist", "to_agent_id": "cs-101-specialist", "content": "Weekly course review and due dates.", "run_at": at(18, 0, day: 6), "interval_minutes": 10080, "created_at": ago(9000)],
        ]
    }

    static func workBlock(_ id: String, from: Double, to: Double?, activeSeconds: Int, toolCalls: Int, running: Bool = false, failed: Bool = false,
                          entries: [[String: Any]] = [], inFlight: Any = NSNull()) -> [String: Any] {
        ["type": "work", "id": id, "from_at": ago(from), "to_at": to.map { ago($0) } ?? NSNull(), "active_ms": activeSeconds * 1000, "tool_calls": toolCalls,
         "usage": ["calls": 3, "input_tokens": 1200, "output_tokens": 2400, "cache_write": 8000, "cache_read": 60000], "running": running, "failed": failed,
         "entries": entries, "in_flight": inFlight]
    }

    /// A page of /thread: everything, or in the long thread the newest dozen items with a cursor to the rest (View more).
    static func threadPage(before: String?) -> [String: Any] {
        let items = threadItems
        guard hathMode.hasPrefix("long"), items.count > 12 else { return ["items": items, "next_before": NSNull()] }
        return before == nil ? ["items": Array(items.suffix(12)), "next_before": "c1"] : ["items": Array(items.dropLast(12)), "next_before": NSNull()]
    }

    static func workMessage(_ id: String, seq: Int, kind: String, from: Any, to: Any, _ content: String, at minutes: Double) -> [String: Any] {
        ["id": id, "seq": seq, "kind": kind, "from_agent_id": from, "to_agent_id": to, "content": content, "created_at": ago(minutes)]
    }

    /// The thread as /thread groups it, each block with its entries: each thread message, the finished work that answered
    /// The owner's question (after his message 7), the work a reminder started after the agent's answer (after 8; another agent
    /// started it in `woken`), and the trailing block after the newest message, which the agent works in (`working`, its
    /// call in flight on it) or finished (`idle`, `waiting`, as Hath runs a block only while its agent works, and `longdone`
    /// in the long thread, so a Worked-for pill is the last thing in the thread; `longwork` is a longer thread with a short block, a
    /// thirty-turn block and a reminder's block between its last messages, and `longworking` the same with the agent at work). In `wokenlong` an agent with a long name
    /// started both the block after 8 and the trailing one, so the cause line is far wider than the pill under it. `empty` is an agent with no thread with the owner; `emptyworking` the same agent at work, its running
    /// block the thread's only item.
    static var threadItems: [[String: Any]] {
        let newest = messages.compactMap { $0["seq"] as? Int }.max()
        let running = !["idle", "longdone", "longwork", "longworktall", "longlinks", "longunread", "empty", "waiting"].contains(hathMode)
        let inFlight: Any = running ? ["step": 3, "thinking": "The course page lists the quiz; next I check the lab slot.", "started_at": ago(2.9)] : NSNull()
        if hathMode == "emptyworking" { return [workBlock("work-0", from: 4, to: nil, activeSeconds: 240, toolCalls: 22, running: true, entries: workEntries, inFlight: inFlight)] }
        return messages.flatMap { message -> [[String: Any]] in
            let seq = message["seq"] as? Int
            let item: [String: Any] = ["type": "message", "message": message.merging(["id": "m\(seq ?? 0)"]) { first, _ in first }]
            if seq == newest, hathMode.hasPrefix("longplus") { return [item] }
            if seq == newest {
                return [item, workBlock("work-\(seq ?? 0)", from: 4, to: running ? nil : 0.5, activeSeconds: 240, toolCalls: 22, running: running,
                                        entries: hathMode == "wokenlong" ? workEntriesWoken + workEntries.map { $0.merging(["ord": ($0["ord"] as? Int ?? 0) + 2]) { _, new in new } } : hathMode == "longworktall" ? workEntriesLong : workEntries, inFlight: inFlight)]
            }
            if hathMode.hasPrefix("longwork") {
                switch seq {
                case 50: return [item, workBlock("work-50", from: 130, to: 128, activeSeconds: 30, toolCalls: 3, entries: workEntriesPast)]
                case 55: return [item, workBlock("work-55", from: 70, to: 58, activeSeconds: 720, toolCalls: 30, entries: workEntriesLong)]
                case 58: return [item, workBlock("work-58", from: 30, to: 29.5, activeSeconds: 20, toolCalls: 0, entries: workEntriesWoken)]
                default: return [item]
                }
            }
            switch seq {
            case 7: return [item, workBlock("work-7", from: 9, to: 8.5, activeSeconds: 30, toolCalls: 3, entries: workEntriesPast)]
            case 8: return [item, workBlock("work-8", from: 6, to: 5.5, activeSeconds: 20, toolCalls: 0, entries: workEntriesWoken)]
            default: return [item]
            }
        }
    }

    static var workEntries: [[String: Any]] {
        let result: [String: Any] = ["content": "{\"queued\":true,\"running\":false}", "is_error": false, "truncated": false, "chars": 31]
        return [
            ["ord": 0, "at": ago(3.9), "type": "turn", "thinking": "The owner wants the quiz date.", "text": NSNull(), "calls": [["id": "c1", "name": "steer_work", "input": ["instruction": "Find the next quiz date"], "log_id": "g1", "result": result]]],
            ["ord": 1, "at": ago(3), "type": "turn", "thinking": NSNull(), "text": "Opening the course page.", "calls": [["id": "c2", "name": "browser_open", "input": ["url": "https://cs.example.edu/101"], "log_id": "g2", "result": NSNull()]]],
        ]
    }

    /// A block of thirty turns, each a thought, a sentence and a call: several screens tall once open (`longwork`).
    static var workEntriesLong: [[String: Any]] {
        let result: [String: Any] = ["content": "{\"ok\":true,\"rows\":[1,2,3]}", "is_error": false, "truncated": false, "chars": 26]
        return (0..<30).map { (n: Int) -> [String: Any] in
            let text: Any = n % 3 == 0 ? "Checked charge \(n + 1) against the budget." : NSNull()
            let input: [String: Any] = ["query": "charge \(n + 1)"]
            let call: [String: Any] = ["id": "l\(n)", "name": n % 2 == 0 ? "memory_read" : "browser_open", "input": input, "log_id": "gl\(n)", "result": result]
            let thought = "Step \(n + 1): compare the statement line against the budget, then move to the next charge."
            return ["ord": n, "at": ago(70 - Double(n) * 0.4), "type": "turn", "thinking": thought, "text": text, "calls": [call]]
        }
    }

    static var workEntriesPast: [[String: Any]] {
        let cut: [String: Any] = ["content": "{\"rows\":[1,2,3]", "is_error": false, "truncated": true, "chars": 9000]
        let failed: [String: Any] = ["content": "login required", "is_error": true, "truncated": false, "chars": 14]
        return [
            ["ord": 0, "at": ago(60 * 22 - 0.2), "type": "turn", "thinking": "Read the course page, then compare the due dates.\nNothing else is open.\n\n", "text": "Reading the course page.", "calls": [["id": "p1", "name": "browser_open", "input": ["url": "https://cs.example.edu/101/schedule"], "log_id": "g3", "result": cut], ["id": "p2", "name": "memory_read", "input": ["query": "due dates"], "log_id": "g4", "result": failed]]],
            ["ord": 1, "at": ago(60 * 22 - 2), "type": "turn", "thinking": NSNull(), "text": "No changes since last week.", "calls": [Any]()],
            ["ord": 2, "at": ago(60 * 22 - 3), "type": "message", "message": workMessage("n2", seq: 10, kind: "message", from: "efficiency-specialist", to: "cs-101-specialist",
                                                                                          "The owner's Thursday is full after 3 PM; keep prep before noon.", at: 60 * 22 - 3)],
            ["ord": 3, "at": ago(60 * 22 - 4), "type": "turn", "thinking": "Prep fits Thursday morning, so the plan stands.", "text": "Noted the morning window.", "calls": [Any]()],
        ]
    }

    /// The work after the agent's answer: a reminder firing started it (another agent's message in `woken`), then one turn.
    static var workEntriesWoken: [[String: Any]] {
        var firing = workMessage("n3", seq: 11, kind: "reminder", from: "cs-101-specialist", to: "cs-101-specialist", "Weekly course review: check the due dates on the course page and note any change.", at: 6)
        firing["reminder_title"] = "Weekly course review"
        let note = workMessage("n4", seq: 11, kind: "message", from: "efficiency-specialist", to: "cs-101-specialist", "The owner moved his Thursday lab to Friday; check the quiz prep still fits.", at: 6)
            .merging(hathMode == "wokenlong" ? ["from_agent_id": "international-student-services-coordination-specialist"] : [:]) { _, new in new }
        return [
            ["ord": 0, "at": ago(6), "type": "message", "message": hathMode.hasPrefix("woken") ? note : firing],
            ["ord": 1, "at": ago(5.6), "type": "turn", "thinking": "The due dates match last week's.", "text": "No changes this week.", "calls": [Any]()],
        ]
    }

    static var plannerMode: String { (try? String(contentsOfFile: "\(shotsDir)/../planner.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "busy" }

    static var wells: [String: Any] { ["id": "p1", "title": "Sample Hall", "address": "100 Example Rd, Sampletown", "room": "B115"] }

    static func plan(_ id: String, _ title: String, _ start: String, _ end: String?, rsvp: Any = NSNull(), allDay: Bool = false, attended: Any = NSNull(), place: Any = NSNull(), hub: Any = NSNull(), owner: String = "efficiency-specialist", zone: Any = NSNull(), body: Any = NSNull()) -> [String: Any] {
        ["id": id, "title": title, "body": body, "rsvp": rsvp, "start_at": start, "end_at": end ?? NSNull(), "all_day": allDay, "time_zone": zone, "attended": attended, "place": place, "hub": hub, "owner": owner, "notes": [Any]()]
    }

    static var course: [String: Any] { ["id": "h1", "title": "CS 102 class"] }

    /// Minutes after now, rounded to five minutes, as the ISO string a fixture carries.
    static func rel(_ minutes: Double) -> String {
        let now = (Date.now.timeIntervalSince1970 / 300).rounded() * 300
        return Date(timeIntervalSince1970: now + minutes * 60).formatted(iso)
    }

    static func plannerPlans(body: [String: Any]) -> [[String: Any]] {
        let mode = plannerMode
        if mode == "empty" || mode == "fail" { return [] }
        let parse = { (key: String) in (body[key] as? String).flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) } }
        let from = parse("from") ?? .distantPast
        let to = parse("to") ?? .distantFuture
        let weekend = plan("weekend", "Weekend in Chicago", at(0), at(23, 59), allDay: true)
        let trip = plan("conf", "Career fair", at(0, day: 1), at(23, 59, day: 2), allDay: true, hub: course)
        let dentist = plan("dentist", "Dentist", at(10, day: 3), at(11, day: 3), owner: "health-specialist", body: "Bring the insurance card.")
        let quiz = plan("quiz", "Graph Algorithms quiz", at(13, 40, day: 10), at(14, 20, day: 10), hub: course, owner: "cs-102-specialist")
        let shift: Double = mode == "after" ? -510 : 0
        let done: Any = mode == "after" ? true : NSNull()
        var today: [[String: Any]] = [
            plan("prep", "Prep · quiz review", rel(240 + shift), rel(315 + shift), attended: done),
            plan("dinner", "Dinner with Sam", rel(330 + shift), rel(380 + shift), attended: done, place: ["id": "p3", "title": "Sample Sushi", "address": "200 Example Ave, Sampletown", "room": NSNull()], owner: "manual"),
            plan("call", "Call with Mummy", rel(420 + shift), rel(480 + shift), attended: done, owner: "manual"),
        ]
        if mode != "few" {
            today = [
                plan("gym", "Gym · Upper Strength", rel(-330 + shift), rel(-270 + shift), attended: true, place: ["id": "p2", "title": "Sample Gym", "address": "300 Example St, Sampletown", "room": NSNull()], owner: "health-specialist"),
                plan("lec", "CS 102 lecture", rel(-270 + shift), rel(-220 + shift), attended: true, place: wells, hub: course, owner: "cs-102-specialist", body: "Dynamic programming, continued."),
                plan("hours", "Office hours", rel(-210 + shift), rel(-160 + shift), rsvp: "no", owner: "manual"),
                plan("lunch", "Lunch", rel(-120 + shift), rel(-60 + shift), attended: mode == "after" ? true : NSNull(), owner: "manual"),
                plan("study", "Study block", rel(-25 + shift), rel(65 + shift), attended: done),
                plan("lab", "CS 104 lab", rel(90 + shift), rel(150 + shift), attended: done, hub: course, owner: "cs-102-specialist", zone: "Europe/London"),
                plan("seminar", "Reading group", rel(105 + shift), rel(150 + shift), attended: done, owner: "manual"),
                plan("advising", "Advising call", rel(180 + shift), rel(215 + shift), attended: done, place: ["id": "p9", "title": "Zoom", "address": "https://zoom.us/j/9876543210", "room": NSNull()], owner: "efficiency-specialist"),
            ] + today
        }
        if mode == "states" {
            let rows: [(String, Any, Any)] = [
                ("No answer", NSNull(), NSNull()), ("Going", "yes", NSNull()), ("Not going", "no", NSNull()), ("Attended", NSNull(), true),
                ("Going, attended", "yes", true), ("Not going, attended", "no", true), ("Didn’t attend", NSNull(), false),
                ("Going, didn’t attend", "yes", false), ("Not going, didn’t attend", "no", false),
            ]
            let past = rows.enumerated().map { i, row in plan("past\(i)", row.0, rel(Double(i) * 55 - 1665), rel(Double(i) * 55 - 1620), rsvp: row.1, attended: row.2, owner: "manual") }
            let on = rows.prefix(3).enumerated().map { i, row in plan("on\(i)", row.0, rel(-20), rel(40), rsvp: row.1, owner: "manual") }
            let later = rows.prefix(3).enumerated().map { i, row in plan("later\(i)", row.0, rel(Double(i) * 50 + 60), rel(Double(i) * 50 + 105), rsvp: row.1, owner: "manual") }
            let pinned = [rows[1], rows[2], rows[3], rows[6]].enumerated().map { i, row in
                plan("pinned\(i)", row.0, at(0), at(23, 59), rsvp: row.1, allDay: true, attended: row.2, owner: "manual")
            }
            today = past + on + later + pinned
        }
        if mode == "allday" {
            today += [
                plan("visit", "Parents visiting", at(0, day: -1), at(23, 59, day: 2), allDay: true, owner: "manual"),
                plan("housing", "Housing form due", at(0), at(23, 59), allDay: true),
                plan("break", "Reading day", at(0), at(23, 59), allDay: true, hub: course, owner: "cs-102-specialist"),
            ]
        }
        if mode == "overnight" {
            today += [plan("movie", "Late movie with Sid", at(22, 30), at(1, 15, day: 1), owner: "manual")]
        }
        let loose = (1...3).map { plan("oil\($0)", "Book the oil change", at(9, day: 4 + $0), nil) } + [plan("looseCall", "Call the dentist about the cleaning", at(9, day: 9), nil, owner: "health-specialist")]
        let others = (-3...3).filter { $0 != 0 }.map { d in plan("gym\(d)", "Gym · Upper Strength", at(8, day: d), at(9, day: d), owner: "health-specialist") }
        let all = today + others + [dentist, weekend, trip, quiz] + loose
        return all.filter { p in
            guard let start = (p["start_at"] as? String).flatMap({ try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }) else { return false }
            let end = (p["end_at"] as? String).flatMap { try? Date($0, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) } ?? start
            return start < to && end >= from
        }
    }

    static func task(_ id: String, _ title: String, opens: Any = dayString(-9), closes: String? = nil, done: Bool = false, pastDue: Bool = false, hub: Any = NSNull(), owner: String = "efficiency-specialist", verified: Any = NSNull()) -> [String: Any] {
        ["id": id, "title": title, "body": NSNull(), "opens_on": opens, "closes_at": closes ?? NSNull(), "done": done, "verified_at": verified, "created_at": ago(60 * 24 * 9), "updated_at": ago(60), "past_due": pastDue, "hub": hub, "owner": owner]
    }

    static func tasks(body: [String: Any]) -> [[String: Any]] {
        let mode = plannerMode
        if mode == "empty" || mode == "fail" { return [] }
        if body["someday"] as? Bool == true {
            let gym = (1...12).map { task("gym\($0)", "Gym training split \($0)", opens: NSNull(), owner: "health-specialist", verified: ago(60 * 24 * 3 + 30)) }
            let weigh = (1...4).map { task("weigh\($0)", "Weekly weigh-in \($0)", opens: NSNull(), owner: "health-specialist") }
            return gym + weigh + [task("gift", "Plan Mummy’s birthday gift", opens: NSNull(), owner: "manual"), task("passport", "Look into passport renewal", opens: NSNull(), verified: ago(60 * 24 * 4))]
        }
        if mode == "pastdue" {
            let late = ["Renew the parking permit", "Book flights for Chicago", "Return the library books", "Submit the reimbursement form", "Reply to the landlord", "Upload the lab report", "Pay the phone bill", "Schedule the eye exam", "Send the thank-you note"]
            return late.enumerated().map { index, title in task("late\(index)", title, closes: at(23, 59, day: -1 - index), pastDue: true, hub: index % 3 == 0 ? course : NSNull()) }
                + [task("hw3", "Submit CS 104 homework 3", closes: rel(300)), task("essay", "Outline the ethics essay", closes: at(23, 59))]
        }
        let all = mode == "done" || mode == "after"
        let course2: [String: Any] = ["id": "h2", "title": "CS 104 class"]
        return [
            task("permit", "Renew the parking permit", closes: at(23, 59, day: -2), done: all, pastDue: true),
            task("flights", "Book flights for Chicago", closes: at(23, 59, day: -1), done: all, pastDue: true),
            task("reading", "CS 102 reading: chapters 5 and 6", closes: rel(-30), done: all, pastDue: true, hub: course),
            task("hw3", "Submit CS 104 homework 3", closes: rel(300), done: all, hub: course2),
            task("recruiter", "Reply to the Northwind recruiter", closes: at(12, day: 1), done: all),
            task("spotify", "Pay the Spotify renewal", closes: at(23, 59, day: 2), done: all),
            task("quiz", "CS 102 quiz 2 review sheet, all five problem sets and the long title that must truncate", closes: at(23, 59, day: 3), done: all, hub: course),
            task("linkedin", "Update the LinkedIn headline", done: all),
            task("prof", "Email Prof. Lee", closes: rel(-300), done: true),
        ]
    }

    static func light(_ id: String, _ name: String, tags: [(String, String)], on: Bool, level: Double, mireds: Double) -> [String: Any] {
        ["id": id, "name": name, "kind": "light", "product_name": "Hue White Ambiance", "tags": tags.map { ["id": $0.0, "name": $0.1] },
         "capabilities": [["capability": "on_off", "config": [String: Any]()], ["capability": "level", "config": [String: Any]()], ["capability": "color", "config": ["modes": ["color_temp"]]]],
         "online": true, "state": ["on": ["value": on], "brightness": ["value": level], "color_temp": ["value": mireds], "color_mode": ["value": "color_temp"]]]
    }

    static let bedroom = ("t1", "Room lights")
    static let bed = ("t2", "Bed lights")
    static let desk = ("t3", "Desk lights")
    static let lamps = ("t4", "All lamps")

    /// How Ghar answers: `ok` (five lamps), `colors` (lit, coloured, dim and unreachable lights), `kinds` (two rooms of lights,
    /// a blind, a thermostat, a motion sensor and a plug under Ghar's own state keys, one light its bridge lost), `many`
    /// (twelve rooms, which the page lists as rows), `empty`, `fail` or `hang`.
    static var gharMode: String { (try? String(contentsOfFile: "\(shotsDir)/../ghar.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ok" }

    static func colorLight(_ id: String, _ name: String, tags: [(String, String)], hue: Double, saturation: Double, level: Double, online: Bool = true) -> [String: Any] {
        var device = light(id, name, tags: tags, on: true, level: level, mireds: 370)
        device["capabilities"] = [["capability": "on_off", "config": [String: Any]()], ["capability": "level", "config": [String: Any]()], ["capability": "color", "config": ["modes": ["color_temp", "hue_sat"]]]]
        device["state"] = ["on": ["value": true], "brightness": ["value": level], "hue": ["value": hue], "saturation": ["value": saturation], "color_mode": ["value": "hue_sat"]]
        device["online"] = online
        return device
    }

    /// A device that is not a light, with its capabilities and its state keys as Ghar reports them.
    static func thing(_ id: String, _ name: String, kind: String, tags: [(String, String)], capabilities: [String], state: [String: Any]) -> [String: Any] {
        ["id": id, "name": name, "kind": kind, "product_name": NSNull(), "tags": tags.map { ["id": $0.0, "name": $0.1] },
         "capabilities": capabilities.map { ["capability": $0, "config": [String: Any]()] }, "online": true, "state": state.mapValues { ["value": $0] }]
    }

    static var devices: [[String: Any]] {
        if gharMode == "empty" { return [] }
        if gharMode == "kinds" {
            let living = ("k1", "Living room"), hall = ("k2", "Hall")
            var lost = light("e5", "Porch light", tags: [hall], on: true, level: 70, mireds: 370)
            lost["state"] = ["on": ["value": true], "brightness": ["value": 70], "reachable": ["value": false]]
            return [
                light("e1", "Floor lamp", tags: [living], on: true, level: 65, mireds: 400),
                light("e2", "Shelf light", tags: [living], on: false, level: 0, mireds: 370),
                thing("e3", "Blind", kind: "cover", tags: [living], capabilities: ["cover"], state: ["open_percent": 60]),
                thing("e4", "Heating", kind: "thermostat", tags: [living], capabilities: ["thermostat"], state: ["temperature": 21.5, "heat_setpoint": 21]),
                lost,
                thing("e6", "Hall sensor", kind: "occupancy", tags: [hall], capabilities: ["occupancy"], state: ["occupancy": true]),
                thing("e7", "Kettle", kind: "plug", tags: [], capabilities: ["on_off"], state: ["on": false]),
            ]
        }
        if gharMode == "many" {
            let rooms = ["Kitchen", "Living room", "Bedroom", "Office", "Hall", "Porch", "Bathroom", "Garage", "Nursery", "Garden", "Stairs", "Dining room"]
            return rooms.enumerated().flatMap { index, room in
                let tag = ("m\(index)", room)
                return (0..<(3 - index / 4)).map { n in
                    light("m\(index)-\(n)", "\(room) \(n + 1)", tags: [tag], on: (index + n) % 3 == 0, level: Double(40 + 15 * n), mireds: 300 + Double(20 * index))
                }
            } + [thing("m-plug", "Kettle", kind: "plug", tags: [], capabilities: ["on_off"], state: ["on": true])]
        }
        if gharMode == "colors" {
            return [
                light("d1", "Bedside lamp", tags: [bed, bedroom, lamps], on: true, level: 80, mireds: 370),
                colorLight("d2", "Light strip", tags: [bed, bedroom], hue: 170, saturation: 220, level: 55),
                colorLight("d3", "Reading light", tags: [bedroom], hue: 20, saturation: 200, level: 8),
                colorLight("d4", "Desk lamp", tags: [desk, lamps], hue: 0, saturation: 0, level: 100),
                colorLight("d5", "Hallway", tags: [], hue: 120, saturation: 200, level: 40, online: false),
                light("d6", "Pendant", tags: [], on: false, level: 0, mireds: 370),
            ]
        }
        return [
            light("d1", "Bedside lamp", tags: [bed, bedroom, lamps], on: true, level: 60, mireds: 370),
            light("d2", "Ceiling", tags: [bedroom], on: true, level: 35, mireds: 330),
            light("d3", "Light strip", tags: [bed, bedroom], on: false, level: 0, mireds: 370),
            light("d4", "Desk lamp", tags: [desk, lamps], on: true, level: 100, mireds: 220),
            light("d5", "Pendant", tags: [], on: false, level: 0, mireds: 370),
        ]
    }

    static func vault(_ id: String, _ name: String, user: String?, uri: String?, totp: Bool = false, fav: Bool = false, folder: String? = nil, type: String = "login", detail: [String: Any]? = nil, notes: Bool = false, updatedDaysAgo: Double = 20, password: Bool = true, usedMinutesAgo: Double? = nil, usedBy: String? = nil, usedHow: String = "login") -> [String: Any] {
        var item: [String: Any] = ["id": id, "lastUsed": usedMinutesAgo.map { ["at": ago($0), "by": usedBy ?? NSNull(), "how": usedHow] as [String: Any] } ?? NSNull(), "name": name, "favorite": fav, "folder_id": folder ?? NSNull(), "type": type, "has_notes": notes, "revision_date": ago(updatedDaysAgo * 1440),
         "login": type == "login" ? ["username": user ?? NSNull(), "uris": uri.map { [["uri": $0]] } ?? [], "has_password": password, "has_totp": totp] as [String: Any] : NSNull()]
        if type != "login", let detail { item[type] = detail }
        return item
    }

    /// How Chaavi answers: `ok`, `types` (one item of every type), `empty`, `fail` or `hang`, set through vault.txt by `ChaaviModeHost`.
    static var vaultMode: String { (try? String(contentsOfFile: "\(shotsDir)/../vault.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "ok" }

    /// One item of every type Chaavi stores, so a picture shows every type icon.
    static var vaultItemsOfEveryType: [[String: Any]] {
        [
            vault("t1", "GitHub", user: "alexsample", uri: "github.com", totp: true, fav: true),
            vault("t2", "Wi-Fi at home", user: nil, uri: nil, type: "note"),
            vault("t3", "Visa ending 4242", user: nil, uri: nil, folder: "f1", type: "card", detail: ["brand": "Visa", "exp_month": "08", "exp_year": "2028", "has_number": true, "has_code": true]),
            vault("t4", "Alex Sample", user: nil, uri: nil, type: "identity", detail: ["email": "alex@example.com", "has_ssn": true]),
            vault("t5", "Dadi box", user: nil, uri: nil, folder: "f2", type: "sshKey", detail: ["key_fingerprint": "SHA256:Qm9nZnVzRml4dHVyZUZpbmdlcnByaW50", "has_private_key": true]),
            vault("t6", "Checking", user: nil, uri: nil, type: "bankAccount", detail: ["bank_name": "Capital One", "account_type": "Checking", "has_account_number": true, "has_pin": true]),
            vault("t7", "Driving licence", user: nil, uri: nil, type: "driversLicense", detail: ["issuing_state": "ZZ", "expiration_date": "2029-03-14", "has_license_number": true]),
            vault("t8", "Passport", user: nil, uri: nil, type: "passport", detail: ["issuing_country": "USA", "expiration_date": "2033-06-01", "has_passport_number": true]),
        ]
    }

    static var vaultItems: [[String: Any]] {
        switch vaultMode {
        case "types": return vaultItemsOfEveryType
        case "empty": return []
        default: break
        }
        return [
            vault("i1", "LinkedIn", user: nil, uri: "linkedin.com", totp: true, fav: true, updatedDaysAgo: 54, usedMinutesAgo: 120, usedBy: "browser-helper:b1"),
            vault("i2", "School login", user: "alex11", uri: "example.edu", folder: "f1", updatedDaysAgo: 47, usedMinutesAgo: 60 * 24 * 130, usedBy: "terminal-helper:t2", usedHow: "secret"),
            vault("i3", "GitHub", user: nil, uri: "github.com", totp: true, folder: "f2", updatedDaysAgo: 47, usedMinutesAgo: 60 * 24 * 3, usedBy: "thaali", usedHow: "totp"),
            vault("i4", "Anthropic", user: "alex@example.com", uri: "console.anthropic.com", folder: "f3", updatedDaysAgo: 9, usedMinutesAgo: 25, usedBy: "khisso-autofill", usedHow: "login"),
            vault("i5", "Trello", user: nil, uri: "trello.com", updatedDaysAgo: 47),
            vault("i6", "Wi-Fi at home", user: nil, uri: nil, type: "note", notes: true, updatedDaysAgo: 49),
            vault("i7", "Apple Card", user: nil, uri: nil, type: "card", detail: ["brand": "Mastercard", "exp_month": "11", "exp_year": "2029", "has_number": true, "has_code": true]),
            vault("i8", "Capital One 360", user: nil, uri: nil, type: "bankAccount", detail: ["bank_name": "Capital One", "account_type": "Savings", "has_account_number": true]),
            vault("i9", "Vercel", user: nil, uri: "vercel.com", updatedDaysAgo: 47),
        ]
    }

    static var status: [String: Any] {
        ["uptime_seconds": 11 * 86400 + 3600 * 4, "services": ["hath", "dwar", "yaad", "ghar", "chaavi", "nas"].map { ["name": $0, "healthy": true] },
         "disk": ["free_bytes": 380_000_000_000, "total_bytes": 1_000_000_000_000, "used_percent": 62],
         "disks": [["name": "nvme0n1", "model": "Samsung 990 Pro", "mount": "/", "free_bytes": 380_000_000_000, "total_bytes": 1_000_000_000_000, "used_percent": 62]],
         "cpu": ["name": "cpu", "used_percent": 18], "memory": ["name": "memory", "used_percent": 47]]
    }
}
