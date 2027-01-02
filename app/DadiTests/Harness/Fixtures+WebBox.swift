import Foundation

/// A refusal the stubbed box answers with: a status and Nas's error body.
struct StubRefusal {
    let status: Int
    let type: String
    let message: String

    static func invalid(_ message: String) -> StubRefusal { StubRefusal(status: 400, type: "invalid_request", message: message) }
    static func missing(_ what: String) -> StubRefusal { StubRefusal(status: 404, type: "not_found", message: "no such \(what)") }
}

/// The stubbed box's workspaces, folders and tabs, kept for the run, so a write shows in the next read as it does on Nas:
/// tabs made, turned into another kind, moved, pinned, returned to their pin and deleted, folders made, renamed and
/// deleted, each with the refusal Nas gives. It starts from `Fixtures.webTree` and starts again when `nasMode` changes.
enum WebBox {
    nonisolated(unsafe) private static var held: [String: Any]?
    nonisolated(unsafe) private static var mode = ""
    nonisolated(unsafe) private static var minted = 0
    private static let lock = NSLock()

    /// GET /web/tree?v=4.
    static var tree: [String: Any] { lock.withLock { current() } }

    /// Starts the tree again from the fixture.
    static func reset() { lock.withLock { held = nil } }

    private static func current() -> [String: Any] {
        if held == nil || mode != HarnessState.nasMode {
            held = Fixtures.webTree
            mode = HarnessState.nasMode
        }
        return held ?? [:]
    }

    /// Answers a write to /web: the body Nas would send, a `StubRefusal`, or nil for a route this box does not have.
    static func write(_ method: String, _ path: String, _ body: [String: Any]) -> Any? {
        lock.withLock {
            var box = Box(tree: current())
            let parts = path.split(separator: "/").map(String.init)
            let answer = box.route(method, Array(parts.dropFirst()), body)
            if !(answer is StubRefusal), answer != nil {
                box.renumber()
                box.rev += 1
                held = box.json
            }
            // What a tab or folder route answers is the row as it stands after the renumbering.
            if let asked = answer as? [String: Any], let id = asked["id"] as? String, let now = box.folders.first(where: { $0["id"] as? String == id }) { return now }
            if let asked = answer as? [String: Any], let id = asked["id"] as? String, let now = box.tabs.first(where: { $0["id"] as? String == id }) { return now }
            if let asked = answer as? [String: Any], let tab = asked["tab"] as? [String: Any], let id = tab["id"] as? String, let now = box.tabs.first(where: { $0["id"] as? String == id }) {
                return asked.merging(["tab": now]) { _, new in new }
            }
            return answer
        }
    }

    private static func mint(_ prefix: String) -> String {
        minted += 1
        return prefix + String(format: "%08x", 0xb0c0_0000 + minted)
    }

    private struct Box {
        var rev: Int
        var workspaces: [[String: Any]]
        var folders: [[String: Any]]
        var tabs: [[String: Any]]

        init(tree: [String: Any]) {
            rev = tree["rev"] as? Int ?? 0
            workspaces = tree["workspaces"] as? [[String: Any]] ?? []
            folders = tree["folders"] as? [[String: Any]] ?? []
            tabs = tree["tabs"] as? [[String: Any]] ?? []
        }

        var json: [String: Any] { ["rev": rev, "workspaces": workspaces, "folders": folders, "tabs": tabs] }

        private func at(_ id: String) -> Int? { tabs.firstIndex { $0["id"] as? String == id } }

        /// The order that puts a tab or folder after sibling `after` (`""` first, nil last) among `siblings`.
        private func slot(after: String?, among siblings: [[String: Any]]) -> Double {
            let orders = siblings.compactMap { ($0["order"] as? NSNumber)?.doubleValue }
            guard let after else { return (orders.max() ?? -1) + 1 }
            if after.isEmpty { return (orders.min() ?? 0) - 1 }
            return (siblings.first { $0["id"] as? String == after }.flatMap { ($0["order"] as? NSNumber)?.doubleValue } ?? (orders.max() ?? 0)) + 0.5
        }

        /// The siblings a tab with these traits is ordered among: a folder's tabs, the pinned tier with its folders, or the temporary tabs.
        private func siblings(workspace: String, folder: String?, pinned: Bool, except id: String) -> [[String: Any]] {
            if let folder { return tabs.filter { $0["composed_in"] == nil && $0["folder_id"] as? String == folder && $0["id"] as? String != id } }
            let roots = tabs.filter { $0["composed_in"] == nil && $0["workspace_id"] as? String == workspace && $0["folder_id"] == nil && ($0["pinned"] as? Bool ?? false) == pinned && $0["id"] as? String != id }
            return pinned ? roots + folders.filter { $0["workspace_id"] as? String == workspace } : roots
        }

        /// Numbers every list from zero again, as a commit does.
        mutating func renumber() {
            for workspace in workspaces.compactMap({ $0["id"] as? String }) {
                var lists: [[(kind: String, id: String, order: Double)]] = []
                func entry(_ kind: String, _ row: [String: Any]) -> (kind: String, id: String, order: Double) {
                    (kind, row["id"] as? String ?? "", (row["order"] as? NSNumber)?.doubleValue ?? 0)
                }
                // A pane has no seat: its order is its place in its composed tab's layout, which nothing here changes.
                let own = tabs.filter { $0["workspace_id"] as? String == workspace && $0["composed_in"] == nil }
                let roots = own.filter { $0["folder_id"] == nil }
                let groups = folders.filter { $0["workspace_id"] as? String == workspace }
                lists.append(roots.filter { $0["pinned"] as? Bool == true }.map { entry("tab", $0) } + groups.map { entry("folder", $0) })
                lists.append(roots.filter { $0["pinned"] as? Bool != true }.map { entry("tab", $0) })
                for group in groups { lists.append(own.filter { $0["folder_id"] as? String == group["id"] as? String }.map { entry("tab", $0) }) }
                for list in lists {
                    for (order, row) in list.sorted(by: { $0.order < $1.order }).enumerated() {
                        if row.kind == "tab", let index = at(row.id) { tabs[index]["order"] = order }
                        if row.kind == "folder", let index = folders.firstIndex(where: { $0["id"] as? String == row.id }) { folders[index]["order"] = order }
                    }
                }
            }
        }

        private func blank(_ id: String, _ workspace: String, kind: String) -> [String: Any] {
            ["id": id, "workspace_id": workspace, "kind": kind, "order": 0, "pinned": false, "where": "box", "state": "frozen", "loading": false, "url": "", "title": "",
             "can_back": false, "can_forward": false, "created_by": "user", "created_at": Fixtures.ago(0), "last_used_at": Fixtures.ago(0), "last_opened_at": Fixtures.ago(0),
             "expires_at": Date.now.addingTimeInterval(36 * 3600).formatted(Fixtures.iso)]
        }

        /// Fills what a tab of `kind` carries from a create or a become.
        private func fill(_ tab: inout [String: Any], kind: String, _ body: [String: Any]) -> StubRefusal? {
            tab["kind"] = kind
            switch kind {
            case "web":
                guard let url = body["url"] as? String else { return .invalid("url is required for a web tab") }
                tab["url"] = url
                tab["domain"] = URL(string: url)?.host() ?? ""
                tab["where"] = body["where"] as? String ?? "box"
                if let title = body["title"] as? String { tab["title"] = title }
            case "file":
                guard let path = body["path"] as? String, path.hasPrefix("/") || path.hasPrefix("file:///") else { return .invalid("path must be absolute") }
                tab["path"] = path
            case "terminal":
                let cwd = body["cwd"] as? String ?? "/var/home/ankur"
                tab["state"] = "live"
                tab["terminal_id"] = "t\(100 + tabs.count)"
                tab["terminal"] = ["alive": true, "busy": false, "cwd": cwd]
            case "new":
                break
            default:
                return .invalid("unknown kind \(kind)")
            }
            return nil
        }

        /// Pins or unpins `tab` in place, with the bookmark Nas keeps for its kind.
        private func setPinned(_ tab: inout [String: Any], _ pinned: Bool, _ body: [String: Any]) -> StubRefusal? {
            tab["pinned"] = pinned
            for key in ["pinned_url", "pinned_path", "pinned_cwd"] { tab[key] = nil }
            guard pinned else {
                tab["expires_at"] = Date.now.addingTimeInterval(36 * 3600).formatted(Fixtures.iso)
                return nil
            }
            tab["expires_at"] = nil
            switch tab["kind"] as? String ?? "web" {
            case "file": tab["pinned_path"] = body["pinned_path"] ?? tab["path"]
            case "terminal":
                guard let cwd = body["pinned_cwd"] ?? (tab["terminal"] as? [String: Any])?["cwd"] else { return .invalid("pinning a terminal tab whose directory is not known needs pinned_cwd") }
                tab["pinned_cwd"] = cwd
            default: tab["pinned_url"] = body["pinned_url"] ?? tab["url"]
            }
            return nil
        }

        mutating func route(_ method: String, _ parts: [String], _ body: [String: Any]) -> Any? {
            switch (method, parts.first ?? "", parts.count) {
            case ("POST", "workspaces", 1):
                let made: [String: Any] = ["id": WebBox.mint("w-"), "name": body["name"] ?? "", "order": workspaces.count, "created_at": Fixtures.ago(0)]
                workspaces.append(made)
                return ["workspace": made]
            case ("PATCH", "workspaces", 2):
                guard let index = workspaces.firstIndex(where: { $0["id"] as? String == parts[1] }) else { return StubRefusal.missing("workspace") }
                workspaces[index]["name"] = body["name"]
                return workspaces[index]
            case ("DELETE", "workspaces", 2):
                workspaces.removeAll { $0["id"] as? String == parts[1] }
                folders.removeAll { $0["workspace_id"] as? String == parts[1] }
                tabs.removeAll { $0["workspace_id"] as? String == parts[1] }
                return [String: Any]()
            case ("POST", "workspaces", 3) where parts[2] == "folders":
                let made: [String: Any] = ["id": WebBox.mint("f-"), "workspace_id": parts[1], "name": body["name"] ?? "", "order": slot(after: nil, among: siblings(workspace: parts[1], folder: nil, pinned: true, except: ""))]
                folders.append(made)
                return made
            case ("PATCH", "folders", 2):
                guard let index = folders.firstIndex(where: { $0["id"] as? String == parts[1] }) else { return StubRefusal.missing("folder") }
                if let name = body["name"] { folders[index]["name"] = name }
                if let after = body["after"] as? String {
                    let workspace = folders[index]["workspace_id"] as? String ?? ""
                    let among = siblings(workspace: workspace, folder: nil, pinned: true, except: parts[1])
                    guard after.isEmpty || among.contains(where: { $0["id"] as? String == after }) else { return StubRefusal.invalid("after names no pinned sibling") }
                    folders[index]["order"] = slot(after: after, among: among)
                }
                return folders[index]
            case ("DELETE", "folders", 2):
                if tabs.contains(where: { $0["folder_id"] as? String == parts[1] }) { return StubRefusal(status: 409, type: "folder_not_empty", message: "the folder still holds tabs") }
                folders.removeAll { $0["id"] as? String == parts[1] }
                return [String: Any]()
            case ("POST", "workspaces", 3) where parts[2] == "tabs":
                if let id = body["id"] as? String, let index = at(id) { return tabs[index] }
                let kind = body["kind"] as? String ?? "web"
                var tab = blank(body["id"] as? String ?? WebBox.mint("t-"), parts[1], kind: kind)
                if let refusal = fill(&tab, kind: kind, body) { return refusal }
                let folder = body["folder_id"] as? String
                if folder != nil { tab["folder_id"] = folder }
                if body["pinned"] as? Bool == true || folder != nil, let refusal = setPinned(&tab, true, body) { return refusal }
                tab["order"] = slot(after: body["after"] as? String, among: siblings(workspace: parts[1], folder: folder, pinned: tab["pinned"] as? Bool ?? false, except: ""))
                tabs.append(tab)
                return tab
            case ("POST", "tabs", 3) where parts[2] == "become":
                guard let index = at(parts[1]) else { return StubRefusal.missing("tab") }
                let kind = body["kind"] as? String ?? ""
                let was = tabs[index]
                if was["kind"] as? String == kind { return was }
                // Any of the owner's tabs becomes another kind in place: its id, workspace, folder, position and pin stay,
                // everything of the old kind goes, and a terminal with a command running is kept unless told to end it.
                if (was["created_by"] as? String ?? "").hasPrefix("agent:") { return StubRefusal(status: 403, type: "workspace_system_owned", message: "an agent's tab is not converted") }
                if (was["terminal"] as? [String: Any])?["busy"] as? Bool == true, body["end_running"] as? Bool != true {
                    return StubRefusal(status: 409, type: "terminal_busy", message: "a command is running")
                }
                var tab = blank(parts[1], was["workspace_id"] as? String ?? "", kind: kind)
                for key in ["folder_id", "order", "pinned", "created_by", "created_at"] { tab[key] = was[key] }
                if let refusal = fill(&tab, kind: kind, body) { return refusal }
                if was["pinned"] as? Bool == true, let refusal = setPinned(&tab, true, [:]) { return refusal }
                tabs[index] = tab
                return tab
            case ("POST", "tabs", 3) where parts[2] == "opened":
                guard let index = at(parts[1]) else { return StubRefusal.missing("tab") }
                tabs[index]["last_opened_at"] = Fixtures.ago(0)
                // Opening a terminal whose shell has ended starts one where it was left (its pin, when it has one).
                if tabs[index]["kind"] as? String == "terminal", tabs[index]["state"] as? String == "gone" {
                    let left = (tabs[index]["terminal"] as? [String: Any])?["cwd"] as? String
                    tabs[index]["state"] = "live"
                    tabs[index]["terminal_id"] = "sh-" + String(UUID().uuidString.prefix(6)).lowercased()
                    tabs[index]["terminal"] = ["alive": true, "busy": false, "cwd": tabs[index]["pinned_cwd"] as? String ?? left ?? "/var/home/ankur"]
                }
                return tabs[index]
            case ("POST", "tabs", 3) where parts[2] == "freeze":
                guard let index = at(parts[1]) else { return StubRefusal.missing("tab") }
                // Unloading a composed tab unloads every pane as its kind does: here, its shells end.
                if tabs[index]["kind"] as? String == "composed" {
                    for pane in tabs.indices where tabs[pane]["composed_in"] as? String == parts[1] && tabs[pane]["kind"] as? String == "terminal" {
                        let left = (tabs[pane]["terminal"] as? [String: Any])?["cwd"] as? String
                        tabs[pane]["state"] = "gone"
                        tabs[pane]["terminal"] = ["alive": false, "busy": false, "cwd": left ?? "/var/home/ankur"]
                    }
                    return tabs[index]
                }
                // Unloading a terminal ends its shell and keeps the tab, gone, at the folder the shell was in.
                guard tabs[index]["kind"] as? String == "terminal" else { return StubRefusal(status: 409, type: "tab_not_web", message: "only a terminal is unloaded on the box from the phone") }
                if (tabs[index]["created_by"] as? String ?? "").hasPrefix("agent:") { return StubRefusal(status: 403, type: "workspace_system_owned", message: "an agent's tab is not unloaded") }
                let left = (tabs[index]["terminal"] as? [String: Any])?["cwd"] as? String
                tabs[index]["state"] = "gone"
                tabs[index]["terminal"] = ["alive": false, "busy": false, "cwd": left ?? "/var/home/ankur"]
                return tabs[index]
            case ("PATCH", "tabs", 3) where parts[2] == "local":
                guard let index = at(parts[1]) else { return StubRefusal.missing("tab") }
                guard tabs[index]["where"] as? String == "local" else { return StubRefusal(status: 409, type: "tab_not_local", message: "the tab runs on the box; this is for local tabs") }
                for key in ["url", "title", "can_back", "can_forward"] { if let value = body[key] { tabs[index][key] = value } }
                if let url = body["url"] as? String { tabs[index]["domain"] = URL(string: url)?.host() ?? "" }
                return tabs[index]
            case ("PATCH", "tabs", 2):
                return patch(parts[1], body)
            case ("DELETE", "tabs", 2):
                // The phone deletes a composed tab whole and never a pane alone.
                if let index = at(parts[1]), tabs[index]["composed_in"] != nil { return StubRefusal(status: 409, type: "tab_is_pane", message: "a pane leaves its composed tab on the desk") }
                tabs.removeAll { $0["id"] as? String == parts[1] || $0["composed_in"] as? String == parts[1] }
                return [String: Any]()
            default:
                return nil
            }
        }

        private mutating func patch(_ id: String, _ body: [String: Any]) -> Any? {
            guard let index = at(id) else { return StubRefusal.missing("tab") }
            var tab = tabs[index]
            let kind = tab["kind"] as? String ?? "web"
            let pinnedNow = tab["pinned"] as? Bool ?? false
            if body["layout"] != nil || body["pinned_layout"] != nil { return StubRefusal.invalid("the phone never arranges a composed tab") }
            if kind == "composed", let name = body["name"] as? String {
                guard (1...80).contains(name.count) else { return StubRefusal.invalid("name must be 1 to 80 characters") }
                tab["name"] = name
                tabs[index] = tab
                return ["tab": tab, "reopened": false]
            }
            if tab["composed_in"] != nil, body["pinned"] != nil || body["after"] != nil || body["folder_id"] != nil || body["workspace_id"] != nil {
                return StubRefusal(status: 409, type: "tab_is_pane", message: "a pane has no seat of its own")
            }
            if body["home"] as? Bool == true {
                guard pinnedNow else { return StubRefusal(status: 409, type: "tab_not_pinned", message: "the tab is not pinned") }
                if kind == "composed" { tab["layout"] = tab["pinned_layout"] ?? tab["layout"] }
                if kind == "file" { tab["path"] = tab["pinned_path"] }
                if kind == "terminal" {
                    var shell = tab["terminal"] as? [String: Any] ?? [:]
                    if tab["state"] as? String == "gone" { return StubRefusal(status: 409, type: "terminal_gone", message: "the shell has ended") }
                    if shell["busy"] as? Bool == true { return StubRefusal(status: 409, type: "terminal_busy", message: "a command is running") }
                    shell["cwd"] = tab["pinned_cwd"]
                    tab["terminal"] = shell
                }
                tabs[index] = tab
                return ["tab": tab, "reopened": false]
            }
            if let path = body["path"] as? String {
                guard kind == "file" else { return StubRefusal.invalid("path belongs to a file tab") }
                tab["path"] = path
                tabs[index] = tab
                return ["tab": tab, "reopened": false]
            }
            for (key, of) in [("pinned_path", "file"), ("pinned_cwd", "terminal"), ("pinned_url", "web")] where body[key] != nil && body["pinned"] == nil && body["folder_id"] == nil {
                guard kind == of else { return StubRefusal.invalid("\(key) belongs to a \(of) tab") }
                guard pinnedNow else { return StubRefusal(status: 409, type: "tab_not_pinned", message: "the tab is not pinned") }
                tab[key] = body[key]
                tabs[index] = tab
                return ["tab": tab, "reopened": false]
            }
            if kind == "new", body["pinned"] != nil || body["folder_id"] != nil || body["workspace_id"] != nil { return StubRefusal.invalid("a new tab is not pinned or moved") }
            var workspace = tab["workspace_id"] as? String ?? ""
            var folder = tab["folder_id"] as? String
            var pinned = pinnedNow
            if let to = body["workspace_id"] as? String, to != workspace {
                guard kind == "web" else { return StubRefusal.invalid("a \(kind) tab does not change workspace") }
                guard workspaces.contains(where: { $0["id"] as? String == to }) else { return StubRefusal.missing("workspace") }
                (workspace, folder) = (to, nil)
            }
            if let to = body["folder_id"] as? String {
                if to.isEmpty { folder = nil } else {
                    guard folders.contains(where: { $0["id"] as? String == to && $0["workspace_id"] as? String == workspace }) else { return StubRefusal.invalid("no such folder in the workspace") }
                    folder = to
                }
            }
            if let asked = body["pinned"] as? Bool { pinned = asked }
            if folder != nil {
                if body["pinned"] as? Bool == false { return StubRefusal(status: 409, type: "tab_in_folder", message: "a tab in a folder stays pinned") }
                pinned = true
            }
            if pinned != pinnedNow, let refusal = setPinned(&tab, pinned, body) { return refusal }
            let moved = pinned != pinnedNow || folder != tab["folder_id"] as? String || workspace != tab["workspace_id"] as? String || body["after"] != nil
            tab["workspace_id"] = workspace
            tab["folder_id"] = folder
            if moved {
                let after: String? = body["after"] as? String ?? (pinned != pinnedNow && !pinned ? "" : nil)
                tab["order"] = slot(after: after, among: siblings(workspace: workspace, folder: folder, pinned: pinned, except: id))
            }
            tabs[index] = tab
            return ["tab": tab, "reopened": false]
        }
    }
}
