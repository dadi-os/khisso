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
    let favorite: Bool
    let place: Place
    let state: String
    let loading: Bool
    let url: String?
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
        case id, order, pinned, favorite, state, loading, url, domain, title, driving
        case workspaceId, faviconUrl, canBack, canForward, createdBy, lastUsedAt, lastOpenedAt, expiresAt
        case place = "where"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        workspaceId = try c.decode(String.self, forKey: .workspaceId)
        order = try c.decode(Int.self, forKey: .order)
        pinned = try c.decode(Bool.self, forKey: .pinned)
        favorite = try c.decode(Bool.self, forKey: .favorite)
        place = try c.decode(Place.self, forKey: .place)
        state = try c.decode(String.self, forKey: .state)
        loading = try c.decode(Bool.self, forKey: .loading)
        url = try c.decodeIfPresent(String.self, forKey: .url)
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

    /// What a row calls it: the title, else the host, else the address.
    var heading: String {
        [title, domain, url].lazy.compactMap { $0 }.first { !$0.isEmpty } ?? "New tab"
    }
}

/// GET /web/tree: every workspace and tab, with the favorites in display order and the revision a client compares to know
/// it is behind.
struct WebTree: Decodable, Sendable, Hashable {
    let rev: Int
    let workspaces: [WebWorkspace]
    /// Favorite tab ids in display order across every workspace.
    let favorites: [String]
    let tabs: [WebTab]

    /// Ankur's own spaces, in Nas's order.
    var spaces: [WebWorkspace] { workspaces.filter { !$0.isAgent } }

    /// The agents' workspaces that hold a tab now.
    var agentSpaces: [WebWorkspace] { workspaces.filter { $0.isAgent && $0.live == true } }

    /// The favorite tabs, in display order.
    var favoriteTabs: [WebTab] {
        let byId = Dictionary(tabs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return favorites.compactMap { byId[$0] }
    }

    /// The tabs of a workspace that are pinned (favorites are among them), in order.
    func pinned(in workspace: String) -> [WebTab] {
        tabs.filter { $0.workspaceId == workspace && $0.pinned && !$0.favorite }.sorted { $0.order < $1.order }
    }

    /// The tabs of a workspace that are neither pinned nor favorite, in order.
    func open(in workspace: String) -> [WebTab] {
        tabs.filter { $0.workspaceId == workspace && !$0.pinned }.sorted { $0.order < $1.order }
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

    private enum CodingKeys: String, CodingKey {
        case url
        case where_ = "where"
    }
}

/// Body of PATCH /web/tabs/:id; absent fields stay as they were.
struct WebTabPatch: Encodable, Sendable {
    var pinned: Bool?
    var favorite: Bool?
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
