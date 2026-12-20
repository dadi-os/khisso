import SwiftUI
import UIKit

/// A workspace's tabs as the popover lists them: its glyph and name, a glass New tab button (the address field opens inline),
/// the pinned tabs, a short divider, then the unpinned ones, each row a hold cell offering Pin or Unpin, Copy address and Close
/// tab. The agents' list groups the live tabs by agent and offers only Copy address. Loading, empty, failed and out-of-date
/// each have their own words.
struct WebTabList: View {
    let store: WebStore
    let area: WebArea
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool
    /// The tab last viewed, which its row marks.
    var active: String?
    /// Opens a tab's page.
    let open: (WebTab) -> Void

    @State private var adding = false
    @State private var typed = ""
    @State private var copies = 0
    @FocusState private var focused: Bool

    private var workspace: WebWorkspace? {
        guard case .workspace(let id) = area else { return nil }
        return store.tree?.workspaces.first { $0.id == id }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: workspace == nil ? "sparkles" : "globe", title: workspace?.name ?? "Agents")
                if workspace != nil { newTab }
                if let problem = store.writeProblem { ProblemLabel(problem) }
                content
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x6)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .dadiAnimation(Motion.settle, value: store.tabs(in: area).map { "\($0.id)\($0.pinned)" })
        .reveals(on: store.tree == nil ? (store.problem == nil ? 0 : 1) : 2)
        .reveals(on: store.writeProblem)
        .refreshable { await store.load() }
        .sensoryFeedback(.done, trigger: copies)
        .onDisappear { store.writeProblem = nil }
    }

    @ViewBuilder
    private var content: some View {
        if let tree = store.tree {
            if let problem = store.problem, let since = store.lastRead {
                if online { ModuleBanner(module: "nas", why: WebSection.words(problem, status: store.problemStatus)) } else { StaleBanner(since: since) }
            }
            switch area {
            case .workspace(let id):
                let tabs = tree.strip(of: area)
                if tabs.isEmpty {
                    Text("No tabs yet. Open one with New tab.").font(.subheadline).foregroundStyle(Color.inkMuted).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
                } else {
                    PopoverCard(flush: true) { rows(tree.pinned(in: id), then: tree.unpinned(in: id)) }
                }
            case .agents:
                if tree.strip(of: .agents).isEmpty {
                    Text("No agent is browsing now.").font(.subheadline).foregroundStyle(Color.inkMuted).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
                }
                ForEach(tree.agentSpaces) { space in
                    let tabs = tree.unpinned(in: space.id)
                    if !tabs.isEmpty { PopoverCard(title: space.name, flush: true) { rows(tabs, then: []) } }
                }
            }
        } else if let problem = store.problem {
            ProblemLabel(WebSection.words(problem, status: store.problemStatus))
            Button("Try again") { Task { await store.load() } }.buttonStyle(.glass)
        } else {
            SkeletonRows(count: 4, height: 56)
        }
    }

    /// `first` then, under a short divider, `second`.
    private func rows(_ first: [WebTab], then second: [WebTab]) -> some View {
        VStack(spacing: 0) {
            ForEach(first) { tab in row(tab, last: tab.id == first.last?.id && second.isEmpty) }
            if !first.isEmpty && !second.isEmpty { Hairline().padding(.horizontal, Spacing.x8).padding(.vertical, Spacing.x1) }
            ForEach(second) { tab in row(tab, last: tab.id == second.last?.id) }
        }
    }

    private func row(_ tab: WebTab, last: Bool) -> some View {
        VStack(spacing: 0) {
            HoldCell(action: { open(tab) }, corner: Radius.control, menu: menu(for: tab)) {
                WebTabRow(tab: tab, lit: store.isLoaded(tab), active: tab.id == active) { await store.icon(of: tab) }.equatable()
            }
            if !last { Hairline().padding(.horizontal, Spacing.x4) }
        }
    }

    /// The hold menu of a tab: pin, then Close (a loaded page) or Delete (an unloaded pointer) for Ankur's own, and its address.
    private func menu(for tab: WebTab) -> [[HoldItem]] {
        var sections: [[HoldItem]] = []
        if tab.place == .local {
            sections.append([HoldItem(title: tab.pinned ? "Unpin" : "Pin", symbol: tab.pinned ? "pin.slash" : "pin") { Task { await store.setPinned(tab, !tab.pinned) } }])
        }
        if let address = tab.url {
            sections.append([HoldItem(title: "Copy address", symbol: "link") { UIPasteboard.general.string = address; copies += 1 }])
        }
        if tab.place == .local {
            let end = WebTabEnd(loaded: store.isLoaded(tab))
            sections.append([HoldItem(title: end.title, symbol: end.symbol, destructive: end == .delete) {
                if end == .close { store.close(tab) } else { Task { await store.delete(tab) } }
            }])
        }
        return sections
    }

    /// The New tab button, which turns into an address field in place; Return opens the page, lit, in this workspace.
    @ViewBuilder
    private var newTab: some View {
        if adding {
            TextField("Search or enter address", text: $typed)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .keyboardType(.webSearch)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .padding(Spacing.x3)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.control, style: .continuous))
                .onSubmit(create)
                .task { focused = true }
        } else {
            Button { typed = ""; adding = true } label: {
                Label("New tab", systemImage: "plus").fontWeight(.semibold).foregroundStyle(Color.ink).frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityIdentifier("web-new-tab")
        }
    }

    private func create() {
        guard let workspace, let url = WebProfile.destination(for: typed) else { return }
        adding = false
        Task {
            guard let tab = await store.createTab(in: workspace, address: url) else { return }
            open(tab)
        }
    }
}
