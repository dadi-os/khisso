import SwiftUI

/// The page a tab shows while it shows nothing, drawn natively so it is there at once and never moves: "a blank tab", two
/// glass buttons that make it a file tab at Home or a terminal instead, then quick links from data already held, the
/// workspace's pinned tabs and the ones opened most recently. A link opens in this same tab. The address field is the
/// island's, below; while it holds words, the page lists what they find: this workspace's tabs, files and folders on the
/// box (a tap makes this tab a file tab there) and agents. A workspace with nothing to link to says so gently and
/// points at pinning, so the page is never dead.
struct WebBlankTab: View {
    let store: WebStore
    let content: WebBlankPage
    /// What the address field holds.
    var query = ""
    /// The tabs the words are looked for in.
    var tabs: [WebTab] = []
    /// Opens a quick link's page in the blank tab.
    let open: (WebTab) -> Void
    /// Shows another tab of the workspace.
    var show: (WebTab) -> Void = { _ in }
    /// Makes this tab a file tab at the path, or a terminal for nil.
    var turn: (String?) -> Void = { _ in }

    @Environment(FilesStore.self) private var files: FilesStore?
    @Environment(AgentsStore.self) private var agents: AgentsStore?
    @Environment(\.openAgent) private var openAgent
    @Environment(\.dismiss) private var dismiss
    @State private var found: [NasFound.Entry] = []

    /// The words looked for; empty for an address or nothing typed.
    private var words: String { Self.words(in: query) }

    /// What `typed` looks for: its words, unless it reads as an address.
    nonisolated static func words(in typed: String) -> String {
        let words = typed.trimmingCharacters(in: .whitespaces)
        return words.contains("://") || (words.contains(".") && !words.contains(" ")) ? "" : words
    }

    /// The tabs of `tabs` whose name, title or place holds `words`, whatever the case.
    nonisolated static func matching(_ tabs: [WebTab], _ words: String) -> [WebTab] {
        tabs.filter { tab in [tab.name, tab.title ?? "", tab.detail ?? ""].contains { $0.localizedCaseInsensitiveContains(words) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                if words.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.x1) {
                        Text("a blank tab").font(.title2.weight(.semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                        if content.isEmpty {
                            Text("Pin the pages you come back to and they wait for you here.").font(.subheadline).foregroundStyle(Color.inkMuted)
                        }
                    }
                    HStack(spacing: Spacing.x3) {
                        kind("Files", "folder", id: "web-blank-files") { turn(FileLink.home) }
                        kind("Terminal", "terminal", id: "web-blank-terminal") { turn(nil) }
                    }
                    links("Pinned", content.pinned)
                    links("Recent", content.recent)
                } else {
                    results
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x8)
            .padding(.bottom, Spacing.x6)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
            .dadiAnimation(Motion.settle, value: content)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.never)
        .background { FieldBloom().environment(\.holdsStill, true).ignoresSafeArea() }
        .accessibilityIdentifier("web-blank")
        .task(id: words) {
            guard !words.isEmpty, let files else { return found = [] }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            found = Array(((try? await files.find(words, near: FileLink.home))?.entries ?? []).prefix(8))
        }
    }

    private func kind(_ title: String, _ symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).fontWeight(.semibold).foregroundStyle(Color.ink).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityIdentifier(id)
    }

    /// What the words find: tabs, then files, then agents; each section only when it has something.
    @ViewBuilder
    private var results: some View {
        let tabs = Self.matching(tabs, words)
        let people = (agents?.agents.keys.sorted() ?? []).filter { $0.localizedCaseInsensitiveContains(words) && agents?.isActive($0) == true }
        links("Tabs", Array(tabs.prefix(6)), open: show)
        if !found.isEmpty {
            section("Files") {
                ForEach(found) { entry in
                    line(FileSymbol.of(path: entry.path, folder: entry.isDir), FileLink.baseName(entry.path), FileSearch.place(of: entry.path), last: entry.id == found.last?.id) { turn(entry.path) }
                }
            }
        }
        if !people.isEmpty {
            section("Agents") {
                ForEach(people, id: \.self) { id in
                    line("person.crop.circle", id, nil, last: id == people.last) {
                        dismiss()
                        openAgent?(id)
                    }
                }
            }
        }
        if tabs.isEmpty && found.isEmpty && people.isEmpty {
            Text("Nothing found").font(.subheadline).foregroundStyle(Color.inkMuted).frame(maxWidth: .infinity).padding(.top, Spacing.x4)
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        let rows = rows()
        return VStack(alignment: .leading, spacing: Spacing.x2) {
            SectionHeader(title: title)
            PopoverCard(flush: true) { VStack(spacing: 0) { rows } }
        }
        .transition(.opacity)
    }

    private func line(_ symbol: String, _ name: String, _ under: String?, last: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: Spacing.x3) {
                    Image(systemName: symbol).font(.subheadline.weight(.medium)).foregroundStyle(Color.sageDeep).frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                        if let under, !under.isEmpty { Text(under).font(.subtext).foregroundStyle(Color.inkMuted).lineLimit(1).truncationMode(.head) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Spacing.x3)
                .padding(.horizontal, Spacing.x4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if !last { Hairline().padding(.horizontal, Spacing.x4) }
        }
    }

    @ViewBuilder
    private func links(_ title: String, _ tabs: [WebTab], open: ((WebTab) -> Void)? = nil) -> some View {
        if !tabs.isEmpty {
            section(title) {
                ForEach(tabs) { tab in
                    Button { (open ?? self.open)(tab) } label: {
                        WebTabRow(tab: tab, lit: store.isLoaded(tab)) { await store.icon(of: tab) }.equatable()
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if tab.id != tabs.last?.id { Hairline().padding(.horizontal, Spacing.x4) }
                }
            }
        }
    }
}
