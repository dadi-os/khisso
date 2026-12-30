import SwiftUI

/// Agents, as one list with the unread pinned above it: an agent with replies the owner has not read leaves its row and flies up
/// into the pinned rows (its name and a bubble with the unread count), and flies back into its place in the list once they are read. Nothing else pins: working and
/// waiting agents stay in the list with the idle ones, in the same order, each saying what it is doing on its row. The grid
/// is only there while something is unread (no placeholder), and the list under it has no header. Under Reduce Motion the
/// move is a cross-fade.
/// The page is one plain scroll (not a List: a List cell gives all its content one context menu, so rows could not each be
/// held). A pinned row or a list row opens the agent's thread: beside the list where there is room, pushed where there is not (a thread
/// not read ahead is read before it opens); pinned rows and list rows are HoldCells: a hold lifts that cell on its card with its menu (Open
/// Thread, Agent Details, Mark as Read, Stop), which replaced the List-only swipe. The title shares the bar with the search button (no filter); Talk to Dadi is the
/// tab bar's accessory, not this page.
struct AgentsView: View {
    /// Every active agent, as the stores read them.
    let entries: [AgentEntry]
    /// Why the threads could not be read, if they could not.
    let error: String?
    /// The stores' other failures, one line each over the list (HomeProblems): a stale list, a router failure, a failed Stop.
    var problems: [String] = []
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

    /// The one left edge of the page: the list's margin, the width of the system's large-title margin on this phone (20 pt).
    static let edge = Spacing.x5
    /// How far the list's rows sit inside that edge on both sides.
    static let rowInset = Spacing.x2
    /// The one gap between blocks: the bar's row to the pinned rows, and the pinned rows to the list's first row.
    static let sectionGap = Spacing.x4

    @State private var query = ""
    /// Whether the search field is open; held here so closing it stays closed while the page redraws.
    @State private var searching = false
    /// Whether the search field has the keyboard; tied to `searching` both ways so the close button really closes it.
    @FocusState private var searchFocused: Bool
    /// The agent whose Stop is being asked about.
    @State private var stopping: AgentEntry?
    @Environment(AgentsStore.self) private var agents
    /// Where an agent's pinned row and its list row are matched, so moving between the two is one flight.
    @Namespace private var pins
    @ReducedMotion private var reduceMotion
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
                ForEach(problems, id: \.self) { ProblemLabel($0).padding(.bottom, Spacing.x3) }
                if !split.pinned.isEmpty {
                    ForEach(split.pinned) { entry in
                        cell(entry) { PinnedRow(entry: entry) }
                    }
                    Color.clear.frame(height: split.list.isEmpty ? 0 : Self.sectionGap)
                }
                ForEach(Array(split.list.enumerated()), id: \.element.id) { index, entry in
                    cell(entry, hairline: index < split.list.count - 1) { AgentRow(entry: entry) }
                }
            }
            .padding(.horizontal, Self.edge)
            .padding(.top, Self.sectionGap)
            .padding(.bottom, Spacing.x6)
        }
        .overlay { unavailable(split) }
        .reveals(on: "\(error ?? "")\(problems)")
        .refreshable { await reload() }
        .searchable(text: $query, isPresented: $searching, prompt: "Search agents")
        .searchFocused($searchFocused)
        .searchToolbarBehavior(.minimize)
        .onChange(of: searching) { _, open in if !open { searchFocused = false } }
        .onChange(of: searchFocused) { _, focused in if !focused && query.isEmpty { searching = false } }
        .pinnedLeadingTitle("Agents")
        .dadiAnimation(Motion.reflow, value: "\(entries.map(\.id))\(split.pinned.map(\.id))")
        .confirmationDialog("Stop \(stopping?.name ?? "")?", isPresented: Binding { stopping != nil } set: { if !$0 { stopping = nil } }, titleVisibility: .visible) {
            Button("Stop", role: .destructive) {
                if let id = stopping?.id { Task { await agents.stop(agentId: id) } }
                stopping = nil
            }
            Button("Keep going", role: .cancel) { stopping = nil }
        } message: {
            Text("Stops its work and its helper tasks.")
        }
        .sensoryFeedback(.caution, trigger: stopping?.id)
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
        } else if split.pinned.isEmpty, split.list.isEmpty, !query.isEmpty {
            ContentUnavailableView.search(text: query)
        }
    }

    /// One agent as a HoldCell: a tap opens its thread, a hold lifts the row on its card with its menu; an optional hairline under
    /// it, as Thaali's rail rows. The pinned and the listed row share it, matched by agent so a pin flies between them.
    private func cell<Row: View>(_ entry: AgentEntry, hairline: Bool = false, @ViewBuilder row: () -> Row) -> some View {
        HoldCell(action: { selection = entry.id }, menu: AgentHoldMenu.sections(entry, open: { selection = $0 }, details: details, markRead: markRead, stop: { stopping = $0 })) {
            row()
                .padding(.vertical, Spacing.x3)
                .padding(.horizontal, Self.rowInset)
                .background(selection == entry.id && widthClass == .regular ? Color.primary.opacity(0.06) : .clear, in: .rect(cornerRadius: Radius.card, style: .continuous))
        }
        .overlay(alignment: .bottom) {
            if hairline { Hairline().padding(.horizontal, Self.rowInset) }
        }
        .matchedGeometryEffect(id: reduceMotion ? "row \(entry.id)" : entry.id, in: pins, properties: .position)
        .transition(.opacity)
    }
}
