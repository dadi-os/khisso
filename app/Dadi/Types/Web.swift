import Foundation

/// Who owns a workspace: an agent's workspace is system-owned (Nas makes and removes it); a user workspace has no owner.
struct WebOwner: Decodable, Sendable, Hashable {
    let kind: String
    let agentId: String?
}

/// One workspace of Nas's browser tree (a space): a profile that holds tabs. A user workspace is Ankur's; an agent workspace
/// is system-owned and listed only while `live`.
struct WebWorkspace: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let order: Int
    /// An emoji or a symbol name; nil when unset.
    let icon: String?
    /// One of red, orange, yellow, green, teal, blue, purple, pink, gray; nil when unset.
    let color: String?
    let owner: WebOwner?
    /// Present on agent workspaces only: whether the workspace holds at least one tab.
    let live: Bool?

    /// Whether an agent owns it.
    var isAgent: Bool { owner != nil }
}

/// What a helper working on a tab is doing, from `Tab.driving`.
struct WebDriving: Decodable, Sendable, Hashable {
    /// The run's address, `task/browser/<run id>`.
    let task: String
    let since: Date
    /// The steer the helper was given, cut to 500 characters.
    let instruction: String

    /// The run id, the part of `task` after `task/browser/`, which the interrupt route addresses.
    var run: String { task.replacingOccurrences(of: "task/browser/", with: "", options: .anchored) }
}

/// One tab of Nas's browser tree. A `local` tab is a pointer the phone or the Mac opens in its own engine; a `box` tab is a
/// page running on the box (an agent's).
struct WebTab: Decodable, Sendable, Hashable, Identifiable {
    /// Where the page runs.
    enum Place: String, Decodable, Sendable, Hashable {
        case box, local
    }

    let id: String
    let workspaceId: String
    let order: Int
    let pinned: Bool
    let place: Place
    let state: String
    let loading: Bool
    let url: String?
    /// The address a pinned tab was pinned at; nil until Nas holds one (older Nas, or an unpinned tab).
    let pinnedUrl: String?
    let domain: String?
    let title: String?
    /// The relative path of the icon Nas holds, `/web/tabs/{id}/favicon?v=...`; nil until it holds one.
    let faviconUrl: String?
    let canBack: Bool
    let canForward: Bool
    /// `user`, or `agent:<id>`.
    let createdBy: String
    let lastUsedAt: Date?
    let lastOpenedAt: Date?
    /// When an unpinned tab goes: 36 h after it was last opened, an agent's tab an hour after its last use.
    let expiresAt: Date?
    let driving: WebDriving?

    private enum CodingKeys: String, CodingKey {
        case id, order, pinned, state, loading, url, pinnedUrl, domain, title, driving
        case workspaceId, faviconUrl, canBack, canForward, createdBy, lastUsedAt, lastOpenedAt, expiresAt
        case place = "where"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        workspaceId = try c.decode(String.self, forKey: .workspaceId)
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
    }

    /// Where the page opens when lit: a pinned tab's pinned address when Nas holds one, else its current address.
    var startAddress: String? { pinned ? (pinnedUrl ?? url) : url }

    /// What a row calls it: the title, else the host, else the address.
    var heading: String {
        if place == .local && isBlank { return "a blank tab" }
        return [title, domain, url].lazy.compactMap { $0 }.first { !$0.isEmpty } ?? "New tab"
    }

    /// Whether `address` is no page: absent, empty or about:blank.
    static func isBlankAddress(_ address: String?) -> Bool { address == nil || address == "" || address == "about:blank" }

    /// Whether this is a blank tab: an own tab that has no page yet, which shows the blank-tab page rather than a site.
    var isBlank: Bool { Self.isBlankAddress(url) }
}

/// GET /web/tree: every workspace and tab, with the revision a client compares to know it is behind. Nas's `favorites` list and
/// per-tab `favorite` flag are not decoded (favorites are gone from the product); the decoder ignores them, present or absent.
struct WebTree: Decodable, Sendable, Hashable {
    let rev: Int
    let workspaces: [WebWorkspace]
    let tabs: [WebTab]

    /// Ankur's own spaces, in Nas's order.
    var spaces: [WebWorkspace] { workspaces.filter { !$0.isAgent } }

    /// The agents' workspaces that hold a tab now.
    var agentSpaces: [WebWorkspace] { workspaces.filter { $0.isAgent && $0.live == true } }

    /// The tabs of a workspace that are pinned, in order.
    func pinned(in workspace: String) -> [WebTab] {
        tabs.filter { $0.workspaceId == workspace && $0.pinned }.sorted { $0.order < $1.order }
    }

    /// The tabs of a workspace that are not pinned, in order.
    func unpinned(in workspace: String) -> [WebTab] {
        tabs.filter { $0.workspaceId == workspace && !$0.pinned }.sorted { $0.order < $1.order }
    }

    /// What a blank tab in `workspace` offers: the workspace's pinned tabs, then the ones opened most recently, `limit` at most,
    /// leaving out blank tabs and the tab `excluding` itself. The same content on every platform; each draws it its own way.
    func blankPage(in workspace: String, excluding tab: String, recent limit: Int = 6) -> WebBlankPage {
        let pages = tabs.filter { $0.workspaceId == workspace && $0.id != tab && !$0.isBlank }
        let recent = pages.filter { !$0.pinned }
            .sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
        return WebBlankPage(pinned: pages.filter(\.pinned).sorted { $0.order < $1.order }, recent: Array(recent.prefix(limit)))
    }

    /// The tabs `area` holds in the order its strip is swiped: a workspace's pinned tabs then its unpinned ones; the agents'
    /// live tabs by their workspace's order.
    func strip(of area: WebArea) -> [WebTab] {
        switch area {
        case .workspace(let id): pinned(in: id) + unpinned(in: id)
        case .agents: agentSpaces.flatMap { unpinned(in: $0.id) }
        }
    }

    /// The tab `step` places from tab `id` in `area`'s strip (1 is the next, -1 the one before); nil at either end, where the
    /// strip stops rather than wraps.
    func neighbour(of id: String, step: Int, in area: WebArea) -> WebTab? {
        let strip = strip(of: area)
        guard let at = strip.firstIndex(where: { $0.id == id }), strip.indices.contains(at + step) else { return nil }
        return strip[at + step]
    }

    /// The tab to show once tab `id` is closed: the next in the strip, else the one before, else nil (the list shows).
    func successor(closing id: String, in area: WebArea) -> WebTab? {
        neighbour(of: id, step: 1, in: area) ?? neighbour(of: id, step: -1, in: area)
    }
}

/// What the browser popover shows: one of Ankur's workspaces, or the agents' live tabs (system-owned, never pinned or moved).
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
struct WebLocalReport: Encodable, Sendable, Equatable {
    var url: String?
    var title: String?
    var canBack: Bool?
    var canForward: Bool?
    var loading: Bool?
}

/// Body of POST /web/workspaces/:id/tabs for a pointer.
struct WebTabCreate: Encodable, Sendable {
    let where_: String
    let url: String
    /// Seeds the title, for a tab that comes back after an undo.
    var title: String?
    /// The tab it lands after in its partition; `""` is first. Nil lands it last.
    var after: String?

    private enum CodingKeys: String, CodingKey {
        case url, title, after
        case where_ = "where"
    }
}

/// What ends a tab: a page that is loaded on this phone is closed (unloaded, the tab stays as a pointer, a pinned one returning
/// to its pinned address); a pointer that is not loaded is deleted. Deleting a loaded tab takes a close first.
enum WebTabEnd: Equatable, Sendable {
    case close, delete

    /// The end that applies to a tab whose page is `loaded` or not.
    init(loaded: Bool) { self = loaded ? .close : .delete }

    /// The word on its menu line.
    var title: String { self == .close ? "Close" : "Delete" }

    /// The SF Symbol on its menu line.
    var symbol: String { self == .close ? "minus.circle" : "trash" }
}

/// A tab just deleted, kept for a few seconds so Undo can make it again in its workspace.
struct WebDeletion: Equatable, Sendable, Identifiable {
    let id = UUID()
    let workspaceId: String
    let url: String
    let title: String
    let pinned: Bool
}

/// Body of PATCH /web/tabs/:id; absent fields stay as they were.
struct WebTabPatch: Encodable, Sendable {
    var pinned: Bool?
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
