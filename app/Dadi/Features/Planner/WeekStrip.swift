import SwiftUI

/// The days of one week as a strip to tap, one week to a page: swiping it pages through the weeks
/// with a snap and the selected weekday carries over, so the day below follows. Today wears a ring
/// so it is findable from any week; the shown day is filled.
struct WeekStrip: View {
    /// The day shown below the strip.
    let day: Date
    /// Shows `date` below the strip.
    let select: (Date) -> Void
    /// True in landscape, where each day is one line (initial and number) so the strip costs half the height.
    let compact: Bool

    /// The week the strip has paged to, by its Monday.
    @State private var week: Date?

    /// How many weeks either side of this one the strip reaches.
    nonisolated static let reach = 104

    init(day: Date, select: @escaping (Date) -> Void, compact: Bool = false) {
        self.day = day
        self.select = select
        self.compact = compact
        _week = State(initialValue: PlannerCalendar.monday(of: day))
    }

    /// The Monday of every week the strip reaches, around the week holding `now`.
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
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Self.weeks(around: .now), id: \.self) { monday in
                    page(of: monday)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $week)
        .frame(height: compact ? 38 : 66)
        .onChange(of: week) { _, paged in
            guard let paged, paged != PlannerCalendar.monday(of: day), let next = Self.day(in: paged, keeping: day) else { return }
            select(next)
        }
        .onChange(of: day) { _, shown in
            let monday = PlannerCalendar.monday(of: shown)
            if week != monday { withAnimation(Motion.settle) { week = monday } }
        }
        .sensoryFeedback(.pick, trigger: week)
    }

    private func page(of monday: Date) -> some View {
        StripWeek(monday: monday, day: day, compact: compact, select: select)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// One week of the strip: seven day buttons as glass in one container, so the chosen day's tint is one pool of glass
/// that follows the choice. A dot under a day means it holds a plan Ankur keeps. Custom because Apple has no week
/// strip; the glass and text styles are the system's.
private struct StripWeek: View {
    @Environment(PlannerStore.self) private var planner
    let monday: Date
    let day: Date
    let compact: Bool
    let select: (Date) -> Void

    @State private var marked: Set<Date> = []
    private let side: CGFloat = 46

    private var days: [Date] { (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: monday) } }

    var body: some View {
        GlassEffectContainer(spacing: Spacing.x1) {
            HStack(spacing: Spacing.x1) {
                ForEach(days, id: \.self) { cell($0) }
            }
        }
        .task(id: planner.changes) {
            guard let end = Calendar.current.date(byAdding: .day, value: 7, to: monday), let plans = try? await planner.plans(from: monday, to: end) else { return }
            marked = MiniCalendar.marks(plans, days: days)
        }
    }

    private func cell(_ date: Date) -> some View {
        let shown = Calendar.current.isDate(date, inSameDayAs: day)
        let today = Calendar.current.isDateInToday(date)
        let ink: Color = shown ? .white : today ? .sageDeep : .primary
        return Button { select(date) } label: {
            (compact ? AnyLayout(HStackLayout(spacing: Spacing.x1)) : AnyLayout(VStackLayout(spacing: 1))) {
                Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption2.weight(.semibold)).opacity(shown ? 0.85 : 0.6)
                Text(date.formatted(.dateTime.day())).font((compact ? Font.subheadline : .headline).weight(shown || today ? .bold : .medium).monospacedDigit())
            }
            .foregroundStyle(ink)
            .frame(width: compact ? nil : side, height: compact ? 32 : side)
            .frame(maxWidth: compact ? .infinity : nil)
            .overlay(alignment: .bottom) {
                if !compact, marked.contains(Calendar.current.startOfDay(for: date)) {
                    Circle().fill(shown ? Color.white : .sageDeep).frame(width: 4, height: 4).offset(y: 6)
                }
            }
        }
        .buttonStyle(.plain)
        .glassEffect(shown ? .regular.tint(.sageDeep).interactive() : .regular.interactive(), in: compact ? AnyShape(.capsule) : AnyShape(.circle))
        .frame(maxWidth: .infinity)
        .accessibilityLabel((today ? "Today, " : "") + date.formatted(.dateTime.weekday(.wide).month().day()) + (marked.contains(Calendar.current.startOfDay(for: date)) ? ", has plans" : ""))
        .accessibilityAddTraits(shown ? .isSelected : [])
    }
}
