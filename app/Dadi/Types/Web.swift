import Foundation

/// Who owns a workspace: an agent's workspace is system-owned (Nas makes and removes it); a user workspace has no owner.
struct WebOwner: Decodable, Sendable, Hashable {
    let kind: String
    let agentId: String?
}

/// One workspace of Nas's browser tree (a space): a profile that holds tabs. A user workspace is the owner's; an agent workspace
/// is system-owned and listed only while `live`. A workspace has an id, a name and a place, nothing to look at: it is drawn as
/// the letter tile of its name.
struct WebWorkspace: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let order: Int
    let owner: WebOwner?
    /// Present on agent workspaces only: whether the workspace holds at least one tab.
    let live: Bool?

    /// Whether an agent owns it.
    var isAgent: Bool { owner != nil }

    /// Whether the box has not answered for this workspace yet: it is shown under a temporary id until its create is sent.
    var isPending: Bool { id.hasPrefix(Self.pendingPrefix) }

    /// What a temporary workspace id starts with.
    static let pendingPrefix = "pending-"

    /// The workspace shown the moment it is named, before the box has made it: last among the owner's, under a temporary id.
    static func pending(name: String, order: Int) -> WebWorkspace {
        WebWorkspace(id: pendingPrefix + WebTab.hex(4), name: name, order: order, owner: nil, live: nil)
    }
}

/// One folder of a workspace: a named group of tabs. A folder is always pinned: it stands among the workspace's pinned tabs,
/// in one order with them, and every tab in it is pinned. Only the owner's workspaces hold folders.
struct WebFolder: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let workspaceId: String
    let name: String
    /// Its place among the workspace's pinned root tabs and folders, which share one order.
    var order: Int
}

/// What a helper working on a tab is doing, from `Tab.driving`.
struct WebDriving: Decodable, Sendable, Hashable {
    /// The task's address, `task/browser/<id>` or `task/terminal/<id>`.
    let task: String
    let since: Date
    /// The steer the helper was given, cut to 500 characters.
    let instruction: String

    /// The task as Nas's task routes address it, `browser/<id>` or `terminal/<id>`.
    var route: String { task.replacingOccurrences(of: "task/", with: "", options: .anchored) }
}

/// A terminal tab's shell as Nas last saw it; absent until Nas has looked once since it started.
struct WebTerminal: Decodable, Sendable, Hashable {
    /// Whether the shell still runs.
    let alive: Bool
    /// Whether a command occupies the shell.
    let busy: Bool
    /// The shell's current directory.
    let cwd: String?
    /// The command that occupies the shell while `busy`; an older box does not send it.
    let command: String?
    /// On a helper's shell only: `working`, `idle` or `asking`.
    let helper: String?
}

/// One tab of a workspace: a web page, a file or a terminal. A `local` web tab is a pointer the phone or the Mac opens in its
/// own engine; a `box` web tab is a page running on the box (an agent's). File and terminal tabs are the box's: a file tab
/// points at a path, a terminal tab at a shell.
struct WebTab: Decodable, Sendable, Hashable, Identifiable {
    /// Where the page runs.
    enum Place: String, Decodable, Sendable, Hashable {
        case box, local
    }

    let id: String
    let workspaceId: String
    /// `web`, `file`, `terminal`, `new` or `composed`; a kind this app does not know is held as sent and not drawn.
    let kind: String
    /// The composed tab this tab is a pane of; nil for a tab with a row of its own. A pane has no seat: its workspace,
    /// folder and pin are its composed tab's and its `order` is its place in the layout's reading order.
    let composedIn: String?
    /// A composed tab's name, the one name a tab is given; nil for every other kind.
    let givenName: String?
    /// A composed tab's arrangement of its panes; nil for another kind, and for one Nas sent that could not be read.
    let layout: WebLayout?
    /// The arrangement a pinned composed tab returns to; nil when it has none, or it could not be read.
    let pinnedLayout: WebLayout?
    /// The folder it is in; nil at the top of its workspace. A tab in a folder is always pinned.
    var folderId: String?
    var order: Int
    var pinned: Bool
    let place: Place
    let state: String
    let loading: Bool
    var url: String?
    /// The address a pinned tab was pinned at; nil until Nas holds one (older Nas, or an unpinned tab).
    var pinnedUrl: String?
    var domain: String?
    var title: String?
    /// The relative path of the icon Nas holds, `/web/tabs/{id}/favicon?v=...`; nil until it holds one.
    let faviconUrl: String?
    var canBack: Bool
    var canForward: Bool
    /// `user`, or `agent:<id>`.
    let createdBy: String
    let lastUsedAt: Date?
    var lastOpenedAt: Date?
    /// When an unpinned tab goes: 36 h after it was last opened, an agent's tab an hour after its last use.
    let expiresAt: Date?
    let driving: WebDriving?
    /// A file tab's file or folder, as a `file:///` link or an absolute path.
    let path: String?
    /// Where a pinned file tab returns to.
    let pinnedPath: String?
    /// Where a pinned terminal tab's shell returns to.
    let pinnedCwd: String?
    /// A terminal tab's session, which Nas's terminal routes address.
    let terminalId: String?
    let terminal: WebTerminal?

    private enum CodingKeys: String, CodingKey {
        case id, kind, order, pinned, state, loading, url, pinnedUrl, domain, title, driving, path, pinnedPath, pinnedCwd, terminal
        case composedIn, layout, pinnedLayout
        case givenName = "name"
        case workspaceId, folderId, faviconUrl, canBack, canForward, createdBy, lastUsedAt, lastOpenedAt, expiresAt, terminalId
        case place = "where"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        workspaceId = try c.decode(String.self, forKey: .workspaceId)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "web"
        folderId = try c.decodeIfPresent(String.self, forKey: .folderId)
        order = try c.decode(Int.self, forKey: .order)
        pinned = try c.decode(Bool.self, forKey: .pinned)
        place = try c.decode(Place.self, forKey: .place)
        state = try c.decode(String.self, forKey: .state)
        loading = try c.decode(Bool.self, forKey: .loading)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        pinnedUrl = try c.decodeIfPresent(String.self, forKey: .pinnedUrl)
        domain = try c.decodeIfPresent(String.self, forKey: .domain)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        faviconUrl = try c.decodeIfPresent(String.self, forKey: .faviconUrl)
        canBack = try c.decode(Bool.self, forKey: .canBack)
        canForward = try c.decode(Bool.self, forKey: .canForward)
        createdBy = try c.decode(String.self, forKey: .createdBy)
        lastUsedAt = try c.decodeInstantIfPresent(forKey: .lastUsedAt)
        lastOpenedAt = try c.decodeInstantIfPresent(forKey: .lastOpenedAt)
        expiresAt = try c.decodeInstantIfPresent(forKey: .expiresAt)
        driving = try c.decodeIfPresent(WebDriving.self, forKey: .driving)
        path = try c.decodeIfPresent(String.self, forKey: .path)
        pinnedPath = try c.decodeIfPresent(String.self, forKey: .pinnedPath)
        pinnedCwd = try c.decodeIfPresent(String.self, forKey: .pinnedCwd)
        terminalId = try c.decodeIfPresent(String.self, forKey: .terminalId)
        terminal = try c.decodeIfPresent(WebTerminal.self, forKey: .terminal)
        composedIn = try c.decodeIfPresent(String.self, forKey: .composedIn)
        givenName = try c.decodeIfPresent(String.self, forKey: .givenName)
        // A layout that does not decode leaves its tab in the tree, shown as unreadable, rather than failing the read.
        layout = try? c.decodeIfPresent(WebLayout.self, forKey: .layout)
        pinnedLayout = try? c.decodeIfPresent(WebLayout.self, forKey: .pinnedLayout)
    }

    /// A tab id of the shape Nas takes from a device: `t-` and eight lowercase hex digits.
    static func mintId() -> String { "t-" + hex(4) }

    /// `bytes` random bytes as lowercase hex.
    static func hex(_ bytes: Int) -> String { (0..<bytes).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined() }

    /// A pointer the phone has made and shows before Nas has it: nothing loaded, under the id the phone minted, in `folder`
    /// when it names one.
    init(minted id: String, workspace: String, folder: String? = nil, order: Int, url: String, title: String?, pinned: Bool) {
        (self.id, workspaceId, kind, folderId, self.order, self.pinned, place, state, loading) = (id, workspace, "web", folder, order, pinned, .local, "frozen", false)
        (self.url, pinnedUrl, domain, self.title, faviconUrl) = (url, pinned ? url : nil, URL(string: url)?.host(), title, nil)
        (canBack, canForward, createdBy, lastUsedAt, lastOpenedAt, expiresAt, driving) = (false, false, "user", .now, nil, nil, nil)
        (path, pinnedPath, pinnedCwd, terminalId, terminal) = (nil, nil, nil, nil, nil)
        (composedIn, givenName, layout, pinnedLayout) = (nil, nil, nil, nil)
    }

    /// The address a pinned tab goes back to: its pin when Nas holds one, else the page it is on; nil for an unpinned tab.
    var pinAddress: String? { pinned ? (pinnedUrl.flatMap { $0.isEmpty ? nil : $0 } ?? url) : nil }

    /// Whether a pinned tab shows `address` (the page it is on now) somewhere other than its pin.
    func isAway(at address: String?) -> Bool {
        guard let pin = pinAddress, let address, !address.isEmpty, !Self.isBlankAddress(address) else { return false }
        return pinnedUrl?.isEmpty == false && address != pin
    }

    /// The owner's home on the box, which a terminal there shows as `~`.
    static let home = "/var/home/ankur"

    /// What a composed tab is called until it is renamed.
    static let composedName = "Composed Tab"

    /// What the tab is called, by what it shows and never by a name given to it: a page by its site without `www` ("Blank
    /// page" when it has none), a file tab by the file or folder it is at, a terminal by the command that runs in it, else
    /// by the last folder of where its shell is. A composed tab shows several things, so it alone carries a given name.
    var name: String {
        switch kind {
        case "file": return Self.plainPath(path).map { ($0 as NSString).lastPathComponent }.flatMap { $0.isEmpty ? nil : $0 } ?? "Files"
        case "terminal":
            if let terminal, terminal.busy, let command = terminal.command, !command.isEmpty { return command }
            guard let cwd = terminal?.cwd, !cwd.isEmpty else { return "Terminal" }
            return cwd == Self.home ? "~" : cwd == "/" ? "/" : (cwd as NSString).lastPathComponent
        case "new": return "New tab"
        case "composed": return givenName.flatMap { $0.isEmpty ? nil : $0 } ?? Self.composedName
        default:
            guard let host = url.flatMap({ URL(string: $0)?.host() }) ?? domain, !host.isEmpty else { return "Blank page" }
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
    }

    /// What stands under the name: a page's own title, the folder a file tab's place is in, where a terminal's shell is.
    var detail: String? {
        switch kind {
        case "file": return Self.plainPath(path).map { Self.tilde(($0 as NSString).deletingLastPathComponent) }
        case "terminal":
            if isGone { return "Ended" }
            guard let cwd = terminal?.cwd, cwd != Self.home, cwd != "/" else { return nil }
            // Under a command, where it runs; under a folder's name, the folder that one is in.
            return Self.tilde(terminal?.busy == true && terminal?.command?.isEmpty == false ? cwd : (cwd as NSString).deletingLastPathComponent)
        case "new", "composed": return nil
        default: return title.flatMap { $0.isEmpty || $0 == name ? nil : $0 }
        }
    }

    /// The words of a link to the tab that carries none of its own: a page's title, else the tab's name.
    var linkWords: String { isWeb ? title.flatMap { $0.isEmpty ? nil : $0 } ?? name : name }

    /// A file tab's `path` or bookmark as a plain absolute path: Nas gives and takes either a `file://` link or a path.
    static func plainPath(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        guard value.hasPrefix("file://") else { return value }
        return String(value.dropFirst(7)).removingPercentEncoding
    }

    /// `path` as a shell writes it: `~` for the owner's home.
    static func tilde(_ path: String) -> String {
        path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// Whether a pinned file or terminal tab has left the place it was pinned at.
    var hasLeftPin: Bool {
        guard pinned else { return false }
        if isFile, let pin = Self.plainPath(pinnedPath), let now = Self.plainPath(path) { return pin != now }
        if isTerminal, let pin = pinnedCwd, let now = terminal?.cwd { return pin != now }
        return false
    }

    /// Whether `address` is no page: absent, empty or about:blank.
    static func isBlankAddress(_ address: String?) -> Bool { address == nil || address == "" || address == "about:blank" }

    /// Whether this is a blank tab: an own tab that has no page yet, which shows the blank-tab page rather than a site.
    var isBlank: Bool { Self.isBlankAddress(url) }

    var isWeb: Bool { kind == "web" }
    var isFile: Bool { kind == "file" }
    var isTerminal: Bool { kind == "terminal" }
    /// A tab that shows nothing yet, waiting to become a page, a file or a terminal.
    var isNew: Bool { kind == "new" }
    /// One row that holds two to four tabs, its panes.
    var isComposed: Bool { kind == "composed" }
    /// A tab inside a composed tab, which has no row of its own.
    var isPane: Bool { composedIn != nil }

    /// Whether the phone draws this tab: a kind it knows. Nas may add kinds; a client leaves those out.
    var isShown: Bool { isWeb || isFile || isTerminal || isNew || isComposed }

    /// Whether the tab stands as a row of its own: one the phone draws that is not a pane of a composed tab.
    var isRow: Bool { isShown && !isPane }

    /// Whether a terminal tab's shell has ended.
    var isGone: Bool { state == "gone" }
}

/// One row at the top of a workspace's pinned tabs: a tab, or a folder with the tabs in it.
enum WebEntry: Hashable, Identifiable, Sendable {
    case tab(WebTab)
    case folder(WebFolder, [WebTab])

    var id: String {
        switch self {
        case .tab(let tab): tab.id
        case .folder(let folder, _): folder.id
        }
    }

    /// Its place in the one order pinned root tabs and folders share.
    var order: Int {
        switch self {
        case .tab(let tab): tab.order
        case .folder(let folder, _): folder.order
        }
    }

    /// The tabs it stands for, in order.
    var tabs: [WebTab] {
        switch self {
        case .tab(let tab): [tab]
        case .folder(_, let tabs): tabs
        }
    }
}

/// GET /web/tree?v=4: every workspace, folder and tab, with the revision a client compares to know it is behind. Nas's
/// `favorites` list and per-tab `favorite` flag are not decoded (favorites are gone from the product).
///
/// A workspace has two tiers. The pinned tier is its pinned root tabs and its folders in one order (`pinnedEntries`); a
/// folder's tabs are all pinned and ordered among themselves. The temporary tier is the unpinned root tabs (`temporary`).
struct WebTree: Decodable, Sendable, Hashable {
    let rev: Int
    let workspaces: [WebWorkspace]
    let folders: [WebFolder]
    let tabs: [WebTab]

    /// The owner's own spaces, in Nas's order.
    var spaces: [WebWorkspace] { workspaces.filter { !$0.isAgent } }

    /// The agents' workspaces that hold a tab now.
    var agentSpaces: [WebWorkspace] { workspaces.filter { $0.isAgent && $0.live == true } }

    /// The tabs of folder `id`, in order.
    func tabs(inFolder id: String) -> [WebTab] {
        tabs.filter { $0.isRow && $0.folderId == id }.sorted { $0.order < $1.order }
    }

    /// The pinned tier of a workspace: its pinned root tabs and its folders, merged by their one order.
    func pinnedEntries(in workspace: String) -> [WebEntry] {
        let roots = tabs.filter { $0.isRow && $0.workspaceId == workspace && $0.folderId == nil && $0.pinned }.map(WebEntry.tab)
        let groups = folders.filter { $0.workspaceId == workspace }.map { WebEntry.folder($0, tabs(inFolder: $0.id)) }
        return (roots + groups).sorted { $0.order < $1.order }
    }

    /// The temporary tier of a workspace: its unpinned root tabs, in order.
    func temporary(in workspace: String) -> [WebTab] {
        tabs.filter { $0.isRow && $0.workspaceId == workspace && $0.folderId == nil && !$0.pinned }.sorted { $0.order < $1.order }
    }

    /// Every row `area` shows, of every kind, in the order it lists them: a workspace's pinned tier (a folder's tabs where
    /// the folder stands) then its temporary tabs; the agents' tabs by their workspace's order. A composed tab is one row,
    /// counted once; its panes are not rows (``opens(in:)`` has them).
    func shown(in area: WebArea) -> [WebTab] {
        switch area {
        case .workspace(let id): pinnedEntries(in: id).flatMap(\.tabs) + temporary(in: id)
        case .agents: agentSpaces.flatMap { temporary(in: $0.id) }
        }
    }

    /// Every tab `area` can put on show, in the list's order: each row, with a composed tab's panes in reading order in
    /// its place (a composed tab shows nothing itself, and one that cannot be read opens nothing).
    func opens(in area: WebArea) -> [WebTab] {
        shown(in: area).flatMap { tab in tab.isComposed ? composed(tab)?.panes ?? [] : [tab] }
    }

    /// What a blank tab in `workspace` offers: the workspace's pinned tabs, then the ones opened most recently, `limit` at most,
    /// leaving out blank tabs and the tab `excluding` itself. The same content on every platform; each draws it its own way.
    func blankPage(in workspace: String, excluding tab: String, recent limit: Int = 6) -> WebBlankPage {
        let pages = tabs.filter { $0.isWeb && $0.workspaceId == workspace && $0.id != tab && !$0.isBlank }
        let recent = pages.filter { !$0.pinned }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
        let pinned = pinnedEntries(in: workspace).flatMap(\.tabs).filter { tab in pages.contains { $0.id == tab.id } }
        return WebBlankPage(pinned: pinned, recent: Array(recent.prefix(limit)))
    }

    /// The pages `area` holds in the order its strip is swiped: the web tabs of `shown(in:)` and the tabs that show nothing
    /// yet. Files and terminals open in their own viewers and are not pages of the strip.
    func strip(of area: WebArea) -> [WebTab] { shown(in: area).filter { $0.isWeb || $0.isNew } }

    /// The tab `step` places from tab `id` in `area`'s strip (1 is the next, -1 the one before); nil at either end, where the
    /// strip stops rather than wraps.
    func neighbour(of id: String, step: Int, in area: WebArea) -> WebTab? {
        let strip = strip(of: area)
        guard let at = strip.firstIndex(where: { $0.id == id }), strip.indices.contains(at + step) else { return nil }
        return strip[at + step]
    }

    /// The tab to show once tab `id` is deleted: the next in the strip, else the one before, else nil (the list shows).
    func successor(closing id: String, in area: WebArea) -> WebTab? {
        neighbour(of: id, step: 1, in: area) ?? neighbour(of: id, step: -1, in: area)
    }
}

/// What the workspace popover shows: one of the owner's workspaces, or the agents' live tabs (system-owned, never pinned or moved).
enum WebArea: Hashable, Sendable, Identifiable {
    case workspace(String)
    case agents

    var id: String {
        switch self {
        case .workspace(let id): id
        case .agents: "agents"
        }
    }
}

/// An empty JSON body, for a POST that carries nothing.
struct WebNoBody: Encodable, Sendable {}

/// Body of PATCH /web/tabs/:id/local: what the page on this device shows; absent fields stay as they were.
struct WebLocalReport: Codable, Sendable, Equatable {
    var url: String?
    var title: String?
    var canBack: Bool?
    var canForward: Bool?
    var loading: Bool?
}

/// Body of POST /web/workspaces/:id/tabs for a pointer.
struct WebTabCreate: Encodable, Sendable {
    /// The id the phone minted: Nas makes the tab under it (201), answers 200 for the same id again, and 409 `tab_id_conflict` for
    /// another workspace's. Nil lets Nas mint one.
    var id: String?
    let where_: String
    let url: String
    /// Makes the tab pinned, its pin the address.
    var pinned: Bool?
    /// The folder it is made in, where Nas makes it pinned.
    var folderId: String?
    /// Seeds the title, for a tab that comes back after an undo.
    var title: String?
    /// The tab it lands after in its partition; `""` is first. Nil lands it last.
    var after: String?

    private enum CodingKeys: String, CodingKey {
        case id, url, title, after, pinned, folderId
        case where_ = "where"
    }
}

/// What ends a tab. A tab is Loaded or Unloaded: a page loaded on this phone, or a terminal whose shell runs, is unloaded
/// (the tab stays where it was left, a pinned one too; a terminal's shell ends); an unloaded tab is deleted. Deleting a
/// loaded tab takes an unload first.
enum WebTabEnd: Equatable, Sendable {
    case unload, delete

    /// The end that applies to a tab that is `loaded` or not.
    init(loaded: Bool) { self = loaded ? .unload : .delete }

    /// The word on its menu line.
    var title: String { self == .unload ? "Unload" : "Delete" }

    /// The SF Symbol on its menu line.
    var symbol: String { self == .unload ? "minus.circle" : "trash" }
}

/// A tab just deleted, kept so a shake can make it again in its workspace.
struct WebDeletion: Equatable, Sendable, Identifiable {
    let id = UUID()
    let tabId: String
    let workspaceId: String
    let url: String
    let title: String
    let pinned: Bool
    /// The folder it was in.
    let folder: String?
    /// The tab or folder it followed among its siblings (`""` when it was first), so it comes back to its place.
    let after: String?
}

/// Body of PATCH /web/tabs/:id; absent fields stay as they were.
struct WebTabPatch: Codable, Sendable, Equatable {
    var pinned: Bool?
    /// The bookmark of a pinned tab; changes nothing else and loads nothing.
    var pinnedUrl: String?
    /// The bookmark of a pinned file tab, and of a pinned terminal tab.
    var pinnedPath: String?
    var pinnedCwd: String?
    /// A composed tab's name, the one thing the phone writes of it besides its return home.
    var name: String?
    /// The folder the tab moves into; `""` is the top of its workspace.
    var folderId: String?
    /// The workspace a page moves to.
    var workspaceId: String?
    /// Where a file tab is now; sent with `device`, it changes no revision.
    var path: String?
    /// The device that writes `path`.
    var device: String?
    /// Sent alone and true: a pinned file or terminal tab returns to its pin.
    var home: Bool?
    /// The sibling it lands after in the list it is in or moves to; `""` is first.
    var after: String?
}

/// Body of POST /web/workspaces/:id/tabs for a tab the box owns: a file tab at `path`, a terminal whose shell starts in
/// `cwd` (the home when nil), or a tab that shows nothing yet.
struct WebBoxTabCreate: Encodable, Sendable {
    /// `file`, `terminal` or `new`.
    let kind: String
    var path: String?
    var cwd: String?
    var pinned: Bool?
    var folderId: String?
    /// The tab it lands after; `""` is first, nil last.
    var after: String?
}

/// Body of POST /web/tabs/:id/become: what one of the owner's tabs turns into, in place. The phone asks it only of a
/// tab that shows nothing yet; the box takes it for a page, a file tab or an idle terminal as well.
struct WebBecome: Encodable, Sendable {
    /// `web`, `file` or `terminal`.
    let kind: String
    var url: String?
    /// `local` for a page on this device.
    var where_: String?
    var path: String?

    private enum CodingKeys: String, CodingKey {
        case kind, url, path
        case where_ = "where"
    }
}

/// Body of POST /web/workspaces/:id/folders and PATCH /web/folders/:id: a name.
struct WebFolderName: Encodable, Sendable {
    let name: String
}

/// Body of PATCH /web/folders/:id that moves the folder: the pinned tab or folder it lands after, `""` for first.
struct WebFolderPlace: Encodable, Sendable {
    let after: String
}

/// Body of POST /web/workspaces and PATCH /web/workspaces/:id: a name.
struct WebWorkspaceName: Encodable, Sendable {
    let name: String
}

/// The answer to POST /web/workspaces.
struct WebWorkspaceMade: Decodable, Sendable {
    let workspace: WebWorkspace
}

/// The answer to PATCH /web/tabs/:id: the tab as it stands.
struct WebTabPatched: Decodable, Sendable {
    let tab: WebTab
}

/// One pointer or keyboard event for a tab on the box: pointer positions are fractions of the page (0 to 1).
struct WebInputEvent: Encodable, Sendable, Equatable {
    /// `down`, `up`, `wheel`, `key_down`, `key_up` or `text`.
    let t: String
    let seq: Int
    /// The sender's clock in milliseconds.
    let ts: Double
    var x: Double?
    var y: Double?
    var button: String?
    var buttons: Int?
    var clickCount: Int?
    var deltaY: Double?
    var key: String?
    var code: String?
    var keyCode: Int?
    var text: String?
}

/// Body of POST /web/tabs/:id/input.
struct WebInputRequest: Encodable, Sendable {
    let events: [WebInputEvent]
}

/// The answer to POST /web/tabs/:id/input: the highest sequence number applied.
struct WebInputAck: Decodable, Sendable {
    let ackSeq: Int
}

/// The quick links on a blank tab: the workspace's pinned tabs and its recently opened ones. Both empty is a state of its own,
/// which asks gently for a pin.
struct WebBlankPage: Equatable, Sendable {
    let pinned: [WebTab]
    let recent: [WebTab]

    /// Whether there is nothing to link to yet.
    var isEmpty: Bool { pinned.isEmpty && recent.isEmpty }
}

/// A calm line at the foot of the browser popover: an outcome said in place, with the one thing that can be done about it.
struct WebNotice: Equatable, Identifiable, Sendable {
    /// What its button does.
    enum Action: Equatable, Sendable {
        /// Sends again what gave up.
        case retry
    }

    let id = UUID()
    let message: String
    let action: Action?

    /// The button's word.
    var actionTitle: String? { action == nil ? nil : "Retry" }
}
