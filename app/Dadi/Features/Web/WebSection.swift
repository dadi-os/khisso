import SwiftUI

/// System's Browser section: one row per workspace of Ankur's and, while an agent holds a live tab, one grayed Agents row
/// (system-owned). A tap pulls up that workspace's popover (`WebAreaSheet`); a hold offers Rename and Delete. A workspace is its
/// name's letter tile and nothing more. The plus at the header's end opens a naming row in the card itself, never a modal. It has
/// its own loading, empty, failed and out-of-date states, so the rest of System reads as it did.
struct WebSection: View {
    let store: WebStore
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool

    @State private var area: WebArea?
    /// The workspace being named: a new one, or one renamed.
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: WebWorkspace?

    private enum Naming: Equatable {
        case new
        case rename(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Browser") {
                if store.tree != nil {
                    Button { begin(.new, with: "") } label: { Image(systemName: "plus").fontWeight(.semibold).foregroundStyle(Color.ink) }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.small)
                        .accessibilityLabel("New workspace")
                        .accessibilityIdentifier("web-new-workspace")
                }
            }
            if let problem = store.writeProblem { ProblemLabel(problem).padding(.bottom, Spacing.x2) }
            if let tree = store.tree {
                stale
                rows(tree)
            } else if let problem = store.problem {
                failed(problem)
            } else {
                SkeletonRows(count: 2, height: 56)
            }
        }
        .reveals(on: store.tree == nil ? (store.problem == nil ? 0 : 1) : 2)
        .task { await store.load() }
        .sheet(item: $area) { area in WebAreaSheet(store: store, area: area, online: online) }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let gone = deleting { Task { await store.delete(gone) } } }
        } message: {
            Text("Its tabs go with it, and so do the sign-ins it kept on this phone.")
        }
        .accessibilityIdentifier("system-browser")
    }

    @ViewBuilder
    private var stale: some View {
        if let problem = store.problem, let since = store.lastRead {
            Group {
                if online { ModuleBanner(module: "nas", why: Self.words(problem, status: store.problemStatus)) } else { StaleBanner(since: since) }
            }
            .padding(.bottom, Spacing.x2)
        }
    }

    private func rows(_ tree: WebTree) -> some View {
        let agentTabs = tree.strip(of: .agents)
        return PopoverCard(flush: true) {
            VStack(spacing: 0) {
                if tree.spaces.isEmpty && agentTabs.isEmpty && naming == nil {
                    Text("No workspaces yet.").font(.subheadline).foregroundStyle(Color.inkMuted).padding(Spacing.x4)
                }
                ForEach(tree.spaces) { space in
                    let count = tree.tabs.filter { $0.isWeb && $0.workspaceId == space.id }.count
                    if naming == .rename(space.id) {
                        WebNameRow(text: $name, submit: { finishNaming() }, cancel: { stopNaming() })
                    } else {
                        HoldCell(action: { if !space.isPending { area = .workspace(space.id) } }, corner: Radius.control, menu: menu(for: space)) {
                            row(tile: space.name, name: space.name, line: line(space, count: count), muted: space.isPending, stack: tree.strip(of: .workspace(space.id)))
                        }
                    }
                    if space.id != tree.spaces.last?.id || !agentTabs.isEmpty || naming == .new { Hairline().padding(.horizontal, Spacing.x4) }
                }
                if naming == .new { WebNameRow(text: $name, submit: { finishNaming() }, cancel: { stopNaming() }).transition(.opacity) }
                if !agentTabs.isEmpty {
                    if naming == .new { Hairline().padding(.horizontal, Spacing.x4) }
                    Button { area = .agents } label: {
                        row(glyph: AnyView(Image(systemName: "sparkles")), name: "Agents", line: agentTabs.count == 1 ? "1 live tab" : "\(agentTabs.count) live tabs", muted: true, stack: agentTabs)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .opacity(store.problem == nil ? 1 : 0.6)
        .dadiAnimation(Motion.settle, value: tree.spaces.map { space in "\(space.id)\(tree.tabs.filter { $0.isWeb && $0.workspaceId == space.id }.count)" } + ["\(agentTabs.count)", "\(naming == nil)"])
    }

    private func line(_ space: WebWorkspace, count: Int) -> String {
        if space.isPending { return store.failed(space) ? "Couldn't make it" : "Making it" }
        return count == 0 ? "No tabs" : count == 1 ? "1 tab" : "\(count) tabs"
    }

    /// The hold menu of a workspace: Rename and Delete, or, for one the box could not make, Retry and Discard.
    private func menu(for space: WebWorkspace) -> [[HoldItem]] {
        if space.isPending {
            return store.failed(space) ? [[HoldItem(title: "Retry", symbol: "arrow.clockwise") { store.act(.retry) }, HoldItem(title: "Discard", symbol: "trash", destructive: true) { store.discard(space) }]] : []
        }
        return [[HoldItem(title: "Rename", symbol: "pencil") { begin(.rename(space.id), with: space.name) }], [HoldItem(title: "Delete", symbol: "trash", destructive: true) { deleting = space }]]
    }

    private func begin(_ next: Naming, with text: String) {
        name = text
        naming = next
    }

    private func stopNaming() {
        naming = nil
        name = ""
    }

    private func finishNaming() {
        let typed = name
        let was = naming
        stopNaming()
        switch was {
        case .new: store.createWorkspace(named: typed)
        case .rename(let id): if let space = store.tree?.workspaces.first(where: { $0.id == id }) { Task { _ = await store.rename(space, to: typed) } }
        case nil: break
        }
    }

    private func row(tile: String, name: String, line: String, muted: Bool, stack: [WebTab]) -> some View {
        row(glyph: AnyView(WebFavicon(name: tile, size: 30, loaded: false) { nil }), name: name, line: line, muted: muted, stack: stack)
    }

    private func row(glyph: AnyView, name: String, line: String, muted: Bool, stack: [WebTab]) -> some View {
        HStack(spacing: Spacing.x3) {
            glyph.font(.body.weight(.medium)).foregroundStyle(muted ? Color.inkMuted : Color.sageDeep).frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(muted ? Color.inkMuted : Color.ink)
                Text(line).font(.subtext).foregroundStyle(Color.inkMuted).lineLimit(1).contentTransition(.numericText())
            }
            Spacer(minLength: 0)
            HStack(spacing: -Spacing.x2) {
                ForEach(stack.prefix(4)) { tab in
                    WebFavicon(name: tab.heading, size: 24, loaded: store.isLoaded(tab) || tab.place == .box, key: tab.faviconUrl) { await store.icon(of: tab) }
                }
            }
            .accessibilityHidden(true)
            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(line)
    }

    private func failed(_ problem: String) -> some View {
        PopoverCard {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                ProblemLabel(Self.words(problem, status: store.problemStatus)).padding(.top, Spacing.x3)
                Button("Try again") { Task { await store.load() } }.buttonStyle(.glass).padding(.bottom, Spacing.x3)
            }
        }
    }

    /// The reason a read failed, said plainly: the browser on the box not running is its own state.
    static func words(_ message: String, status: Int?) -> String {
        status == 503 ? "The browser on the box is not running." : message
    }
}
