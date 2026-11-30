import SwiftUI

/// Agents, as a Now grid over a list: the agents that are working, waiting, have unread replies or leave something open as
/// glass tiles (Now), then every other active agent in a system list under "Agents" with its last message when it has one.
/// The page is one plain scroll (not a List: a List cell gives all its content one context menu, so tiles could not each be
/// held). A tile or a row opens the agent's thread: beside the list where there is room, pushed where there is not (a thread
/// not read ahead is read before it opens); holding a tile or a row lifts that cell on a card with its menu (Open Thread, Agent Details,
/// Mark as Read, Stop), which replaced the List-only swipe. The title shares the bar with the search button (no filter: Ankur wants Now and Idle always); Talk to Dadi is the
/// tab bar's accessory, not this page.
struct AgentsView: View {
    /// Every active agent, as the stores read them.
    let entries: [AgentEntry]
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
    /// The one gap between blocks: the bar's row to the Now tiles, and the last status line to the Idle header (each tile's
    /// own 4 pt press padding makes both 20 pt to the ink).
    static let sectionGap = Spacing.x4

    @State private var query = ""
    /// Whether the search field is open; held here so closing it stays closed while the page redraws.
    @State private var searching = false
    /// Whether the search field has the keyboard; tied to `searching` both ways so the close button really closes it.
    @FocusState private var searchFocused: Bool
    /// A row's width, which its lifted copy keeps so the hold lifts the row in place.
    @State private var rowWidth: CGFloat = 360
    /// The agent whose Stop is being asked about.
    @State private var stopping: AgentEntry?
    @Environment(AgentsStore.self) private var agents
    /// Regular beside a split view's detail, where the list keeps the open thread selected; compact rows push.
    @Environment(\.horizontalSizeClass) private var widthClass

    private var split: AgentGroups.Split { AgentGroups.split(entries, matching: query) }

    var body: some View {
        let split = split
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let error, !entries.isEmpty {
                    ProblemLabel(error).padding(.bottom, Spacing.x3)
                }
                if !split.now.isEmpty || (query.isEmpty && !entries.isEmpty) {
                    now(split.now)
                }
                if !split.rest.isEmpty {
                    listHeader(split.rest.count)
                    ForEach(Array(split.rest.enumerated()), id: \.element.id) { index, entry in
                        row(entry, last: index == split.rest.count - 1)
                    }
                }
            }
            .padding(.horizontal, Self.edge)
            .padding(.top, Self.sectionGap)
            .padding(.bottom, Spacing.x6)
        }
        .overlay { unavailable(split) }
        .refreshable { await reload() }
        .searchable(text: $query, isPresented: $searching, prompt: "Search agents")
        .searchFocused($searchFocused)
        .searchToolbarBehavior(.minimize)
        .onChange(of: searching) { _, open in if !open { searchFocused = false } }
        .onChange(of: searchFocused) { _, focused in if !focused && query.isEmpty { searching = false } }
        .pinnedLeadingTitle("Agents")
        .dadiAnimation(Motion.settle, value: entries.map(\.id))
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

    /// The Now grid, each tile its own tap and hold (a plain grid in the scroll, as Photos lays out its items: a List cell
    /// gives all its content one context menu), or the quiet tile when nobody is live.
    @ViewBuilder
    private func now(_ tiles: [AgentEntry]) -> some View {
        if tiles.isEmpty {
            QuietEmblem()
        } else {
            NowGrid(tiles: tiles, selected: widthClass == .regular ? selection : nil, open: { selection = $0 }, details: details, markRead: markRead, legend: legend, stop: { stopping = $0 })
        }
    }

    /// "Idle" with how many are listed under it, the count in the same text style.
    private func listHeader(_ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
            Text("Idle").font(.title2.weight(.bold)).foregroundStyle(.primary)
            Text("\(count)").font(.title2.weight(.semibold)).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.top, Self.sectionGap)
        .padding(.bottom, Spacing.x2)
        .padding(.horizontal, Self.idleInset)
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
        }
    }

    /// One idle agent: a tap opens its thread, a hold lifts the row itself on a card with its menu; a hairline under it as Thaali's rail rows.
    private func row(_ entry: AgentEntry, last: Bool) -> some View {
        Button { selection = entry.id } label: {
            AgentRow(entry: entry)
                .padding(.vertical, Spacing.x2)
                .padding(.horizontal, Self.idleInset)
                .background(selection == entry.id && widthClass == .regular ? Color.primary.opacity(0.06) : .clear, in: .rect(cornerRadius: Radius.card, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(HeldCellStyle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
        .contextMenu {
            AgentHoldMenu(entry: entry, open: { selection = $0 }, details: details, markRead: markRead, stop: { stopping = $0 })
        } preview: {
            AgentRow(entry: entry).padding(.vertical, Spacing.x2).padding(.horizontal, Self.idleInset).frame(width: rowWidth).liftedCard()
        }
            .overlay(alignment: .bottom) {
                if !last { Hairline().padding(.leading, Self.idleInset + 40 + Spacing.x3).padding(.trailing, Self.idleInset) }
            }
    }
}
