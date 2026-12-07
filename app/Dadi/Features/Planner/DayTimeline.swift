import SwiftUI

/// TimelineMetrics is the timeline's measure: how tall an hour is at the reader's scale and text size, where a minute sits,
/// and the width of the hour gutter.
struct TimelineMetrics: Equatable {
    /// Points to the hour until Ankur pinches: compact, most of a day on one screen.
    static let defaultHour: CGFloat = 44
    /// The scale's range at the default text size: from a whole day on one screen to a quarter hour that reads comfortably.
    static let range: ClosedRange<CGFloat> = 26...132
    /// The least height a block is drawn at, so its title fits and it can be tapped.
    static let minimumBlock: CGFloat = 20
    /// How much one step of the VoiceOver adjustment changes the scale.
    static let step: CGFloat = 1.3
    /// Width of the hour-label gutter.
    static let gutter: CGFloat = 56
    /// Space above midnight and below the last hour.
    static let pad: CGFloat = 12

    /// Points to the hour.
    let hour: CGFloat

    /// The measure at `size` with `base` points to the hour at the default text size: the hour grows with the text so a
    /// block's lines still fit.
    init(size: DynamicTypeSize, base: CGFloat = TimelineMetrics.defaultHour) {
        hour = base * TitleFit.lineScale(size: size)
    }

    /// `base` held inside the scale's range.
    static func clamped(_ base: CGFloat) -> CGFloat {
        min(max(base, range.lowerBound), range.upperBound)
    }

    /// The least minutes a block is drawn for at this scale, so a short plan keeps its title and its lane.
    var minimumMinutes: Int { Int((Self.minimumBlock / hour * 60).rounded(.up)) }

    /// The minute, with its fraction, at `y`.
    func minute(at y: CGFloat) -> CGFloat { (y - Self.pad) * 60 / hour }

    /// Where `minute` after midnight sits.
    func y(_ minute: Int) -> CGFloat { Self.pad + CGFloat(minute) * hour / 60 }

    /// The scroll offset that keeps `minute` at `y` in the window.
    func offset(keeping minute: CGFloat, at y: CGFloat) -> CGFloat {
        max(0, Self.pad + minute * hour / 60 - y)
    }

    /// The whole day's height.
    var height: CGFloat { y(1440) + Self.pad }

    /// The scroll offset that puts `minute` a third of the way down a window `viewport` tall; the scroll view stops it at its end.
    func offset(showing minute: Int, viewport: CGFloat) -> CGFloat {
        max(0, y(minute) - viewport / 3)
    }
}

/// DayPagerTrack is where the day pager is as a finger drags it: the day at its leading edge, the one coming in, and how far
/// between them it is. Only what moves with the swipe above the hours (the all-day strip) reads it.
@MainActor
@Observable
final class DayPagerTrack {
    private(set) var leading: Date?
    private(set) var trailing: Date?
    /// 0 with `leading` filling the page, towards 1 as `trailing` comes in.
    private(set) var fraction: CGFloat = 0

    /// Writes where the pager is, when it has moved.
    func set(leading: Date, trailing: Date?, fraction: CGFloat) {
        let snapped = abs(fraction) < 0.002 ? 0 : fraction
        guard self.leading != leading || self.trailing != trailing || abs(self.fraction - snapped) > 0.001 else { return }
        (self.leading, self.trailing, self.fraction) = (leading, trailing, snapped)
    }
}

/// A pinch under way: the scale it started from and the time under the fingers, which stays under them.
private struct Pinch {
    let base: CGFloat
    let minute: CGFloat
    let y: CGFloat
}

/// Where the hours are scrolled to, kept out of the view's state so scrolling redraws nothing.
private final class ScrollTrack {
    var y: CGFloat = 0
}

/// DayTimeline is the Planner's one scrolling thing: the 24 hours of the shown day. The hour lines stand still; the days are
/// pages of a system paging scroll view laid over them, so a sideways swipe turns one day with the finger while the same hours
/// stay in view, and a vertical one scrolls the hours. Today carries the needle. Arriving puts now a third of the way down.
/// A pinch stretches or squeezes the hours around the time under the fingers (scrolling and the day swipe wait while it
/// lasts), the scale is remembered, a double tap on open time goes back to the default, and VoiceOver adjusts it on the hours.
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
    /// Where the day pager is between two days, for what moves with it above the hours.
    let pager: DayPagerTrack
    /// Points to the hour at the default text size, as Ankur left it.
    @AppStorage("planner.hourHeight") private var storedHour = Double(TimelineMetrics.defaultHour)
    /// The scale while a pinch moves it; nil at rest.
    @State private var liveHour: CGFloat?
    @State private var pinch: Pinch?
    @State private var track = ScrollTrack()
    /// Bumped when a pinch reaches an end of the range, for the haptic.
    @State private var limitHits = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.landscape) private var landscape
    @ReducedMotion private var reduced

    init(model: PlannerModel, online: Bool, scrollNow: Int, pager: DayPagerTrack, retry: @escaping () -> Void) {
        (self.model, self.online, self.scrollNow, self.retry, self.pager) = (model, online, scrollNow, retry, pager)
        _paged = State(initialValue: model.day)
        _days = State(initialValue: Self.days(around: model.clock.today, calendar: model.clock.calendar))
    }

    /// Every day the pager reaches: the weeks the rail reaches, Monday to Sunday.
    nonisolated static func days(around now: Date, calendar: Calendar = .current) -> [Date] {
        guard let first = WeekRail.weeks(around: now, calendar: calendar).first else { return [] }
        return (0..<(2 * WeekRail.reach + 1) * 7).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    var body: some View {
        let metrics = TimelineMetrics(size: typeSize, base: liveHour ?? TimelineMetrics.clamped(storedHour))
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
                    .accessibilityElement()
                    .accessibilityLabel("Time scale")
                    .accessibilityValue(viewport > 0 ? "About \(Int((viewport / metrics.hour).rounded())) hours on screen" : "")
                    .accessibilityAdjustableAction { direction in
                        rescale(to: (liveHour ?? storedHour) * (direction == .increment ? TimelineMetrics.step : 1 / TimelineMetrics.step), around: viewport / 2, metrics: metrics)
                    }
                    .accessibilityAction(named: "Reset scale") { rescale(to: TimelineMetrics.defaultHour, around: viewport / 2, metrics: metrics) }
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            ForEach(days, id: \.self) { date in
                                DayColumn(model: model, date: date, metrics: metrics) { y in
                                    rescale(to: TimelineMetrics.defaultHour, around: y - track.y, metrics: metrics)
                                }
                                    .containerRelativeFrame(.horizontal)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollIndicators(.hidden)
                    .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
                    .scrollPosition(id: $paged)
                    .scrollDisabled(pinch != nil)
                    .scrollEdgeEffectHidden(true, for: .all)
                    .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.width > 0 ? $0.contentOffset.x / $0.containerSize.width : 0 } action: { _, page in
                        let index = Int(page.rounded(.down))
                        guard days.indices.contains(index) else { return }
                        pager.set(leading: days[index], trailing: days.indices.contains(index + 1) ? days[index + 1] : nil, fraction: page - CGFloat(index))
                    }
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
        .scrollDisabled(pinch != nil)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in track.y = y }
        .simultaneousGesture(pinching(metrics))
        .sensoryFeedback(.touch, trigger: limitHits)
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
    }

    /// The pinch: the hours stretch with the fingers around the time under them, and stop at the ends of the range.
    private func pinching(_ metrics: TimelineMetrics) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.02)
            .onChanged { value in
                let started = pinch ?? Pinch(base: TimelineMetrics.clamped(storedHour), minute: metrics.minute(at: track.y + value.startLocation.y), y: value.startLocation.y)
                if pinch == nil { pinch = started }
                let asked = started.base * value.magnification
                let next = TimelineMetrics.clamped(asked)
                if next != asked, liveHour != next { limitHits += 1 }
                liveHour = next
                position.scrollTo(y: TimelineMetrics(size: typeSize, base: next).offset(keeping: started.minute, at: started.y))
            }
            .onEnded { _ in
                if let liveHour { storedHour = Double(liveHour) }
                (liveHour, pinch) = (nil, nil)
            }
    }

    /// Sets the scale to `base` points an hour, keeping the time at `y` of the window where it is.
    private func rescale(to base: CGFloat, around y: CGFloat, metrics: TimelineMetrics) {
        let next = TimelineMetrics.clamped(base)
        guard next != CGFloat(storedHour) else { return }
        let minute = metrics.minute(at: track.y + y)
        let offset = TimelineMetrics(size: typeSize, base: next).offset(keeping: minute, at: y)
        if reduced {
            storedHour = Double(next)
            position.scrollTo(y: offset)
        } else {
            withAnimation(Motion.settle) {
                storedHour = Double(next)
                position.scrollTo(y: offset)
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

/// The hour labels, the axis that stands still while the days (each with its own hour lines) turn beside it. The label nearest the needle
/// makes room for its tab.
private struct HourLines: View {
    let metrics: TimelineMetrics
    /// The minute of now while today is shown.
    let nowMinute: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(0...24, id: \.self) { hour in
                ZStack(alignment: .topLeading) {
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
    }

    private func label(_ hour: Int) -> String {
        "\(hour % 12 == 0 ? 12 : hour % 12) \(hour % 24 >= 12 ? "PM" : "AM")"
    }
}
