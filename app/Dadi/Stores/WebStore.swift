import Foundation

/// The browser's tree as the Browser page shares it: Ankur's spaces with their favorite, pinned and open tabs, and the agents'
/// live workspaces. Nas announces changes on its event stream; each announcement, coalesced to one read every few seconds,
/// reads the tree again, so a tab another device opened or a helper navigated shows without a refresh.
@MainActor
@Observable
final class WebStore {
    /// The least time between two reads the event stream triggers.
    static let coalesce: Duration = .seconds(2)

    private let nas: NasClient
    private let defaults: UserDefaults
    private var icons: [String: Data] = [:]
    private var missingIcons: Set<String> = []
    private var pending: Task<Void, Never>?

    /// The tree as last read; nil until the first read answers.
    private(set) var tree: WebTree?
    /// Why the last read failed; nil while it succeeds.
    private(set) var problem: String?
    /// The HTTP status of the failed read, when the box answered with one.
    private(set) var problemStatus: Int?
    /// When the shown tree was read.
    private(set) var lastRead: Date?
    /// The workspace the page shows, remembered on this device; nil picks the first of Ankur's spaces.
    private(set) var selectedSpace: String?

    /// - Parameter nas: the client; `defaults` keeps the chosen space.
    init(nas: NasClient, defaults: UserDefaults = .standard) {
        self.nas = nas
        self.defaults = defaults
        selectedSpace = defaults.string(forKey: Self.spaceKey)
    }

    private static let spaceKey = "web.space"

    /// True once a read has answered.
    var loaded: Bool { tree != nil }

    /// The workspace the page shows: the chosen one while it is still in the tree, else Ankur's first space.
    var space: WebWorkspace? {
        guard let tree else { return nil }
        let all = tree.spaces + tree.agentSpaces
        return all.first { $0.id == selectedSpace } ?? tree.spaces.first
    }

    /// Shows `workspace` and remembers it on this device.
    func choose(_ workspace: WebWorkspace) {
        selectedSpace = workspace.id
        defaults.set(workspace.id, forKey: Self.spaceKey)
    }

    /// Reads the tree; a failed read keeps the last one and says why.
    func load() async {
        do {
            tree = try await nas.webTree()
            problem = nil
            problemStatus = nil
            lastRead = .now
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
            problemStatus = (error as? ServiceError)?.status
        }
    }

    /// Follows Nas's change stream until cancelled.
    func follow() async {
        await ReconnectingStream(name: "Nas web", open: nas.changes).run(connected: { await load() }, received: { _ in readSoon() })
    }

    /// Reads the tree once `coalesce` has passed, however many announcements arrive meanwhile.
    private func readSoon() {
        guard pending == nil else { return }
        pending = Task {
            try? await Task.sleep(for: Self.coalesce)
            await load()
            pending = nil
        }
    }

    /// The icon Nas holds for `tab`, from the device's memory once read; nil while it has none, and for an icon that cannot be read.
    func icon(of tab: WebTab) async -> Data? {
        guard let path = tab.faviconUrl, !missingIcons.contains(path) else { return nil }
        if let held = icons[path] { return held }
        do {
            let data = try await nas.favicon(path: path)
            icons[path] = data
            return data
        } catch {
            if (error as? ServiceError)?.status == 404 { missingIcons.insert(path) }
            return nil
        }
    }
}
