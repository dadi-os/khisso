import SwiftUI

/// Agents, as a Now grid over a list: the agents that are working, waiting, have unread replies or leave something open as
/// glass tiles (Now), then every other active agent in a system list under "Agents" with its last message when it has one.
/// A tile or a row opens the agent's thread: beside the list where there is room, pushed where there is not (a thread not read
/// ahead is read before it opens). Swipe left on a row opens the agent's details, and holding a tile
/// (Mark read is there too) or a row opens the system context menu. The title shares the bar with the filter and search buttons; Talk to Dadi is the
/// tab bar's accessory, not this page.
struct AgentsView: View {
    /// Every active agent, as the stores read them.
    let entries: [AgentEntry]
    /// What the filter menu narrowed the page to.
    @Binding var filter: AgentGroups.Filter
    /// Why the threads could not be read, if they could not.
    let error: String?
    /// True until the first answer on a phone that has never listed its agents (a kept list paints at once instead).
    let loading: Bool
    /// Reads the threads again, from Try again or a pull.
    let reload: () async -> Void
    /// The agent whose thread is open; setting it opens that thread (reading its messages first when none are held).
    @Binding var selection: String?
    /// Opens an agent's sheet.
    let details: (String) -> Void
    /// Marks an agent's thread read through its newest message.
    let markRead: (String) -> Void
    /// Opens the legend of the marks.
    let legend: () -> Void

    /// The one left edge of the page: the list's margin, which the Idle header and the rows' avatars sit on with no inset of
    /// their own, the width of the system's large-title margin on this phone (20 pt).
    static let edge = Spacing.x5
    /// How far the Idle section (its header and its rows together) sits inside that edge on both sides.
    static let idleInset = Spacing.x2
    /// The gap above the Idle header, set so the last tile's status line to Idle matches the title to the Now tiles' tops
    /// (which the bar sets, about 24 pt with no inset of the grid's own).
    static let sectionGap = Spacing.x5

    @State private var query = ""
    /// Whether the search field is open; held here so closing it stays closed while the page redraws.
    @State private var searching = false
    /// Whether the search field has the keyboard; tied to `searching` both ways so the close button really closes it.
    @FocusState private var searchFocused: Bool
    /// The agent whose Stop is being asked about.
    @State private var stopping: AgentEntry?
    @Environment(AgentsStore.self) private var agents
    /// Regular beside a split view's detail, where the list keeps the open thread selected; compact rows push.
    @Environment(\.horizontalSizeClass) private var widthClass

    private var split: AgentGroups.Split { AgentGroups.split(entries, filter: filter, matching: query) }

    var body: some View {
        let split = split
        List(selection: widthClass == .regular ? $selection : nil) {
            if let error, !entries.isEmpty {
                ProblemLabel(error)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            if !split.now.isEmpty || (filter == .all && query.isEmpty && !entries.isEmpty) {
                Section { now(split.now) }
            }
            if !split.rest.isEmpty {
                Section { ForEach(split.rest) { row($0) } } header: { listHeader(split.rest.count) }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListHeaderHeight, 0)
        .contentMargins(.top, 0, for: .scrollContent)
        .listSectionSpacing(0)
        .contentMargins(.horizontal, Self.edge, for: .scrollContent)
        .overlay { unavailable(split) }
        .refreshable { await reload() }
        .searchable(text: $query, isPresented: $searching, prompt: "Search agents")
        .searchFocused($searchFocused)
        .searchToolbarBehavior(.minimize)
        .onChange(of: searching) { _, open in if !open { searchFocused = false; query = "" } }
        .onChange(of: searchFocused) { _, focused in if !focused && query.isEmpty { searching = false } }
        .navigationTitle("Agents")
        .toolbarTitleDisplayMode(.inlineLarge)
        .dadiAnimation(Motion.settle, value: split.rest.map(\.id))
        .confirmationDialog("Stop \(stopping?.name ?? "")?", isPresented: Binding { stopping != nil } set: { if !$0 { stopping = nil } }, titleVisibility: .visible) {
            Button("Stop", role: .destructive) {
                if let id = stopping?.id { Task { _ = try? await agents.stop(agentId: id) } }
                stopping = nil
            }
            Button("Keep going", role: .cancel) { stopping = nil }
        } message: {
            Text("Ends the run and its helper tasks.")
        }
        .sensoryFeedback(.caution, trigger: stopping?.id)
    }

    /// The Now grid as one list row, or the quiet tile when nobody is live.
    @ViewBuilder
    private func now(_ tiles: [AgentEntry]) -> some View {
        Group {
            if tiles.isEmpty {
                QuietEmblem()
            } else {
                NowGrid(tiles: tiles, selected: widthClass == .regular ? selection : nil, open: { selection = $0 }, details: details, markRead: markRead, legend: legend, stop: { stopping = $0 })
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .selectionDisabled()
    }

    /// "Idle" with how many are listed under it, the count in the same text style.
    private func listHeader(_ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
            Text("Idle").font(.title2.weight(.bold)).foregroundStyle(.primary)
            Text("\(count)").font(.title2.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: Self.sectionGap, leading: Self.idleInset, bottom: Spacing.x2, trailing: Self.idleInset))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// The failed, empty and no-match states, as the system draws them.
    @ViewBuilder
    private func unavailable(_ split: AgentGroups.Split) -> some View {
        if loading, entries.isEmpty {
            ProgressView().controlSize(.large)
        } else if let error, entries.isEmpty {
            ContentUnavailableView {
                Label("Agents could not be read", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await reload() } }
                    .buttonStyle(.borderedProminent)
            }
        } else if entries.isEmpty {
            ContentUnavailableView {
                Label { Text("No agents yet") } icon: { Image("AgentMark") }
            } description: {
                Text("Tell Dadi what you need. It lands with the agent who owns it, and its thread opens.")
            }
        } else if split.now.isEmpty, split.rest.isEmpty, !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if split.now.isEmpty, split.rest.isEmpty {
            ContentUnavailableView {
                Label("No \(filter.rawValue.lowercased()) agents", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No agent is \(filter.rawValue.lowercased()) right now.")
            } actions: {
                Button("Show all") { filter = .all }
            }
        }
    }

    private func row(_ entry: AgentEntry) -> some View {
        AgentRow(entry: entry)
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Color.primary.opacity(0.08))
            .listRowInsets(EdgeInsets(top: Spacing.x2, leading: Self.idleInset, bottom: Spacing.x2, trailing: Self.idleInset))
            .swipeActions(edge: .trailing) {
                Button { details(entry.id) } label: { Label("Details", systemImage: "info.circle") }
                    .tint(.gray)
            }
            .contextMenu {
                AgentHoldMenu(entry: entry, open: { selection = $0 }, details: details, markRead: markRead, stop: { stopping = $0 })
            } preview: { PresencePeek(entry: entry) }
    }
}
