import SwiftUI

/// GoToDate is the Planner's month at a glance, as a fitted popover closed with a swipe down: a month with the rail's marks on
/// its days, a Today button, and the chosen day in a line ("3 plans · 2 h free · 2 due"). A tap chooses a day and the page behind
/// turns to it, so several days can be looked at before the popover is swiped away.
struct GoToDate: View {
    let model: PlannerModel

    /// The first day of the month shown.
    @State private var month: Date

    init(model: PlannerModel) {
        self.model = model
        _month = State(initialValue: Self.monthStart(model.day, calendar: model.clock.calendar))
    }

    /// The first day of the month holding `date`.
    static func monthStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? calendar.startOfDay(for: date)
    }

    var body: some View {
        let calendar = model.clock.calendar
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                bar(style)
                MonthOverview(model: model, month: month)
                chosen(style)
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: month) { await model.browse(month: month) }
        .onChange(of: model.day) { _, day in
            let start = Self.monthStart(day, calendar: calendar)
            if start != month { month = start }
        }
        .onDisappear { model.endBrowsing() }
        .sensoryFeedback(.pick, trigger: model.day)
        .popoverPresentation()
    }

    /// The month's name between the buttons that turn it, and Today.
    private func bar(_ style: Date.FormatStyle) -> some View {
        HStack(spacing: Spacing.x2) {
            Text(month.formatted(style.month(.wide).year()))
                .font(.headline)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("Today") { model.showToday() }
                .fontWeight(.semibold)
                .disabled(model.selection == nil)
            Button { turn(-1) } label: { Label("Previous month", systemImage: "chevron.left").labelStyle(.iconOnly) }
            Button { turn(1) } label: { Label("Next month", systemImage: "chevron.right").labelStyle(.iconOnly) }
        }
        .buttonStyle(.glass)
        .tint(.ink)
    }

    /// The chosen day's name over its line.
    private func chosen(_ style: Date.FormatStyle) -> some View {
        let day = model.shown
        return PopoverCard {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.day.formatted(style.weekday(.wide).month(.wide).day()) + (day.isToday ? " · Today" : ""))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.ink)
                Text(day.summary ?? "Nothing planned")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.inkMuted)
            }
            .padding(.vertical, Spacing.x3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func turn(_ months: Int) {
        guard let next = model.clock.calendar.date(byAdding: .month, value: months, to: month) else { return }
        month = next
    }
}
