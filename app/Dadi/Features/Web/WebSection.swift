import SwiftUI
import UIKit

/// System's Browser section: one row per workspace of Ankur's and, while an agent holds a live tab, one grayed Agents row
/// (system-owned). A tap pulls up that workspace's popover (`WebAreaSheet`). It has its own loading, empty, failed and
/// out-of-date states, so the rest of System reads as it did.
struct WebSection: View {
    let store: WebStore
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool

    @State private var area: WebArea?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Browser")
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
                if tree.spaces.isEmpty && agentTabs.isEmpty {
                    Text("No workspaces yet.").font(.subheadline).foregroundStyle(Color.inkMuted).padding(Spacing.x4)
                }
                ForEach(tree.spaces) { space in
                    let count = tree.tabs.filter { $0.workspaceId == space.id }.count
                    row(glyph: Self.glyph(space.icon), name: space.name, line: count == 0 ? "No tabs" : count == 1 ? "1 tab" : "\(count) tabs", muted: false, stack: tree.strip(of: .workspace(space.id))) { area = .workspace(space.id) }
                    if space.id != tree.spaces.last?.id || !agentTabs.isEmpty { Hairline().padding(.horizontal, Spacing.x4) }
                }
                if !agentTabs.isEmpty {
                    row(glyph: AnyView(Image(systemName: "sparkles")), name: "Agents", line: agentTabs.count == 1 ? "1 live tab" : "\(agentTabs.count) live tabs", muted: true, stack: agentTabs) { area = .agents }
                }
            }
        }
        .opacity(store.problem == nil ? 1 : 0.6)
        .dadiAnimation(Motion.settle, value: tree.spaces.map { space in "\(space.id)\(tree.tabs.filter { $0.workspaceId == space.id }.count)" } + ["\(agentTabs.count)"])
    }

    private func row(glyph: AnyView, name: String, line: String, muted: Bool, stack: [WebTab], open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: Spacing.x3) {
                glyph.font(.body.weight(.medium)).foregroundStyle(muted ? Color.inkMuted : Color.sageDeep).frame(width: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(muted ? Color.inkMuted : Color.ink)
                    Text(line).contentTransition(.numericText()).font(.subtext).foregroundStyle(Color.inkMuted).lineLimit(1).contentTransition(.numericText())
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
        }
        .buttonStyle(.plain)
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

    /// A workspace's icon: an emoji as it is, a symbol name as a symbol, else a globe.
    private static func glyph(_ icon: String?) -> AnyView {
        guard let icon, let first = icon.unicodeScalars.first else { return AnyView(Image(systemName: "globe")) }
        if !first.isASCII { return AnyView(Text(icon)) }
        return AnyView(Image(systemName: UIImage(systemName: icon) == nil ? "globe" : icon))
    }
}
