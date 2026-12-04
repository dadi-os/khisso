import SwiftUI

/// TimelineMetrics is the timeline's measure: how tall an hour is at the reader's text size, where a minute sits, and the
/// width of the hour gutter.
struct TimelineMetrics: Equatable {
    /// Points to the hour at the default text size.
    static let baseHour: CGFloat = 76
    /// Width of the hour-label gutter.
    static let gutter: CGFloat = 56
    /// Space above midnight and below the last hour.
    static let pad: CGFloat = 12

    /// Points to the hour.
    let hour: CGFloat

    /// The measure at `size`: the hour grows with the text so a block's lines still fit.
    init(size: DynamicTypeSize) {
        hour = (Self.baseHour * TitleFit.lineScale(size: size)).rounded()
    }

    /// Where `minute` after midnight sits.
    func y(_ minute: Int) -> CGFloat { Self.pad + CGFloat(minute) * hour / 60 }

    /// The whole day's height.
    var height: CGFloat { y(1440) + Self.pad }

    /// The scroll offset that puts `minute` a third of the way down a window `viewport` tall; the scroll view stops it at its end.
    func offset(showing minute: Int, viewport: CGFloat) -> CGFloat {
        max(0, y(minute) - viewport / 3)
    }
}

/// DayTimeline is the Planner's one scrolling thing: the 24 hours of the shown day. The hour lines stand still; the days are
/// pages of a system paging scroll view laid over them, so a sideways swipe turns one day with the finger while the same hours
/// stay in view, and a vertical one scrolls the hours. Today carries the needle. Arriving puts now a third of the way down.
struct DayTimeline: View {
    let model: PlannerModel
    /// False while dadi is out of reach: what shows is the last answer, dimmed.
    let online: Bool
    /// Bumped to glide the hours to now.
    let scrollNow: Int
    /// Reads Yaad again after a failed first read.
    let retry: () -> Void

    /// The day the pager rests on.
    @State private var paged: Date?
    /// Every day the pager reaches, fixed when it is made.
    @State private var days: [Date]
    @State private var position = ScrollPosition(y: 0)
    /// The height of the scroll window.
    @State private var viewport: CGFloat = 0
    /// True once the hours have been put at now for the first time.
    @State private var placed = false
    /// True while the pager is put back on its day after its width changed (the phone turned), when what the scroll view
    /// reports is not a choice.
    @State private var turning = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.landscape) private var landscape
    @ReducedMotion private var reduced

    init(model: PlannerModel, online: Bool, scrollNow: Int, retry: @escaping () -> Void) {
        (self.model, self.online, self.scrollNow, self.retry) = (model, online, scrollNow, retry)
        _paged = State(initialValue: model.day)
        _days = State(initialValue: Self.days(around: model.clock.today, calendar: model.clock.calendar))
    }

    /// Every day the pager reaches: the weeks the rail reaches, Monday to Sunday.
    nonisolated static func days(around now: Date, calendar: Calendar = .current) -> [Date] {
        guard let first = WeekRail.weeks(around: now, calendar: calendar).first else { return [] }
        return (0..<(2 * WeekRail.reach + 1) * 7).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    var body: some View {
        let metrics = TimelineMetrics(size: typeSize)
        Group {
            if !model.loaded, let error = model.plansError {
                ErrorCard(service: "Yaad", status: nil, message: error, retry: retry)
                    .padding(.horizontal, Spacing.x5)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                hours(metrics)
            }
        }
        .denseDynamicType()
        .onChange(of: paged) { _, landed in
            if !turning, let landed, landed != model.day { model.show(landed) }
        }
        .onChange(of: model.day) { old, shown in
            guard !turning, paged != shown else { return }
            let step = abs(model.clock.calendar.dateComponents([.day], from: old, to: shown).day ?? 2)
            if step == 1 && !reduced { withAnimation(Motion.snap) { paged = shown } } else { paged = shown }
        }
    }

    private func hours(_ metrics: TimelineMetrics) -> some View {
        let today = model.day == model.clock.today
        let nowMinute = PlannerLayout.minute(of: model.clock.now, calendar: model.clock.calendar)
        return ScrollView {
            ZStack(alignment: .topLeading) {
                HourLines(metrics: metrics, nowMinute: today ? nowMinute : nil)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            ForEach(days, id: \.self) { date in
                                DayColumn(model: model, date: date, metrics: metrics)
                                    .containerRelativeFrame(.horizontal)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                    .scrollPosition(id: $paged)
                    .clipped()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
                        turning = true
                        Task { @MainActor in
                            for wait in [Duration.zero, WeekRail.turn] {
                                try? await Task.sleep(for: wait)
                                proxy.scrollTo(model.day, anchor: .leading)
                                paged = model.day
                            }
                            turning = false
                        }
                    }
                }
                .padding(.leading, TimelineMetrics.gutter)
                if today {
                    NeedleTab(now: model.clock.now, calendar: model.clock.calendar)
                        .offset(y: metrics.y(nowMinute) - NeedleTab.height / 2)
                        .transition(.opacity)
                }
            }
            .frame(height: metrics.height)
            .opacity(online ? 1 : 0.6)
            .animation(reduced ? nil : Motion.fast, value: today)
        }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .contentMargins(.bottom, landscape ? Spacing.x6 : 140, for: .scrollContent)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            viewport = height
            guard !placed, height > 0 else { return }
            placed = true
            Task { @MainActor in toNow(metrics, glide: false) }
        }
        .onChange(of: scrollNow) { toNow(metrics, glide: true) }
        .onAppear { if placed, model.selection == nil { toNow(metrics, glide: false) } }
        .refreshable { await model.reload() }
        .overlay {
            if model.loaded, model.shown.isEmpty {
                Text("Nothing planned")
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Puts now a third of the way down the window.
    private func toNow(_ metrics: TimelineMetrics, glide: Bool) {
        guard viewport > 0 else { return }
        let y = metrics.offset(showing: PlannerLayout.minute(of: model.clock.now, calendar: model.clock.calendar), viewport: viewport)
        if glide && !reduced { withAnimation(Motion.settle) { position.scrollTo(y: y) } } else { position.scrollTo(y: y) }
    }
}

/// The hour labels and one hairline an hour, which stand still while the days turn over them. The label nearest the needle
/// makes room for its tab.
private struct HourLines: View {
    let metrics: TimelineMetrics
    /// The minute of now while today is shown.
    let nowMinute: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0...24, id: \.self) { hour in
                ZStack(alignment: .topLeading) {
                    Hairline().padding(.leading, TimelineMetrics.gutter)
                    Text(label(hour))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: TimelineMetrics.gutter - Spacing.x2, alignment: .trailing)
                        .offset(y: -7)
                        .opacity(nowMinute.map { abs(CGFloat(hour * 60 - $0) * metrics.hour / 60) < NeedleTab.height } == true ? 0 : 1)
                }
                .offset(y: metrics.y(hour * 60))
            }
        }
        .accessibilityHidden(true)
    }

    private func label(_ hour: Int) -> String {
        "\(hour % 12 == 0 ? 12 : hour % 12) \(hour % 24 >= 12 ? "PM" : "AM")"
    }
}
