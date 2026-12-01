import SwiftUI

/// The week from Monday, what the Planner shows in landscape: seven readable day columns beside a 48 pt hour rail and
/// one shared vertical scroll. Pinned over the grid, plain day headings (weekday over a
/// big numeral, today ringed, past days quiet, a task dot and count) and the all-day and multi-day
/// plans as quiet text over a hairline, continuous across joined days; the rail's corner holds the arrows to the
/// neighbouring weeks. The week's range is the top bar's label. The grid runs at 64 pt an hour, opens one hour before the
/// week's earliest plan and never jumps.
struct WeekView: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    let online: Bool

    @State private var start = PlannerCalendar.monday(of: .now)
    @State private var plans: [Plan] = []
    @State private var lists: [String: [PlanTask]] = [:]
    @State private var loaded = false
    @State private var error: String?
    @State private var readAt: Date?
    @State private var retries = 0

    private var days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    }

    private var title: String {
        guard let last = days.last else { return "" }
        let day = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(start.formatted(day)) – \(last.formatted(day))"
    }

    var body: some View {
        VStack(spacing: Spacing.x2) {
            if !loaded && error == nil {
                WeekSkeleton().padding(.horizontal, Spacing.x5).frame(maxHeight: .infinity, alignment: .top)
            } else if !loaded, let error {
                ErrorCard(service: "Yaad", status: nil, message: error) { retries += 1 }.padding(.horizontal, Spacing.x5).frame(maxHeight: .infinity, alignment: .top)
            } else {
                FeedBanner(online: online, error: error, readAt: readAt).padding(.horizontal, Spacing.x5)
                WeekBody(days: days, plans: actions.shown(plans), lists: lists, actions: actions, page: move(by:))
                    .id(start)
                    .refreshable { await load() }
                    .opacity(online ? 1 : 0.6)
            }
        }
        .preference(key: PlannerLabelKey.self, value: title)
        .task(id: PeriodReload(start: start, change: planner.changes, retry: retries)) { await load() }
        .sensoryFeedback(.pick, trigger: start)
    }

    private func move(by weeks: Int) {
        guard let next = Calendar.current.date(byAdding: .day, value: 7 * weeks, to: start) else { return }
        jump(to: next)
    }

    private func jump(to next: Date) {
        guard next != start else { return }
        withAnimation(Motion.settle) {
            plans = []
            lists = [:]
            loaded = false
            error = nil
            start = next
        }
    }

    private func load() async {
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: start) else { return }
        do {
            async let fetched = planner.plans(from: start, to: end)
            async let tasks = planner.taskLists(for: days)
            let (p, t) = try await (fetched, tasks)
            actions.settle(p)
            actions.ticker.settle()
            withAnimation(Motion.settle) {
                plans = p
                lists = t
            }
            error = nil
            readAt = .now
            loaded = true
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }
}
