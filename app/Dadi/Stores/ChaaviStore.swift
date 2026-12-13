import Foundation

/// The vault as the Chaavi page and its drawer share it: every item and
/// folder, the folder being browsed, the kind the list is narrowed to, and
/// the Face ID lock that guards every secret. Writes reload the vault, so
/// what shows is always Chaavi's.
@MainActor
@Observable
final class ChaaviStore {
    /// What the list is narrowed to: everything, the favorites, or one of Chaavi's item types.
    enum Kind: Hashable {
        case all
        case favorites
        case type(String)

        /// The kind as the bar and the menu name it: "All items", "Favorites", "Bank accounts".
        var title: String {
            switch self {
            case .all: "All items"
            case .favorites: "Favorites"
            case .type(let type): ChaaviItem.kindPlural(type)
            }
        }

        /// Whether `item` is of this kind.
        func holds(_ item: ChaaviItem) -> Bool {
            switch self {
            case .all: true
            case .favorites: item.favorite
            case .type(let type): item.type == type
            }
        }

        /// The kind as stored between launches.
        var stored: String {
            switch self {
            case .all: "all"
            case .favorites: "favorites"
            case .type(let type): "type:\(type)"
            }
        }

        /// The kind `stored` names; everything when it names none.
        init(stored: String?) {
            switch stored {
            case "favorites": self = .favorites
            case .some(let value) where value.hasPrefix("type:") && ChaaviItem.types.contains(String(value.dropFirst(5))): self = .type(String(value.dropFirst(5)))
            default: self = .all
            }
        }
    }

    /// How the list is ordered: by name (favorites first), by most recent use, or by longest unused first.
    enum Order: String, CaseIterable {
        case name, recent, idle

        /// The order as the menu names it.
        var title: String {
            switch self {
            case .name: "Name"
            case .recent: "Recently used"
            case .idle: "Longest unused"
            }
        }

        /// The SF Symbol the menu shows beside it.
        var symbol: String {
            switch self {
            case .name: "textformat"
            case .recent: "clock"
            case .idle: "moon.zzz"
            }
        }

        /// `items` in this order. Recent puts never-used last; idle puts them first, as the likeliest to clear out; ties and
        /// the name order keep favorites first, then the name.
        func sorted(_ items: [ChaaviItem]) -> [ChaaviItem] {
            let byName = { (a: ChaaviItem, b: ChaaviItem) in (a.favorite ? 0 : 1, a.name.lowercased()) < (b.favorite ? 0 : 1, b.name.lowercased()) }
            guard self != .name else { return items.sorted(by: byName) }
            return items.sorted { a, b in
                switch (a.lastUsed?.at, b.lastUsed?.at) {
                case (nil, nil): return byName(a, b)
                case (nil, _): return self == .idle
                case (_, nil): return self == .recent
                case (let x?, let y?): return x == y ? byName(a, b) : (self == .recent ? x > y : x < y)
                }
            }
        }
    }

    private let chaavi: ChaaviClient
    /// The AutoFill identities kept in step with the vault; nil keeps none (the harness and tests).
    private let identities: CredentialIdentities?
    let vault: VaultLock
    /// Where the open folder and the kind are kept between launches; nil keeps nothing (the harness and tests).
    private let remember: UserDefaults?

    /// Moves each time Chaavi announces a change and each time its stream (re)connects.
    private(set) var changes = 0
    private(set) var items: [ChaaviItem] = []
    private(set) var folders: [ChaaviFolder] = []
    private(set) var loaded = false
    var error: String?
    /// The folder being browsed; nil at the top.
    var scope: String? { didSet { remember?.set(scope, forKey: Self.scopeKey) } }
    var kind = Kind.all { didSet { remember?.set(kind.stored, forKey: Self.kindKey) } }
    /// How the list is ordered.
    var order = Order.name { didSet { remember?.set(order.rawValue, forKey: Self.orderKey) } }

    private static let scopeKey = "chaavi.scope"
    private static let kindKey = "chaavi.kind"
    private static let orderKey = "chaavi.order"

    /// A store over `chaavi`; with `remember` it reopens the folder and kind the page was last left on; with `identities` it
    /// keeps the system's AutoFill identities in step with the vault while it follows Chaavi.
    init(chaavi: ChaaviClient, remember: UserDefaults? = nil, vault: VaultLock = VaultLock(), identities: CredentialIdentities? = nil) {
        self.chaavi = chaavi
        self.identities = identities
        self.vault = vault
        self.remember = remember
        scope = remember?.string(forKey: Self.scopeKey)
        kind = Kind(stored: remember?.string(forKey: Self.kindKey))
        order = remember?.string(forKey: Self.orderKey).flatMap(Order.init(rawValue:)) ?? .name
    }

    /// Reads every item and folder.
    func load() async {
        do {
            async let nextItems = chaavi.items()
            async let nextFolders = chaavi.folders()
            (items, folders) = try await (nextItems, nextFolders)
            error = nil
            if let scope, !folders.contains(where: { FolderTree.isWithin($0.name, scope) }) { self.scope = nil }
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }

    /// How many items are of `kind`.
    func count(_ kind: Kind) -> Int {
        items.filter(kind.holds).count
    }

    /// The item types the vault holds, in the order Chaavi's folder pane lists them.
    var typesHeld: [String] {
        ChaaviItem.types.filter { type in items.contains { $0.type == type } }
    }

    /// Saves a new item and reads the vault again.
    func create(_ item: ChaaviNewItem) async throws {
        _ = try await chaavi.create(item)
        await load()
    }

    /// Stars or unstars `item` and reads the vault again.
    func setFavorite(_ favorite: Bool, _ item: ChaaviItem) async throws {
        _ = try await chaavi.setFavorite(favorite, of: item.id)
        await load()
    }

    /// Stars or unstars `item` as Ankur asks, recorded in `undo` so a shake takes it back; a failure either way is said as
    /// the store's `error`.
    func star(_ favorite: Bool, _ item: ChaaviItem, undo: UndoLedger) {
        undo.record(key: "chaavi-star-\(item.id)", name: favorite ? "Add to Favorites" : "Remove from Favorites") { [weak self] in
            self?.saveStar(!favorite, item)
        } redo: { [weak self] in
            self?.saveStar(favorite, item)
        }
        saveStar(favorite, item)
    }

    private func saveStar(_ favorite: Bool, _ item: ChaaviItem) {
        Task {
            do { try await setFavorite(favorite, item) } catch { self.error = error.localizedDescription }
        }
    }

    /// Deletes `item` and reads the vault again.
    func delete(_ item: ChaaviItem) async throws {
        try await chaavi.delete(item.id)
        await load()
    }

    /// Follows Chaavi's event stream until cancelled, replacing the AutoFill identities when it connects and on each change,
    /// whether or not the Chaavi page is open. A recorded use only reads the items again, for their last use: it changes
    /// nothing AutoFill holds, and the sync's own passkey reads would otherwise announce themselves as uses without end.
    func follow() async {
        await ReconnectingStream(name: "Chaavi", open: chaavi.events).run(
            connected: {
                changes += 1
                await syncIdentities()
            },
            received: { event in
                switch event {
                case .changed:
                    changes += 1
                    await syncIdentities()
                case .used:
                    await load()
                }
            }
        )
    }

    /// Replaces the AutoFill identities with what the vault holds now.
    private func syncIdentities() async {
        await identities?.sync()
    }

    /// The secret `field` of an item, which the caller has unlocked the vault for.
    func reveal(_ field: String, of itemId: String) async throws -> String { try await chaavi.reveal(field, of: itemId) }

    /// The value of `field` of `item` for the clipboard: a secret asks for Face ID first (once in five minutes), a plain field
    /// does not.
    func value(of field: ChaaviCopyField, in item: ChaaviItem) async throws -> String {
        switch field.source {
        case .text(let value):
            return value
        case .reveal(let name):
            try await vault.unlock()
            return try await chaavi.reveal(name, of: item.id)
        case .code:
            try await vault.unlock()
            return try await chaavi.totp(of: item.id).code
        }
    }

    /// An item's current one-time code.
    func totp(of itemId: String) async throws -> ChaaviTotp { try await chaavi.totp(of: itemId) }

    /// A random password.
    func generate(length: Int, symbols: Bool) async throws -> String { try await chaavi.generate(length: length, symbols: symbols) }
}
