import SwiftUI

/// GoToDate is the Planner's month at a glance, as a fitted popover closed with a swipe down: the months as pages turned with
/// the finger (or the chevrons), each with the rail's marks on its days, a Today button, and the chosen day in a line
/// ("3 plans · 2 h free · 2 due"). A tap chooses a day and the page behind turns to it, so several days can be looked at
/// before the popover is swiped away; turning the months leaves the chosen day as it is.
struct GoToDate: View {
    let model: PlannerModel

    /// The first day of the month shown.
    @State private var month: Date?
    /// Every month the pager reaches, as far as the rail's weeks go.
    @State private var months: [Date]
    @ReducedMotion private var reduced

    /// How many months the pager reaches each way.
    static let reach = 24

    init(model: PlannerModel) {
        self.model = model
        let calendar = model.clock.calendar
        let start = Self.monthStart(model.day, calendar: calendar)
        let centre = Self.monthStart(model.clock.today, calendar: calendar)
        var all = (-Self.reach...Self.reach).compactMap { calendar.date(byAdding: .month, value: $0, to: centre) }
        if !all.contains(start) { all = (all + [start]).sorted() }
        _month = State(initialValue: start)
        _months = State(initialValue: all)
    }

    /// The first day of the month holding `date`.
    static func monthStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? calendar.startOfDay(for: date)
    }

    var body: some View {
        let calendar = model.clock.calendar
        let style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        let shown = month ?? Self.monthStart(model.day, calendar: calendar)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                bar(shown, style: style).padding(.horizontal, Spacing.x5)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(months, id: \.self) { month in
                            MonthOverview(model: model, month: month)
                                .padding(.horizontal, Spacing.x5)
                                .containerRelativeFrame(.horizontal)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                .scrollPosition(id: $month)
                chosen(style).padding(.horizontal, Spacing.x5)
            }
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .task(id: shown) { await model.browse(month: shown) }
        .onChange(of: model.day) { _, day in
            let start = Self.monthStart(day, calendar: calendar)
            if start != shown { turn(to: start) }
        }
        .onDisappear { model.endBrowsing() }
        .sensoryFeedback(.pick, trigger: model.day)
        .popoverPresentation()
    }

    /// The month's name between the buttons that turn it, and Today.
    private func bar(_ shown: Date, style: Date.FormatStyle) -> some View {
        HStack(spacing: Spacing.x2) {
            Text(shown.formatted(style.month(.wide).year()))
                .font(.headline)
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
                .dadiAnimation(Motion.fast, value: shown)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("Today") { model.showToday() }
                .fontWeight(.semibold)
                .disabled(model.selection == nil)
            Button { turn(-1, from: shown) } label: { Label("Previous month", systemImage: "chevron.left").labelStyle(.iconOnly) }
            Button { turn(1, from: shown) } label: { Label("Next month", systemImage: "chevron.right").labelStyle(.iconOnly) }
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

    private func turn(_ step: Int, from shown: Date) {
        guard let next = model.clock.calendar.date(byAdding: .month, value: step, to: shown), months.contains(next) else { return }
        turn(to: next)
    }

    /// Pages to `next`, a month the pager holds.
    private func turn(to next: Date) {
        guard months.contains(next) else { return }
        if reduced { month = next } else { withAnimation(Motion.snap) { month = next } }
    }
}
