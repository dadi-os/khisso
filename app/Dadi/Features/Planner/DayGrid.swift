import SwiftUI

/// The Day's plans drawn on its folded time axis: hour lines and labels where time is kept, plans as cards sized to their
/// length with overlapping plans side by side, the room between plans named, a glass band where a long free stretch
/// folds away, and today's Now line. Custom because Apple has no day grid; the glass, symbols and text styles are the
/// system's.
struct DayGrid: View {
    let segments: [PlannerLayout.Segment]
    let plans: [Plan]
    let axis: TimeAxis
    let today: Bool
    let now: Date
    let actions: PlannerActions

    /// Width of the hour-label column.
    static let axisWidth: CGFloat = 64
    private static let minimumBlock: CGFloat = 28

    var body: some View {
        let nextID = today ? PlanTime.nextPlanID(PlanFilter.grid(plans), now: now) : nil
        let nowMinute = PlannerLayout.minute(of: now)
        GeometryReader { proxy in
            let lane = proxy.size.width - 40 - Self.axisWidth
            ZStack(alignment: .topLeading) {
                ForEach(0...24, id: \.self) { hour in
                    if !axis.isFolded(hour * 60) {
                        ZStack(alignment: .topLeading) {
                            Hairline().padding(.leading, Self.axisWidth - Spacing.x1)
                            Text(hourLabel(hour))
                                .opacity(today && abs(CGFloat(hour * 60 - nowMinute) * axis.scale) < 28 ? 0 : 1)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.inkMuted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(width: Self.axisWidth - 10, alignment: .trailing)
                                .offset(y: -7)
                        }
                        .offset(y: axis.y(hour * 60))
                    }
                }
                ForEach(axis.folds, id: \.start) { fold in
                    freeBand(fold, width: lane)
                }
                ForEach(PlannerLayout.gaps(segments), id: \.self) { gap in
                    if !axis.folds(gap.startMin, gap.endMin) {
                        Text("Free · \(Phrase.duration(TimeInterval(gap.endMin - gap.startMin) * 60))")
                            .font(.caption2)
                            .foregroundStyle(.inkMuted)
                            .padding(.horizontal, Spacing.x2)
                            .padding(.vertical, 1)
                            .glassEffect(.regular, in: .capsule)
                            .frame(width: lane, height: CGFloat(gap.endMin - gap.startMin) * axis.scale)
                            .offset(x: Self.axisWidth, y: axis.y(gap.startMin))
                            .allowsHitTesting(false)
                    }
                }
                if today {
                    NowLine(origin: 0, scale: axis.scale, axisWidth: Self.axisWidth, span: 1440, inset: axis.inset, place: axis.y)
                }
                ForEach(segments) { segment in
                    let width = lane / CGFloat(segment.lanes)
                    let state = PlanTime.state(segment.block, now: now, nextID: nextID)
                    BlockView(segment: segment, state: state, now: now, height: max(Self.minimumBlock, CGFloat(segment.drawnEndMin - segment.startMin) * axis.scale - 3), width: width - 8, actions: actions)
                        .frame(width: width - 8)
                        .offset(x: Self.axisWidth + width * CGFloat(segment.lane) + 4, y: axis.y(segment.startMin) + 1.5)
                }
            }
            .padding(.horizontal, Spacing.x5)
        }
    }

    /// The band a long free stretch folds into: a dashed rule down the axis column's edge and the stretch's whole time.
    private func freeBand(_ fold: TimeAxis.Fold, width: CGFloat) -> some View {
        HStack(spacing: Spacing.x2) {
            Capsule().fill(.rule).frame(width: 2)
            Text("Free · \(Phrase.duration(TimeInterval(fold.free) * 60))")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.inkMuted)
        }
        .padding(.horizontal, Spacing.x3)
        .frame(width: width, height: axis.foldHeight - Spacing.x2, alignment: .leading)
        .padding(.vertical, Spacing.x1)
        .offset(x: Self.axisWidth, y: axis.y(fold.start))
        .accessibilityElement(children: .combine)
    }

    private func hourLabel(_ hour: Int) -> String {
        "\(hour % 12 == 0 ? 12 : hour % 12) \(hour % 24 >= 12 ? "PM" : "AM")"
    }
}
