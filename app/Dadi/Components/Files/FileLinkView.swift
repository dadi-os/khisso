import SwiftUI

extension View {
    /// Makes the `file://` links below open in a `FileViewer` sheet, the `tab://` links in the browser's popover at that tab, and the `agent://` links on that agent's page.
    func fileLinks() -> some View {
        modifier(FileLinks())
    }
}

extension EnvironmentValues {
    /// Tells the link handler the words of the link about to be opened, so a fault can name what the link named.
    @Entry var linkWords: (@MainActor (String) -> Void)? = nil
    /// The hold menu of the link at an address, for the message that holds the link. The link handler provides it.
    @Entry var linkMenu: (@MainActor (String) -> [[HoldItem]])? = nil
    /// Draws the browser's popover at the tab a `tab://` link named. The app's shell provides it, since the popover is the
    /// browser's own view.
    @Entry var tabPopover: (@MainActor (WebStore, TabTarget) -> AnyView)? = nil
}

private struct FileLinks: ViewModifier {
    @Environment(\.tabPopover) private var tabPopover
    @Environment(\.openAgent) private var openAgent
    @State private var opened: FileLink?
    @State private var tab: TabTarget?
    /// Why the last tapped link opened nothing, shown until it is swiped away.
    @State private var fault: LinkFault?
    /// The words of the link last pressed.
    @State private var words = ""
    @Environment(WebStore.self) private var web: WebStore?
    @Environment(AgentsStore.self) private var agents: AgentsStore?
    @Environment(FilesStore.self) private var files: FilesStore?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                defer { words = "" }
                return open(url)
            })
            .environment(\.linkWords) { words = $0 }
            .environment(\.linkMenu) { menu($0) }
            .sheet(item: $opened) { FileViewer(link: $0) }
            #if DEBUG && targetEnvironment(simulator)
            .task { if let link = LiveReadOnly.fileToOpen.flatMap(FileLink.init(href:)) { opened = link } }
            #endif
            .sheet(item: $tab) { target in
                if let web, let tabPopover { tabPopover(web, target) }
            }
            .sheet(item: $fault) { fault in
                LinkFaultPopover(fault: fault) { url in
                    self.fault = nil
                    _ = open(url)
                }
            }
    }

    /// Opens what `url` points at: a tab in its popover, an agent's thread, a box file in the file popover, a web page by
    /// ``WebLinks``. What cannot be opened says why in a ``LinkFaultPopover``.
    private func open(_ url: URL) -> OpenURLAction.Result {
        let href = url.absoluteString
        if let link = TabLink(href: href) {
            open(link, url)
        } else if let link = AgentLink(href: href) {
            if let agents, let fault = LinkFault.agent(link.id, active: agents.isActive(link.id), listed: agents.agents[link.id] != nil, rosterRead: !agents.agents.isEmpty) {
                self.fault = fault
            } else {
                openAgent?(link.id)
            }
        } else if let link = FileLink(href: href) {
            opened = link
        } else {
            return WebLinks.open(url)
        }
        return .handled
    }

    /// What a hold on the link at `href` offers. A box file or folder: Keep in a workspace (a pinned file tab there),
    /// Share for a file, and the copies. A web page: Open in a workspace (a tab of this phone's there, shown at once),
    /// Copy link and Share. A tab or an agent: Copy link. One workspace is named on the line; several are a submenu.
    private func menu(_ href: String) -> [[HoldItem]] {
        guard let url = URL(string: href) else { return [] }
        let spaces = web?.tree?.spaces.filter { !$0.isPending } ?? []
        let copy = HoldItem(title: "Copy link", symbol: "link") { UIPasteboard.general.string = href; Health.shared.say("Copied") }
        func places(_ verb: String, _ act: @escaping @MainActor (WebWorkspace) -> Void) -> [HoldItem] {
            if let only = spaces.first, spaces.count == 1 { return [HoldItem(title: "\(verb) in \(only.name)", symbol: "rectangle.stack.badge.plus") { act(only) }] }
            return spaces.isEmpty ? [] : [HoldItem(title: "\(verb) in a workspace", symbol: "rectangle.stack.badge.plus", children: spaces.map { space in HoldItem(title: space.name) { act(space) } })]
        }
        if let link = FileLink(href: href) {
            let keep = places("Keep") { space in
                Task { if await web?.keep(link.path, named: link.name, in: space) == true { Health.shared.say("Kept in \(space.name)") } }
            }
            let sharing = link.folder ? [] : [HoldItem(title: "Share", symbol: "square.and.arrow.up") { share(link) }]
            return [keep + sharing, FileLinkCopies.items(link)]
        }
        guard TabLink(href: href) == nil, AgentLink(href: href) == nil, url.scheme == "http" || url.scheme == "https" else { return [[copy]] }
        let open = places("Open") { space in
            guard let web, let made = web.createTab(in: space, address: url) else { return }
            Task { _ = await web.light(made) }
            tab = TabTarget(id: made.id, area: .workspace(space.id))
        }
        return [open, [copy, .share([url])]]
    }

    /// Shares the file itself: it is read from the box, then handed to the share sheet. A failed read is a notice.
    private func share(_ link: FileLink) {
        guard let files else { return }
        Task {
            guard let entry = try? await files.stat(link.path), let local = try? await files.download(entry) else { return }
            HoldItem.present(sharing: [local])
        }
    }

    /// A tab the list holds opens in its workspace's popover, as what it is. One it does not hold is closed, which is said
    /// only once the list has been read again; a box that does not answer is said to be out of reach.
    private func open(_ link: TabLink, _ url: URL) {
        guard let web else { return }
        let words = words
        if let tree = web.tree, let area = TabLink.area(of: link.id, in: tree) {
            tab = TabTarget(id: link.id, area: area)
            return
        }
        Task {
            await web.load()
            if let tree = web.tree, let area = TabLink.area(of: link.id, in: tree) {
                tab = TabTarget(id: link.id, area: area)
            } else if web.tree == nil || web.problem != nil {
                fault = LinkFault(kind: .unreachable, retry: url)
            } else {
                fault = LinkFault(kind: .tabClosed, name: words)
            }
        }
    }
}

/// Whether a linked file is still on the box, asked of Nas once a minute per path.
@MainActor
enum BoxFiles {
    private static var checks: [String: (at: Date, gone: Bool)] = [:]
    private static let fresh: TimeInterval = 60

    /// Whether `error` from Nas's stat says the path no longer exists.
    nonisolated static func isGone(_ error: Error) -> Bool {
        (error as? ServiceError)?.status == 404
    }

    /// True only when Nas answers that `path` is gone. Any other failure leaves the link as it is: the file may still be
    /// there, and the viewer shows the failure when it is opened.
    static func gone(_ path: String, files: FilesStore) async -> Bool {
        if let check = checks[path], Date.now.timeIntervalSince(check.at) < fresh { return check.gone }
        do {
            _ = try await files.stat(path)
            checks[path] = (.now, false)
            return false
        } catch where isGone(error) {
            checks[path] = (.now, true)
            return true
        } catch {
            return false
        }
    }
}

/// The copy actions every box link offers wherever it is held or its More menu opens: its `file://` link and its path on
/// the box.
struct FileLinkCopies: View {
    let link: FileLink

    /// The copies as hold menu lines.
    static func items(_ link: FileLink) -> [HoldItem] {
        [
            HoldItem(title: "Copy link", symbol: "link") { UIPasteboard.general.string = link.href; Health.shared.say("Copied") },
            HoldItem(title: "Copy path", symbol: "doc.on.doc") { UIPasteboard.general.string = link.path; Health.shared.say("Copied") },
        ]
    }

    var body: some View {
        ForEach(Self.items(link)) { item in
            Button(item.title, systemImage: item.symbol ?? "doc.on.doc") { item.perform?() }
        }
    }
}

/// A `file://` link in a message, drawn as thaali draws it and as a web link reads: the file's type icon before its name, in
/// the link's ink, with no chip. A press opens it in the file viewer; holding offers Open and the copies. When Nas says the
/// file is gone, the name is struck through and followed by "File removed".
struct FileLinkView<Words: View>: View {
    let link: FileLink
    /// The link's colour: dadi's link ink in an agent's text, the bubble's sage in the owner's.
    var ink: Color = .linkInk
    @ViewBuilder let label: Words

    @Environment(\.openURL) private var openURL
    @Environment(FilesStore.self) private var files: FilesStore?
    @State private var gone = false

    var body: some View {
        HoldCell(action: open, corner: Radius.chip, hugs: true, menu: [[HoldItem(title: "Open", symbol: "arrow.up.forward.app", perform: open)], FileLinkCopies.items(link)]) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                Image(systemName: FileSymbol.of(path: link.path, folder: link.folder)).font(.footnote).imageScale(.medium)
                label.strikethrough(gone).opacity(gone ? 0.7 : 1).lineLimit(2).truncationMode(.middle)
                if gone {
                    Text("File removed").font(.caption).foregroundStyle(.inkMuted)
                }
            }
            .foregroundStyle(ink)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(gone ? "\(link.name), removed" : link.name)
            .accessibilityHint(link.folder ? "Opens the folder" : "Opens the file")
            .accessibilityAddTraits(.isLink)
        }
        .task(id: link.path) {
            guard let files else { return }
            gone = await BoxFiles.gone(link.path, files: files)
        }
    }

    private func open() {
        guard let url = URL(string: link.href) else { return }
        openURL(url)
    }
}
