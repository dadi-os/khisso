import Foundation

extension Fixtures {
    /// GET /web/tree?v=4 as the stubbed box first answers it (``WebBox`` keeps what is written to it), by `nasMode`: `quiet` is a space with no tabs, anything else holds pinned and open tabs and one live agent workspace with a helper at work.
    static var webTree: [String: Any] {
        func tab(_ id: String, _ workspace: String, _ title: String, _ host: String, pinned: Bool = false, order: Int = 0, expires: Double? = nil, extra: [String: Any] = [:]) -> [String: Any] {
            var tab: [String: Any] = ["id": id, "workspace_id": workspace, "order": order, "pinned": pinned, "where": "local", "state": "frozen", "loading": false,
                "url": "https://\(host)/", "domain": host, "title": title, "snapshot_version": 0, "can_back": false, "can_forward": false, "created_by": "user", "created_at": ago(600), "last_used_at": ago(30), "last_opened_at": ago(30)]
            if let expires { tab["expires_at"] = Date.now.addingTimeInterval(expires * 3600).formatted(iso) }
            return tab.merging(extra) { _, new in new }
        }
        let own: [[String: Any]] = [["id": "w-1", "name": "Personal", "order": 0, "created_at": ago(900)], ["id": "w-2", "name": "School", "order": 1, "created_at": ago(900), "icon": "flask", "color": "teal"]]
        let agent: [String: Any] = ["id": "w-9", "name": "career-manager", "owner": ["kind": "agent", "agent_id": "career-manager"], "live": true, "order": 105, "created_at": ago(900)]
        if HarnessState.nasMode == "quiet" { return ["rev": 1, "workspaces": own, "folders": [Any](), "tabs": [Any]()] }
        let home = "/var/home/ankur"
        func box(_ id: String, _ kind: String, pinned: Bool = false, order: Int, folder: String? = nil, _ extra: [String: Any]) -> [String: Any] {
            var made = tab(id, "w-1", "", "", pinned: pinned, order: order, expires: pinned ? nil : 20, extra: ["kind": kind, "where": "box", "url": "", "domain": ""])
            if let folder { made["folder_id"] = folder }
            return made.merging(extra) { _, new in new }
        }
        func desk(_ left: Double) -> [String: Any] {
            ["split": "row", "sizes": [left, 1 - left], "children": [["pane": "t-desk-file"], ["split": "column", "sizes": [0.5, 0.5], "children": [["pane": "t-desk-docs"], ["pane": "t-desk-term"]]]]]
        }
        let folders: [[String: Any]] = [["id": "f-1", "workspace_id": "w-1", "name": "Course", "order": 1], ["id": "f-2", "workspace_id": "w-1", "name": "Later", "order": 3]]
        let tabs: [[String: Any]] = [
            tab("t-1", "w-1", "Gmail", "mail.google.com", pinned: true),
            tab("t-2", "w-1", "Piazza", "piazza.com", pinned: true, order: 0, extra: ["folder_id": "f-1", "url": "https://piazza.com/class/abc", "pinned_url": "https://piazza.com/"]),
            box("t-file", "file", pinned: true, order: 1, folder: "f-1", ["path": "file://\(home)/Documents/gym%20plan.md", "pinned_path": "\(home)/Documents"]),
            tab("t-3", "w-1", "Calendar", "calendar.google.com", pinned: true, order: 2),
            box("t-docs", "file", pinned: true, order: 4, ["path": "\(home)/Documents/Receipts", "pinned_path": "\(home)/Documents/Receipts"]),
            box("t-term", "terminal", pinned: true, order: 5, ["state": "live", "terminal_id": "t7", "pinned_cwd": "\(home)/Projects/thaali",
                "terminal": ["alive": true, "busy": true, "cwd": "\(home)/Projects/thaali/src", "command": "npm run dev"]]),
            // A pinned composed tab, big on the left and two stacked on the right, its arrangement moved off its pin.
            box("t-desk", "composed", pinned: true, order: 6, ["name": "Tidepool desk", "layout": desk(0.58), "pinned_layout": desk(0.5)]),
            box("t-desk-file", "file", pinned: true, order: 0, ["composed_in": "t-desk", "path": "\(home)/Projects/tidepool/tides.ts", "pinned_path": "\(home)/Projects/tidepool/tides.ts"]),
            tab("t-desk-docs", "w-1", "Installing Fernway", "docs.fernway.example", pinned: true, order: 1, extra: ["composed_in": "t-desk", "pinned_url": "https://docs.fernway.example/"]),
            box("t-desk-term", "terminal", pinned: true, order: 2, ["composed_in": "t-desk", "state": "live", "terminal_id": "t10", "pinned_cwd": "\(home)/Projects/tidepool",
                "terminal": ["alive": true, "busy": true, "cwd": "\(home)/Projects/tidepool", "command": "npm run dev"]]),
            tab("t-4", "w-1", "Hacker News", "news.ycombinator.com", order: 0, expires: 14),
            // A temporary composed tab of two pages side by side, still under the name it was born with.
            box("t-pair", "composed", order: 7, ["name": "Composed Tab", "layout": ["split": "row", "sizes": [0.5, 0.5], "children": [["pane": "t-pair-a"], ["pane": "t-pair-b"]]]]),
            tab("t-pair-a", "w-1", "Kiln schedule", "kiln.example", order: 0, expires: 20, extra: ["composed_in": "t-pair"]),
            tab("t-pair-b", "w-1", "Tide tables", "tides.example", order: 1, expires: 20, extra: ["composed_in": "t-pair"]),
            // One whose layout names a pane that is not there: shown as unreadable, its pane never a row of its own.
            box("t-torn", "composed", order: 8, ["name": "Torn", "layout": ["split": "column", "sizes": [0.5, 0.5], "children": [["pane": "t-torn-a"], ["pane": "t-lost"]]]]),
            tab("t-torn-a", "w-1", "Orphan", "orphan.example", order: 0, expires: 20, extra: ["composed_in": "t-torn"]),
            tab("t-5", "w-1", "Swift documentation for WKWebsiteDataStore", "developer.apple.com", order: 1, expires: 31),
            tab("t-8", "w-1", "", "", order: 2, extra: ["url": "about:blank"]),
            box("t-new", "new", order: 3, [:]),
            box("t-shell", "terminal", order: 4, ["state": "live", "terminal_id": "t8", "terminal": ["alive": true, "busy": false, "cwd": home]]),
            box("t-ended", "terminal", order: 5, ["state": "gone", "terminal_id": "t9", "terminal": ["alive": false, "busy": false, "cwd": "\(home)/Projects"]]),
            box("t-unreachable", "file", order: 6, ["path": "\(home)/Documents/budget.csv"]),
            tab("t-7", "w-2", "", "", extra: ["url": "about:blank"]),
            tab("t-6", "w-9", "Search results - Gmail", "mail.google.com", extra: ["where": "box", "state": "live", "created_by": "agent:career-manager", "expires_at": Date.now.addingTimeInterval(2400).formatted(iso),
                "driving": ["task": "task/browser/5f74b0ee", "since": ago(3), "instruction": "Stay on the Gmail inbox list and finish the 5:00 PM pass"]]),
        ]
        return ["rev": 600, "workspaces": own + [agent], "folders": folders, "tabs": tabs]
    }
}
