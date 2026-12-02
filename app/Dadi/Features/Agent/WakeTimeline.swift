import SwiftUI

/// What the agent has done, as Thaali's popover lists it: the current call (the latest call while a wake runs) over the wakes,
/// newest first, a page at a time with Load earlier. Every wake is a cheap summary row that opens on its own (several may be
/// open); an open wake reads its entries then and only then builds them. It opens on what it last listed and reads again
/// behind it, and again when Hath's event stream reconnects or reports one of its wakes changing. Equatable on its inputs, so
/// the sheet's live updates do not rebuild it.
struct WakeTimeline: View, Equatable {
    @Environment(AgentsStore.self) private var agents
    let agentId: String
    /// Agents' names by id.
    let names: [String: String]
    /// Opens the sheet of an agent a wake names.
    let selectAgent: (String) -> Void
    /// Changes when the wakes must be read again.
    let refresh: Refresh
    /// The agent's reminders, to name the wake one fired.
    let reminders: [Reminder]
    /// All of the running wake's step in flight's thinking seen so far, until the wake ends.
    var thought: HeldThought?

    /// What makes the timeline read again.
    struct Refresh: Hashable {
        /// The Home event stream's connection count.
        let connections: Int
        /// Wake events seen for this agent.
        let wakeChanges: Int
        /// Live bumps while a wake runs (`AgentsStore.wakeLive`), at most one per 400 ms.
        var live = 0
    }

    /// Wakes one page reads.
    static let pageSize = 20

    @State private var wakes: [WakeSummary]?
    @State private var nextBefore: WakeCursor?
    @State private var loadingMore = false
    @State private var error: String?
    /// When the wakes last arrived, for the banner a failed refresh leaves.
    @State private var readAt = Date.now
    @State private var details: [String: WakeDetail]
    @State private var detailErrors: [String: String] = [:]
    /// The wakes Ankur opened, by their own ids; each opens and closes on its own.
    @State private var open: Set<String> = []

    init(agentId: String, names: [String: String], selectAgent: @escaping (String) -> Void, refresh: Refresh, reminders: [Reminder], thought: HeldThought? = nil) {
        self.thought = thought
        self.agentId = agentId
        self.names = names
        self.selectAgent = selectAgent
        self.refresh = refresh
        self.reminders = reminders
        let cache = AgentSheetCache.shared
        _wakes = State(initialValue: cache.wakes[agentId]?.wakes)
        _nextBefore = State(initialValue: cache.wakes[agentId]?.nextBefore)
        _details = State(initialValue: cache.details)
    }

    /// Equal when what it draws is equal; the callbacks are left out, as they do not change what it draws.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.agentId == rhs.agentId && lhs.names == rhs.names && lhs.refresh == rhs.refresh && lhs.reminders == rhs.reminders && lhs.thought == rhs.thought
    }

    private var runningId: String? { wakes?.first.flatMap { $0.outcome == .running ? $0.id : nil } }
    private var currentCall: CurrentCall? { runningId.flatMap { details[$0] }.flatMap { WakeFormat.currentCall($0.entries) } }

    var body: some View {
        PopoverCard(title: "Wakes") {
            if let call = currentCall {
                PopoverFact(label: "Current call", hint: call.running ? "running" : nil, wrap: true) {
                    Text(call.target.isEmpty ? call.name : "\(call.name) \(call.target)")
                }
            }
            list
        }
        .task(id: refresh) {
            await loadFirst()
            await loadDetails(open.union([runningId].compactMap { $0 }))
        }
    }

    @ViewBuilder
    private var list: some View {
        if let wakes {
            if error != nil { StaleBanner(since: readAt) }
            if wakes.isEmpty {
                Text("No wakes yet").font(.footnote).foregroundStyle(.inkMuted).frame(minHeight: 44)
            } else {
                TimelineView(.everyMinute) { context in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(wakes) { wake in
                            row(wake, now: context.date)
                            if wake.id != wakes.last?.id { Hairline() }
                        }
                    }
                }
                if nextBefore != nil {
                    Button { Task { await loadMore() } } label: {
                        Text(loadingMore ? "Loading…" : "Load earlier").font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.sageDeep)
                    .disabled(loadingMore)
                }
            }
        } else if let error {
            ErrorCard(service: "Hath", status: nil, message: "Could not read the wakes: \(error)") { Task { await loadFirst() } }
                .padding(.bottom, Spacing.x2)
        } else {
            SkeletonRows(count: 3, height: 44).padding(.vertical, Spacing.x1)
        }
    }

    private func row(_ wake: WakeSummary, now: Date) -> some View {
        WakeRow(wake: wake, reason: WakeFormat.reasonText(wake.reason, reminders: reminders, agentId: agentId) { names[$0] ?? $0 }, open: open.contains(wake.id), now: now) {
            if open.remove(wake.id) == nil {
                open.insert(wake.id)
                if details[wake.id] == nil { Task { await loadDetails([wake.id]) } }
            }
        } content: {
            WakeBody(wake: wake, entries: details[wake.id]?.entries, error: detailErrors[wake.id], names: names, thought: thought?.wakeId == wake.id ? thought : nil, selectAgent: selectAgent) {
                Task { await loadDetails([wake.id]) }
            }
            .equatable()
        }
    }

    /// Reads the newest page, keeping the older wakes already loaded below it.
    private func loadFirst() async {
        do {
            let page = try await agents.wakes(agentId: agentId, limit: Self.pageSize)
            if wakes == nil { nextBefore = page.nextBefore }
            wakes = Self.merged(wakes ?? [], with: page.wakes)
            error = nil
            readAt = .now
            remember()
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard let cursor = nextBefore, !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        do {
            let page = try await agents.wakes(agentId: agentId, limit: Self.pageSize, before: cursor)
            let held = Set((wakes ?? []).map(\.id))
            wakes = (wakes ?? []) + page.wakes.filter { !held.contains($0.id) }
            nextBefore = page.nextBefore
            remember()
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadDetails(_ ids: Set<String>) async {
        for id in ids {
            do {
                let detail = try await agents.wake(agentId: agentId, wakeId: id)
                details[id] = detail
                if let inFlight = detail.inFlight { agents.seedThought(agentId: agentId, wakeId: id, inFlight: inFlight) }
                detailErrors[id] = nil
                AgentSheetCache.shared.keep(detail, for: id)
            } catch is CancellationError {
                return
            } catch {
                detailErrors[id] = error.localizedDescription
            }
        }
    }

    private func remember() {
        AgentSheetCache.shared.wakes[agentId] = AgentSheetCache.Wakes(wakes: wakes ?? [], nextBefore: nextBefore)
    }

    /// The newest page `fresh` over the wakes already `held`: every fresh wake, then each held one older than the oldest fresh wake.
    nonisolated static func merged(_ held: [WakeSummary], with fresh: [WakeSummary]) -> [WakeSummary] {
        guard let oldest = fresh.last else { return held }
        return fresh + held.filter { $0.startedAt < oldest.startedAt }
    }
}
