import SwiftUI

/// The sticky header and grid of one week, made fresh for each week so its scroll positions start where they should:
/// the day columns on today (or the first day) and the hours on the hour before the earliest plan. Floating, with no
/// container and no vertical rules: day headings and bridging all-day lines pinned over a grid that scrolls under them,
/// slab blocks, at most two lanes per overlap with "+N" for the rest, and a static now line.
struct WeekBody: View {
    let days: [Date]
    let plans: [Plan]
    let lists: [String: [PlanTask]]
    let actions: PlannerActions
    /// Moves the week by this many weeks.
    let page: (Int) -> Void

    @State private var vertical: ScrollPosition
    @State private var pageWidth: CGFloat = 390
    private let clusters: [[WeekCluster]]
    private let lanes: [[(plan: Plan, columns: ClosedRange<Int>)]]
    /// The shared time axis: long stretches free in every column fold, as in the Day.
    private let timeAxis: TimeAxis

    private typealias M = WeekMetrics

    init(days: [Date], plans: [Plan], lists: [String: [PlanTask]], actions: PlannerActions, page: @escaping (Int) -> Void) {
        self.days = days
        self.plans = plans
        self.lists = lists
        self.actions = actions
        self.page = page
        let segments = days.map { PlannerLayout.segments(PlanFilter.grid(plans), on: $0, minimum: 26) }
        clusters = segments.map(WeekLayout.clusters)
        lanes = PlanFilter.spanLanes(plans, in: days)
        let thisWeek = days.contains { Calendar.current.isDateInToday($0) }
        let thisNow = thisWeek ? PlannerLayout.minute(of: .now) : nil
        timeAxis = TimeAxis(segments: segments.flatMap { $0 }, nowMinute: thisNow, scale: M.scale, inset: 0)
        let top = M.opening(starts: segments.flatMap { $0 }.map(\.startMin), nowMinute: thisWeek ? PlannerLayout.minute(of: .now) : nil)
        _vertical = State(initialValue: ScrollPosition(y: timeAxis.y(top)))
    }

    private var column: CGFloat { M.column(pageWidth: pageWidth) }
    private var overflow: Bool { lanes.count > M.maxBarRows }
    private var header: CGFloat { M.headerHeight(rows: lanes.count, overflow: overflow) }
    private var gridHeight: CGFloat { timeAxis.height + M.bottomPad }

    var body: some View {
        let header = header
        ZStack(alignment: .top) {
            ScrollView {
                HStack(alignment: .top, spacing: M.gutter) {
                    axis
                    grid
                }
                .padding(.top, header)
                .padding(.horizontal, M.cardPad)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, Spacing.x8 + Spacing.x6, for: .scrollContent)
            .scrollPosition($vertical)
            .mask {
                VStack(spacing: 0) {
                    Color.clear.frame(height: header - M.fade)
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: M.fade)
                    Color.black
                }
            }
            pinned
        }
        .denseDynamicType()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
    }

    private func badge(_ day: Date, now: Date) -> DayBadge? {
        lists[TaskLogic.key(day)].map { TaskLogic.dayBadge(actions.ticker.shown($0), on: day, now: now) }
    }

    /// The day headings, the all-day text and "+N more", floating over the grid.
    private var pinned: some View {
        let now = Date.now
        let column = column
        return HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 0) {
                weekArrow("chevron.left", label: "Previous week", by: -1)
                weekArrow("chevron.right", label: "Next week", by: 1)
            }
            .frame(width: M.cardPad + M.axis + M.gutter, height: M.headerTop + M.dayHead, alignment: .trailing)
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: header)
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(days.enumerated()), id: \.element) { index, day in
                            dayHeading(day, now: now, column: column).frame(width: column).offset(x: column * CGFloat(index))
                        }
                        ForEach(Array(lanes.prefix(M.maxBarRows).enumerated()), id: \.offset) { row, lane in
                            ForEach(lane, id: \.plan.id) { entry in
                                bar(entry.plan, columns: entry.columns, column: column)
                                    .offset(x: column * CGFloat(entry.columns.lowerBound), y: M.headerTop + M.dayHead + M.bubbleGap + CGFloat(row) * (M.barRow + M.barGap))
                            }
                        }
                    }
                    .frame(width: column * CGFloat(days.count), alignment: .topLeading)
                }
                .clipped()
                .padding(.trailing, M.cardPad)
        }
        .overlay(alignment: .bottomTrailing) {
            if overflow, let first = lanes.dropFirst(M.maxBarRows).flatMap({ $0 }).map(\.columns.lowerBound).min() {
                let hidden = lanes.dropFirst(M.maxBarRows).reduce(0) { $0 + $1.count }
                Button { actions.sheet = .day(days[first]) } label: {
                    Text("+\(hidden) more").font(.caption).foregroundStyle(.inkMuted).frame(height: M.moreRow).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, M.blockInset + M.cardPad)
                .padding(.bottom, M.headerBottom)
            }
        }
        .frame(height: header, alignment: .top)
    }

    private func weekArrow(_ symbol: String, label: String, by weeks: Int) -> some View {
        Button { page(weeks) } label: {
            Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(.inkMuted).frame(width: 24, height: M.dayHead).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// A day's heading over its column: the weekday small over a large numeral (ringed for today, quiet once past) with a
    /// task dot and count beside it, red while one is urgent, a check once all are done.
    private func dayHeading(_ day: Date, now: Date, column: CGFloat) -> some View {
        let today = Calendar.current.isDateInToday(day)
        let past = day < Calendar.current.startOfDay(for: now)
        let tasks = badge(day, now: now)
        let ink: Color = today ? .sageDeep : past ? .inkMuted : .ink
        return HStack(spacing: Spacing.x2) {
            VStack(spacing: 0) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased()).font(.caption2.weight(.semibold)).tracking(1.2).foregroundStyle(.inkMuted)
                Text(day, format: .dateTime.day()).font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(ink)
            }
            .padding(.horizontal, Spacing.x2)
            .background { if today { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.sageDeep.opacity(0.55), lineWidth: 1.5) } }
            if let tasks, tasks.open > 0 || tasks.allDone {
                HStack(spacing: Spacing.x1) {
                    if tasks.open == 0 {
                        Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
                    } else {
                        Circle().fill(tasks.urgent ? Color.lateDot : ink.opacity(0.6)).frame(width: 5, height: 5)
                        Text("\(tasks.open)").font(.caption.weight(.medium).monospacedDigit()).foregroundStyle(.inkMuted)
                    }
                }
            }
        }
        .padding(.leading, M.blockInset)
        .padding(.top, M.headerTop)
        .frame(width: column, height: M.headerTop + M.dayHead + M.bubbleGap, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func bar(_ plan: Plan, columns: ClosedRange<Int>, column: CGFloat) -> some View {
        let look = BarLook(plan)
        return Button { actions.sheet = .plan(plan) } label: {
            Text(plan.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(look.ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Spacing.x1)
                .frame(width: column * CGFloat(columns.count) - 2 * M.barMargin, height: M.barRow, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
                .padding(.leading, M.barMargin)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlanFilter.spanRange(plan).map { "\(plan.title), \($0)" } ?? plan.title)
    }

    private func y(_ minute: Int) -> CGFloat { timeAxis.y(minute) }

    /// The hour labels, right-aligned in the 56 pt axis, which stay as the days scroll; the now pill sits in it, and a
    /// label within 28 pt of the line is hidden.
    private var axis: some View {
        let nowY = days.contains { Calendar.current.isDateInToday($0) } ? y(PlannerLayout.minute(of: .now)) : nil
        return ZStack(alignment: .topLeading) {
            ForEach((0...24).filter { !timeAxis.isFolded($0 * 60) }, id: \.self) { hour in
                Text("\(hour % 12 == 0 ? 12 : hour % 12) \(hour % 24 >= 12 ? "PM" : "AM")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.inkMuted)
                    .opacity(nowY.map { abs(y(hour * 60) - $0) < M.nowHides } == true ? 0 : 1)
                    .frame(width: M.axis, alignment: .trailing)
                    .offset(y: y(hour * 60) - 8)
            }
            if let nowY {
                Text(Date.now.formatted(.dateTime.hour().minute()))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.bone)
                    .frame(width: M.nowPill.width, height: M.nowPill.height)
                    .background(Color.sageDeep, in: .capsule)
                    .offset(y: nowY - M.nowPill.height / 2)
            }
        }
        .frame(width: M.axis, height: gridHeight, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let column = column
        return TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            ZStack(alignment: .topLeading) {
                ForEach((0...24).filter { !timeAxis.isFolded($0 * 60) }, id: \.self) { hour in
                    Rectangle().fill(Color.rule.opacity(0.7)).frame(height: 1).offset(y: y(hour * 60))
                }
                ForEach(timeAxis.folds, id: \.start) { fold in
                    Text("Free · \(Phrase.duration(TimeInterval(fold.free) * 60))")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.inkMuted)
                        .frame(width: column * CGFloat(days.count), height: timeAxis.foldHeight, alignment: .center)
                        .offset(y: y(fold.start))
                        .accessibilityElement(children: .combine)
                }
                if days.contains(where: { Calendar.current.isDateInToday($0) }) {
                    let at = y(PlannerLayout.minute(of: now))
                    Rectangle().fill(Color.sageDeep.opacity(0.25)).frame(height: 2).offset(y: at - 1).allowsHitTesting(false)
                }
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.element) { index, day in
                        dayColumn(index, day: day, now: now, column: column)
                    }
                }
            }
            .frame(width: column * CGFloat(days.count), height: gridHeight, alignment: .topLeading)
        }
    }

    private func dayColumn(_ index: Int, day: Date, now: Date, column: CGFloat) -> some View {
        let today = Calendar.current.isDateInToday(day)
        let nextID = today ? PlanTime.nextPlanID(PlanFilter.grid(plans), now: now) : nil
        return ZStack(alignment: .topLeading) {
            if today {
                RoundedRectangle(cornerRadius: M.todayRadius, style: .continuous).fill(Color.sage.opacity(0.07))
            }
            if today {
                Rectangle().fill(Color.sageDeep).frame(height: 2).offset(y: y(PlannerLayout.minute(of: now)) - 1).allowsHitTesting(false)
            }
            ForEach(Array(clusters[index].enumerated()), id: \.offset) { _, cluster in
                ForEach(cluster.placed) { placed in
                    block(placed, state: PlanTime.state(placed.segment.block, now: now, nextID: nextID), column: column)
                }
                if !cluster.folded.isEmpty, let last = cluster.placed.max(by: { $0.segment.startMin < $1.segment.startMin }) {
                    let bottom = y(last.segment.startMin) + blockHeight(last.segment)
                    Button { actions.sheet = .day(day) } label: {
                        Text("+\(cluster.folded.count)").font(.caption2).foregroundStyle(.inkMuted).frame(minWidth: 28, minHeight: 24).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(cluster.folded.count) more: \(cluster.folded.map(\.title).joined(separator: ", "))")
                    .frame(width: column - 2 * M.blockInset, alignment: .trailing)
                    .offset(x: M.blockInset, y: bottom - 24)
                }
            }
        }
        .frame(width: column, height: gridHeight, alignment: .topLeading)
        .id(day)
    }

    private func blockHeight(_ segment: PlannerLayout.Segment) -> CGFloat {
        max(M.blockMinHeight, CGFloat(segment.drawnEndMin - segment.startMin) * M.scale - 4)
    }

    private func block(_ placed: WeekPlaced, state: TimeState, column: CGFloat) -> some View {
        let width = (column - 2 * M.blockInset - CGFloat(placed.lanes - 1) * M.laneGap) / CGFloat(placed.lanes)
        return WeekBlock(plan: placed.segment.block, state: state, width: width, height: blockHeight(placed.segment), lanes: placed.lanes, actions: actions)
            .frame(width: width)
            .offset(x: M.blockInset + CGFloat(placed.lane) * (width + M.laneGap), y: y(placed.segment.startMin) + M.blockTop)
    }
}
