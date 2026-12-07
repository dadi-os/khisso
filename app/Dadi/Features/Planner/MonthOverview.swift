import SwiftUI

/// MonthOverview is one month as a Monday-first grid of six weeks (every month the same height, so the months page without
/// a jump), for Go to date: each day its number over the rail's marks, the chosen day
/// on a glass slab, today in the accent ink, and the neighbouring months' days quiet. A tap chooses a day.
struct MonthOverview: View {
    let model: PlannerModel
    /// The first day of the month shown.
    let month: Date

    var body: some View {
        let calendar = model.clock.calendar
        let grid = PlannerLayout.monthGrid(month, calendar: calendar)
        let days = (0..<42).compactMap { offset in grid.first.flatMap { calendar.date(byAdding: .day, value: offset, to: $0) } }
        let marks = model.marks(for: days)
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        VStack(spacing: Spacing.x1) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { date in
                    Text(date.formatted(style.weekday(.narrow)))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(days[start..<min(start + 7, days.count)], id: \.self) { date in
                        cell(date, mark: marks[date] ?? DateMark(), inMonth: calendar.isDate(date, equalTo: month, toGranularity: .month), style: style)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .dadiAnimation(Motion.snap, value: model.day)
    }

    private func cell(_ date: Date, mark: DateMark, inMonth: Bool, style: Date.FormatStyle) -> some View {
        let chosen = date == model.day
        let today = date == model.clock.today
        let shape = RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
        return Button { model.show(date) } label: {
            VStack(spacing: 3) {
                Text(date.formatted(style.day()))
                    .font(.callout.weight(today || chosen ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(today ? Color.sageDeep : inMonth ? .ink : .inkFaint)
                DayDots(mark: mark).opacity(inMonth ? 1 : 0.5)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background {
                if chosen { Color.clear.glassEffect(.regular.tint(Color.sage.opacity(0.18)), in: shape) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(style.weekday(.wide).month(.wide).day()) + (today ? ", today" : "") + mark.spoken)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
