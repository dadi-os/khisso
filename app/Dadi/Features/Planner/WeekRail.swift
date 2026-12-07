import SwiftUI

/// WeekRail is the week at the top of the Planner: seven roomy cells from Monday, each a weekday over its date with the day's
/// marks under it. Swiping it pages a week (the system's paging) and the chosen weekday carries over, so the day below
/// follows; a tap chooses a day. The chosen day sits on one glass slab that glides between cells, and today reads in the accent
/// ink. Custom because Apple has no week rail; the paging, glass and text styles are the system's.
struct WeekRail: View {
    let model: PlannerModel
    /// Where the day pager is mid-swipe, which the slab follows.
    let pager: DayPagerTrack

    /// The week the rail has paged to, by its Monday.
    @State private var week: Date?
    /// The Mondays the rail reaches, fixed when it is made so paging never rebuilds it.
    @State private var weeks: [Date]
    /// True while the rail is put back on its week after its width changed (the phone turned), when what the scroll view
    /// reports is not a choice.
    @State private var turning = false
    @ReducedMotion private var reduced

    /// How long the system takes to turn the page to landscape or back.
    nonisolated static let turn: Duration = .milliseconds(450)
    /// How many weeks either side of this one the rail reaches.
    nonisolated static let reach = 104

    init(model: PlannerModel, pager: DayPagerTrack) {
        (self.model, self.pager) = (model, pager)
        _week = State(initialValue: PlannerCalendar.monday(of: model.day, calendar: model.clock.calendar))
        _weeks = State(initialValue: Self.weeks(around: model.clock.today, calendar: model.clock.calendar))
    }

    /// The Monday of every week the rail reaches, around the week holding `now`.
    nonisolated static func weeks(around now: Date, calendar: Calendar = .current) -> [Date] {
        let current = PlannerCalendar.monday(of: now, calendar: calendar)
        return (-reach...reach).compactMap { calendar.date(byAdding: .day, value: 7 * $0, to: current) }
    }

    /// The day of `week` that falls on the same weekday as `day`.
    nonisolated static func day(in week: Date, keeping day: Date, calendar: Calendar = .current) -> Date? {
        let offset = calendar.dateComponents([.day], from: PlannerCalendar.monday(of: day, calendar: calendar), to: calendar.startOfDay(for: day)).day ?? 0
        return calendar.date(byAdding: .day, value: offset, to: week)
    }

    var body: some View {
        let calendar = model.clock.calendar
        let day = model.day
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(weeks, id: \.self) { monday in
                        RailWeek(model: model, monday: monday, pager: pager)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $week)
            .scrollEdgeEffectHidden(true, for: .all)
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                turning = true
                Task { @MainActor in
                    // The scroll view keeps its old offset through a turn; seat the week again as the turn starts and once it has ended.
                    for wait in [Duration.zero, Self.turn] {
                        try? await Task.sleep(for: wait)
                        let monday = PlannerCalendar.monday(of: model.day, calendar: model.clock.calendar)
                        proxy.scrollTo(monday, anchor: .leading)
                        week = monday
                    }
                    turning = false
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: week) { _, paged in
            guard !turning, let paged, paged != PlannerCalendar.monday(of: day, calendar: calendar), let next = Self.day(in: paged, keeping: day, calendar: calendar) else { return }
            model.show(next)
        }
        .onChange(of: day) { _, shown in
            let monday = PlannerCalendar.monday(of: shown, calendar: calendar)
            guard !turning, week != monday else { return }
            let near = week.map { abs($0.timeIntervalSince(monday)) < 8 * 86_400 } ?? false
            if near && !reduced { withAnimation(Motion.snap) { week = monday } } else { week = monday }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Week")
    }
}

/// One week of the rail: seven equal cells.
private struct RailWeek: View {
    let model: PlannerModel
    let monday: Date
    let pager: DayPagerTrack

    @ReducedMotion private var reduced

    var body: some View {
        let calendar = model.clock.calendar
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
        let marks = model.marks(for: days)
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { date in
                cell(date, mark: marks[date] ?? DateMark(), calendar: calendar)
            }
        }
        .background {
            if let offset = calendar.dateComponents([.day], from: monday, to: model.day).day, (0..<7).contains(offset) {
                RailSlab(model: model, pager: pager, weekday: offset)
            }
        }
        .padding(.horizontal, Spacing.x3)
        .animation(reduced ? nil : Motion.snap, value: model.day)
    }

    private func cell(_ date: Date, mark: DateMark, calendar: Calendar) -> some View {
        let chosen = date == model.day
        let today = date == model.clock.today
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        return Button { model.show(date) } label: {
            VStack(spacing: 2) {
                Text(date.formatted(style.weekday(.abbreviated)))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(today ? Color.sageDeep : .inkMuted)
                Text(date.formatted(style.day()))
                    .font(.title3.weight(today || chosen ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(today ? Color.sageDeep : .ink)
                DayDots(mark: mark)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.x2)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(style.weekday(.wide).month(.wide).day()) + (today ? ", today" : "") + mark.spoken)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The glass slab under the chosen day. It follows the day pager: while a finger drags the timeline towards a neighbouring
/// day the slab slides towards that day's cell by the same share, and stops at the week's edge (the rail pages when the day
/// lands in another week). It is the only part of the rail that reads the pager on every frame.
private struct RailSlab: View {
    let model: PlannerModel
    let pager: DayPagerTrack
    /// The chosen day's place in its week, Monday 0.
    let weekday: Int

    var body: some View {
        let ahead = pager.leading.flatMap { model.clock.calendar.dateComponents([.day], from: model.day, to: $0).day }.map { CGFloat($0) + pager.fraction } ?? 0
        let place = min(6, max(0, CGFloat(weekday) + (abs(ahead) <= 1 ? ahead : 0)))
        GeometryReader { box in
            Color.clear
                .glassEffect(.regular.tint(Color.sage.opacity(0.18)), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .frame(width: box.size.width / 7)
                .offset(x: place * box.size.width / 7)
        }
        .accessibilityHidden(true)
    }
}

/// The marks under a day's number, on the rail and in Go to date: a sage dot for plans Ankur keeps, and a second for tasks
/// closing that day, in the late tone when one is past due. The row keeps its height when the day has neither.
struct DayDots: View {
    let mark: DateMark

    var body: some View {
        HStack(spacing: 3) {
            if mark.plans { Circle().fill(Color.sage).frame(width: 5, height: 5) }
            if mark.due > 0 { Circle().fill(mark.late ? Color.lateDot : Color.tide).frame(width: 5, height: 5) }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}
