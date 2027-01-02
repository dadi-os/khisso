import SwiftUI
import UIKit

/// A workspace's tabs as the popover lists them: its glyph and name and a glass New tab button (it opens a blank tab),
/// which stay while the list scrolls under them, then the pinned tier, where pinned tabs and folders stand in one order
/// and a folder opens in place, a thin divider, and the temporary tabs. Every kind is listed: page, file, terminal, a
/// tab that shows nothing yet, and a composed tab, which is one row that opens in place onto its panes (``group(_:in:last:inset:)``). Each row is a hold cell (``menu(for:in:)``) that a finger can move once it is held
/// (``drag(_:)``): within a tier, into and out of a folder, and across the divider to pin or unpin. A folder's menu
/// offers Rename and, once it is empty, Delete, and it is named in the card's own row.
/// The agents' list groups the live tabs by agent and offers only Copy address. Loading, empty, failed and out-of-date
/// each have their own words. A write the box refused says so at the popover's foot, and the list shows what the box has.
struct WebTabList: View {
    let store: WebStore
    let area: WebArea
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool
    /// The tab last viewed, which its row marks.
    var active: String?
    /// Opens a tab.
    let open: (WebTab) -> Void

    /// What is being named in the card: a new folder (which then takes a tab), or a folder renamed.
    enum Naming: Equatable {
        case folder(holding: WebTab?)
        case rename(WebFolder)
        /// A composed tab renamed.
        case composed(WebTab)
    }

    /// How many addresses and paths were copied, for the haptic.
    @State var copies = 0
    @State var naming: Naming?
    @State var name = ""
    /// The folders and composed tabs shown open.
    @State var opened: Set<String> = []
    /// The row a finger is moving.
    @State var dragged: WebDragged?
    /// The row or tier the moving row is over, and on which side.
    @State var over: WebDropTarget?
    @State var edge = WebDropEdge.after
    /// The rows that can be moved, and where a moving one's finger is among them.
    @State var field = HoldDragField()

    /// The id of the row a name is typed in, which the list scrolls clear of the keyboard.
    static let namingRow = "naming"

    var workspace: WebWorkspace? {
        guard case .workspace(let id) = area else { return nil }
        return store.tree?.workspaces.first { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: Spacing.x3) {
                PopoverHeader(symbol: "sparkles", title: workspace?.name ?? "Agents", letter: workspace.map { WebFavicon.letter(of: $0.name) })
                if workspace != nil { newTab }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .frame(maxWidth: 820)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.x3) { content }
                        .padding(.horizontal, Spacing.x5)
                        .padding(.top, Spacing.x3)
                        .padding(.bottom, Spacing.x6)
                        .frame(maxWidth: 820)
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: naming) {
                    // The row sits in the upper part of the popover, which the keyboard leaves clear.
                    if naming != nil { withAnimation(Motion.settle) { proxy.scrollTo(Self.namingRow, anchor: UnitPoint(x: 0.5, y: 0.2)) } }
                }
            }
            // The list dissolves as it reaches the header, so no row reads under the name or the button.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x3)
                    Color.black
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .onAppear(perform: listen)
        .onAppear(perform: reveal)
        .onChange(of: store.tree == nil) { reveal() }
        .dadiAnimation(Motion.fast, value: over)
        .dadiAnimation(Motion.settle, value: store.opens(in: area).map { "\($0.id)\($0.pinned)\($0.folderId ?? "")\($0.order)" } + (store.tree?.folders.map { "\($0.id)\($0.order)" } ?? []) + opened.sorted() + [naming == nil ? "" : "naming"])
        .reveals(on: store.tree == nil ? (store.problem == nil ? 0 : 1) : 2)
        .refreshable { await store.load() }
        .sensoryFeedback(.done, trigger: copies)
    }

    @ViewBuilder
    private var content: some View {
        if let tree = store.tree {
            if let problem = store.problem, let since = store.lastRead {
                if online { ModuleBanner(module: "nas", why: WebSection.words(problem, status: store.problemStatus)) } else { StaleBanner(since: since) }
            }
            switch area {
            case .workspace(let id):
                let pinned = tree.pinnedEntries(in: id), temporary = tree.temporary(in: id)
                if pinned.isEmpty && temporary.isEmpty && naming == nil {
                    Text("No tabs yet. Open one with New tab.").font(.subheadline).foregroundStyle(Color.inkMuted).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
                } else {
                    PopoverCard(flush: true) { tiers(pinned, temporary, in: tree) }
                }
            case .agents:
                if tree.strip(of: .agents).isEmpty {
                    Text("No agent is browsing now.").font(.subheadline).foregroundStyle(Color.inkMuted).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
                }
                ForEach(tree.agentSpaces) { space in
                    let tabs = tree.temporary(in: space.id)
                    if !tabs.isEmpty {
                        PopoverCard(title: space.name, flush: true) {
                            VStack(spacing: 0) { ForEach(tabs) { tab in row(tab, in: tree, last: tab.id == tabs.last?.id) } }
                        }
                    }
                }
            }
        } else if let problem = store.problem {
            ProblemLabel(WebSection.words(problem, status: store.problemStatus))
            Button("Try again") { Task { await store.load() } }.buttonStyle(.glass)
        } else {
            SkeletonRows(count: 4, height: 56)
        }
    }

    /// The pinned tier, a thin divider, then the temporary tabs. The divider's two sides are the ends of the tiers for a
    /// row being moved, and it is there for the whole of a move even when a tier is empty.
    private func tiers(_ pinned: [WebEntry], _ temporary: [WebTab], in tree: WebTree) -> some View {
        VStack(spacing: 0) {
            ForEach(pinned) { entry in
                let last = entry.id == pinned.last?.id
                switch entry {
                case .tab(let tab): row(tab, in: tree, last: last)
                case .folder(let folder, let tabs): group(folder, tabs, in: tree, last: last)
                }
            }
            if case .folder = naming {
                Hairline().padding(.horizontal, Spacing.x4)
                WebNameRow(text: $name, prompt: "Folder name", symbol: "folder", submit: finishNaming, cancel: stopNaming).id(Self.namingRow).transition(.opacity)
            }
            if dragged != nil || (!(pinned.isEmpty && naming == nil) && !temporary.isEmpty) {
                tierEnd(pinned: true, empty: pinned.isEmpty)
                Hairline()
                tierEnd(pinned: false, empty: temporary.isEmpty)
            }
            ForEach(temporary) { tab in row(tab, in: tree, last: tab.id == temporary.last?.id) }
        }
    }

    @ViewBuilder
    private func row(_ tab: WebTab, in tree: WebTree, last: Bool, inset: CGFloat = 0) -> some View {
        if let composed = tree.composed(tab) {
            group(composed, in: tree, last: last, inset: inset)
        } else {
            plain(tab, in: tree, last: last, inset: inset)
        }
    }

    private func plain(_ tab: WebTab, in tree: WebTree, last: Bool, inset: CGFloat) -> some View {
        VStack(spacing: 0) {
            HoldCell(action: { open(tab) }, corner: Radius.control, menu: menu(for: tab, in: tree), drag: workspace == nil ? nil : drag(.tab(tab.id))) {
                WebTabRow(tab: tab, lit: store.isLoaded(tab), active: tab.id == active) { await store.icon(of: tab) }.equatable()
                    .padding(.leading, inset)
            }
            .modifier(dropMark(.tab(tab.id), moving: .tab(tab.id)))
            .accessibilityIdentifier("web-tab-\(tab.id)")
            if !last { Hairline().padding(.leading, Spacing.x4 + inset).padding(.trailing, Spacing.x4) }
        }
    }

    /// A folder's row, which opens it in place, and under it the tabs it holds.
    @ViewBuilder
    private func group(_ folder: WebFolder, _ tabs: [WebTab], in tree: WebTree, last: Bool) -> some View {
        let open = opened.contains(folder.id)
        if naming == .rename(folder) {
            WebNameRow(text: $name, prompt: "Folder name", symbol: "folder", submit: finishNaming, cancel: stopNaming).id(Self.namingRow)
        } else {
            HoldCell(action: { opened.formSymmetricDifference([folder.id]) }, corner: Radius.control, menu: menu(for: folder, empty: tabs.isEmpty), drag: drag(.folder(folder.id))) {
                WebFolderRow(folder: folder, count: tabs.count, open: open)
            }
            .modifier(dropMark(.folder(folder.id), moving: .folder(folder.id)))
            .accessibilityIdentifier("web-folder-\(folder.id)")
        }
        if !last || (open && !tabs.isEmpty) { Hairline().padding(.horizontal, Spacing.x4) }
        if open {
            ForEach(tabs) { tab in row(tab, in: tree, last: last && tab.id == tabs.last?.id, inset: Spacing.x5).transition(.opacity) }
        }
    }

    /// The New tab button: a blank tab opens in this workspace, with its address field ready.
    @ViewBuilder
    private var newTab: some View {
        Button(action: create) {
            Label("New tab", systemImage: "plus").fontWeight(.semibold).foregroundStyle(Color.ink).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityIdentifier("web-new-tab")
    }

    private func create() {
        guard let workspace, let blank = URL(string: "about:blank"), let tab = store.createTab(in: workspace, address: blank) else { return }
        open(tab)
    }

    /// Starts naming in the card, the field holding `text`.
    func begin(_ next: Naming, with text: String) {
        name = text
        naming = next
    }

    /// Puts the naming row away without writing.
    func stopNaming() {
        naming = nil
        name = ""
    }

    /// Puts the naming row away and writes the name typed to what it named.
    func finishNaming() {
        let typed = name, was = naming
        stopNaming()
        guard let workspace else { return }
        Task {
            switch was {
            case .folder(let tab): await store.createFolder(named: typed, in: workspace.id, holding: tab)
            case .rename(let folder): await store.rename(folder, to: typed)
            case .composed(let tab): await store.rename(tab, to: typed)
            case nil: break
            }
        }
    }
}

/// A folder in the workspace's pinned tier: its glyph, its name, how many tabs it holds, and a chevron that turns when it
/// is open.
struct WebFolderRow: View {
    let folder: WebFolder
    let count: Int
    let open: Bool

    var body: some View {
        HStack(spacing: Spacing.x3) {
            // No tile: a tile is a tab's, and a file tab at a folder wears the folder symbol on one.
            Image(systemName: open ? "folder.fill" : "folder")
                .font(.body.weight(.medium))
                .foregroundStyle(Color.sageDeep)
                .frame(width: 32, height: 32)
            Text(folder.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
            Spacer(minLength: 0)
            Text("\(count)").font(.subtext).foregroundStyle(Color.inkMuted).contentTransition(.numericText())
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).rotationEffect(.degrees(open ? 90 : 0))
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .contentShape(.rect)
        .dadiAnimation(Motion.fast, value: open)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder.name)
        .accessibilityValue("\(count == 1 ? "1 tab" : "\(count) tabs"), \(open ? "open" : "closed")")
    }
}
