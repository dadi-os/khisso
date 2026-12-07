import SwiftUI

/// DayColumn is one day's page of the timeline: its own hour lines (so the whole day, lines and all, moves with a sideways
/// swipe while the hour labels stay as the axis), its timed plans as blocks sized to their length, overlapping ones side by
/// side, and on today the needle. VoiceOver reads the blocks in time order with the needle among them. While the day's plans
/// have not been read it shows quiet stand-in slabs.
struct DayColumn: View {
    let model: PlannerModel
    /// Local midnight of the day.
    let date: Date
    let metrics: TimelineMetrics
    /// A double tap on open time, with where it fell down the day.
    let resetScale: (CGFloat) -> Void

    /// Room between the blocks and the page's trailing edge.
    private static let trailing = Spacing.x4

    var body: some View {
        let day = model.snapshot(of: date)
        let calendar = model.clock.calendar
        let waiting = !(model.covered?.contains(date) ?? false)
        GeometryReader { proxy in
            let lane = max(0, proxy.size.width - Self.trailing)
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(.rect)
                    .gesture(SpatialTapGesture(count: 2).onEnded { resetScale($0.location.y) })
                    .accessibilityHidden(true)
                Path { path in
                    for hour in 0...24 {
                        path.move(to: CGPoint(x: 0, y: metrics.y(hour * 60)))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: metrics.y(hour * 60)))
                    }
                }
                .stroke(Color.rule, lineWidth: 0.5)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                if waiting { skeleton(width: lane) }
                ForEach(PlannerLayout.segments(day.segments.map(\.block), on: date, minimum: metrics.minimumMinutes, calendar: calendar)) { segment in
                    let width = lane / CGFloat(segment.lanes)
                    let height = max(TimelineMetrics.minimumBlock, CGFloat(segment.drawnEndMin - segment.startMin) * metrics.hour / 60) - 2
                    TimeBlock(plan: segment.block, state: day.state(of: segment.block), height: height, narrow: segment.lanes > 1, actions: model.actions)
                        .frame(width: max(0, width - 4), height: height)
                        .offset(x: width * CGFloat(segment.lane), y: metrics.y(segment.startMin) + 1)
                        .accessibilitySortPriority(Double(2000 - segment.startMin))
                }
                if day.isToday {
                    let minute = PlannerLayout.minute(of: day.now, calendar: calendar)
                    Needle(words: day.needleWords(calendar: calendar))
                        .frame(width: proxy.size.width)
                        .offset(y: metrics.y(minute) - 1)
                        .accessibilitySortPriority(Double(2000 - minute) - 0.5)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(date.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).month(.wide).day()))
    }

    /// Three slabs where a morning, a midday and an afternoon plan might be.
    private func skeleton(width: CGFloat) -> some View {
        ForEach([(9 * 60, 75), (12 * 60 + 30, 50), (15 * 60, 90)], id: \.0) { start, length in
            SkeletonBar(radius: Radius.chip)
                .frame(width: max(0, width - 4), height: CGFloat(length) * metrics.hour / 60)
                .offset(y: metrics.y(start))
        }
    }
}

/// Needle is the current time across today's page: a 2 pt accent line. It is the one thing on the timeline VoiceOver hears
/// about now and next ("Now, 1:05 PM. Study block until 2:05 PM. Next, CSE 335 lab at 2:30 PM").
struct Needle: View {
    /// What VoiceOver says for it.
    let words: String

    var body: some View {
        Rectangle()
            .fill(Color.sageDeep)
            .frame(height: 2)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(words)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// NeedleTab is the needle's time, on a small accent tab in the hour gutter.
struct NeedleTab: View {
    let now: Date
    let calendar: Calendar

    /// The tab's height.
    static let height: CGFloat = 22

    var body: some View {
        Text(Phrase.clock(now, calendar: calendar))
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(Color.bone)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.x1)
            .frame(minWidth: TimelineMetrics.gutter - Spacing.x1, minHeight: Self.height)
            .background(Color.sageDeep, in: .rect(cornerRadius: 6, style: .continuous))
            .padding(.leading, Spacing.x1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
