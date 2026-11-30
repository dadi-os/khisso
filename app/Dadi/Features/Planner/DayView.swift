import SwiftUI
import UIKit

/// One day of the Planner: the week strip (its title and date are the top bar's label), the
/// all-day band, and the full-height hour grid of the whole day, 12 AM to 12 AM, scrolling as a fixed layer with
/// the plans overlaid; the Checklist stands pinned under it as a panel with its own scroll. Today opens at the hour
/// 45 minutes before now or the next plan and carries the Now line, with a quiet "Now ↓" control when the line is
/// off screen. A drag across the empty day moves a day once it goes far enough. A plan taps open its sheet.
struct DayView: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    /// False while dadi is out of reach: what shows is the last answer.
    let online: Bool
    let scrollNow: Int
    /// Opens the Checklist, for the past-due button under the day's tasks.
    let showChecklist: () -> Void

    @State private var day: Date
    @State private var plans: [Plan] = []
    @State private var tasks: [PlanTask] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var readAt: Date?
    @State private var retries = 0
    @State private var direction: Edge = .trailing
    @State private var drift: CGFloat = 0
    @State private var position = ScrollPosition(y: 0)
    @State private var scroll = GridScroll()
    @State private var nudge = 0
    @Environment(\.landscape) private var landscape
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Points per minute on the axis: 56 pt an hour, 44 in landscape where the height is the scarce side.
    static let scale: CGFloat = 56.0 / 60
    private var hourScale: CGFloat { landscape ? 44.0 / 60 : Self.scale }
    /// Width of the hour-label column.
    static let axisWidth: CGFloat = DayGrid.axisWidth
    private static let topPad: CGFloat = 12

    /// What the grid's scroll reports: how far it has moved and how tall its window is.
    private struct GridScroll: Equatable {
        var offset: CGFloat = 0
        var height: CGFloat = 0
    }

    /// - Parameters:
    ///   - day: the day shown first; today by default.
    ///   - scrollNow: bumped to bring the day back to today, scrolled to now.
    ///   - showChecklist: opens the Checklist, for the past-due button under the day's tasks.
    init(actions: PlannerActions, online: Bool, day: Date = .now, scrollNow: Int = 0, showChecklist: @escaping () -> Void = {}) {
        self.showChecklist = showChecklist
        self.actions = actions
        self.online = online
        _day = State(initialValue: Calendar.current.startOfDay(for: day))
        self.scrollNow = scrollNow
    }

    var body: some View {
        VStack(spacing: 0) {
            WeekStrip(day: day, select: go(to:), compact: landscape)
                .padding(.horizontal, Spacing.x5)
                .padding(.bottom, Spacing.x2)
            if !landscape, Calendar.current.isDateInToday(day), loaded {
                NowCard(plans: actions.shown(plans), actions: actions)
                    .padding(.horizontal, Spacing.x4)
                    .padding(.bottom, Spacing.x2)
                    .denseDynamicType()
            }
            timeline
                .denseDynamicType()
                .frame(maxHeight: .infinity)
        }
        .preference(key: PlannerLabelKey.self, value: "\(title) · \(day.formatted(.dateTime.month(.abbreviated).day()))")
        .sensoryFeedback(.pick, trigger: day)
        .task(id: Reload(day: day, change: planner.changes, retry: retries)) { await load() }
        .onChange(of: scrollNow) {
            go(to: .now)
            nudge += 1
        }
    }

    private var title: String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInTomorrow(day) { return "Tomorrow" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide))
    }

    private func move(by days: Int) {
        guard let next = Calendar.current.date(byAdding: .day, value: days, to: day) else { return }
        go(to: next)
    }

    /// Shows `date`, sliding in from the side it lies on.
    private func go(to date: Date) {
        let next = Calendar.current.startOfDay(for: date)
        guard next != day else { return }
        direction = next > day ? .trailing : .leading
        withAnimation(Motion.settle) {
            plans = []
            tasks = []
            loaded = false
            error = nil
            day = next
        }
    }

    @ViewBuilder private var timeline: some View {
        if !loaded && error == nil {
            DayTimelineSkeleton().padding(.horizontal, Spacing.x5).frame(maxHeight: .infinity, alignment: .top)
        } else if !loaded, let error {
            ErrorCard(service: "Yaad", status: nil, message: error) { retries += 1 }
                .padding(.horizontal, Spacing.x5)
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: Spacing.x2) {
                FeedBanner(online: online, error: error, readAt: readAt).padding(.horizontal, Spacing.x5)
                AllDayBand(days: [day], plans: PlanFilter.band(actions.shown(plans)), height: landscape ? 26 : 32, axisWidth: Self.axisWidth, actions: actions)
                    .padding(.horizontal, Spacing.x5)
                grid
                    .opacity(online ? 1 : 0.6)
            }
            .offset(x: drift)
            .contentShape(.rect)
            .simultaneousGesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { drag in
                        guard abs(drag.translation.width) > abs(drag.translation.height) * 1.8 else { return }
                        drift = drag.translation.width * 0.22
                    }
                    .onEnded { drag in
                        let dx = drag.translation.width
                        let flung = abs(drag.predictedEndTranslation.width) > 160
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) { drift = 0 }
                        guard abs(dx) > abs(drag.translation.height) * 1.8, abs(dx) > 70 || flung else { return }
                        move(by: dx < 0 ? 1 : -1)
                    }
            )
        }
    }

    /// The day as one scrolling layer: its plans on the folded axis, then what its tasks ask. Today's Now card and the
    /// all-day band stay above it.
    private var grid: some View {
        let shown = actions.shown(plans)
        let segments = PlannerLayout.segments(PlanFilter.grid(shown), on: day)
        let today = Calendar.current.isDateInToday(day)
        let nowMinute = today ? PlannerLayout.minute(of: .now) : nil
        let axis = TimeAxis(segments: segments, nowMinute: nowMinute, scale: hourScale, inset: Self.topPad)
        let opening = PlannerLayout.opening(segments, nowMinute: nowMinute)
        return ScrollView {
            VStack(spacing: 0) {
                if segments.isEmpty {
                    if PlanFilter.band(shown).isEmpty { ContentUnavailableView("Nothing planned", systemImage: "calendar").frame(minHeight: 280) }
                } else if typeSize.isAccessibilitySize {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        DayRiver(segments: segments, plans: shown, today: today, now: context.date, actions: actions)
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        DayGrid(segments: segments, plans: shown, axis: axis, today: today, now: context.date, actions: actions)
                    }
                    .frame(height: axis.height)
                }
                if !landscape { DayDue(tasks: tasks, day: day, actions: actions, showChecklist: showChecklist) }
            }
            .id(day)
            .transition(.push(from: direction))
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .contentMargins(.bottom, landscape ? Spacing.x6 : 140, for: .scrollContent)
        .scrollPosition($position)
        .onScrollGeometryChange(for: GridScroll.self) { GridScroll(offset: $0.contentOffset.y, height: $0.containerSize.height) } action: { _, new in scroll = new }
        .task(id: Positioning(day: day, loaded: loaded, nudge: nudge)) {
            guard loaded else { return }
            try? await Task.sleep(for: .milliseconds(60))
            if typeSize.isAccessibilitySize {
                if let nowMinute, let open = segments.first(where: { $0.endMin > nowMinute }) { position.scrollTo(id: open.id, anchor: .top) } else { position.scrollTo(y: 0) }
                return
            }
            position.scrollTo(y: max(0, axis.y(nowMinute.map { max(0, $0 - 60) } ?? opening) - 6))
        }
        .overlay { if !typeSize.isAccessibilitySize { jump(today: today, axis: axis) } }
        .refreshable { retries += 1 }
    }

    private struct Positioning: Hashable {
        let day: Date
        let loaded: Bool
        let nudge: Int
    }

    /// "Now ↓ 11:15 PM" when today's Now line is off screen.
    @ViewBuilder private func jump(today: Bool, axis: TimeAxis) -> some View {
        if today, scroll.height > 0 {
            let at = axis.y(PlannerLayout.minute(of: .now))
            let below = at > scroll.offset + scroll.height - 12
            let above = at < scroll.offset + 12
            if below || above {
                Button {
                    withAnimation(Motion.settle) { position.scrollTo(y: max(0, at - scroll.height / 2)) }
                } label: {
                    Text("Now \(above ? "↑" : "↓") \(Phrase.clock(.now))").font(.footnote.weight(.medium))
                }
                .buttonStyle(.glass)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: above ? .top : .bottom)
                .padding(Spacing.x2)
            }
        }
    }

    private func load() async {
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: day) else { return }
        do {
            async let fetchedPlans = planner.plans(from: day, to: end)
            async let fetchedTasks = planner.tasks(on: TaskLogic.key(day))
            let (p, t) = try await (fetchedPlans, fetchedTasks)
            actions.settle(p)
            if p != plans || !loaded { withAnimation(Motion.settle) { plans = p } }
            tasks = t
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

/// What makes the Day read again: another day, a change in Yaad, or a retry.
private struct Reload: Hashable {
    let day: Date
    let change: Int
    let retry: Int
}
