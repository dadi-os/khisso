import SwiftUI

/// The strip at the foot of the Someday sheet: a tile for each of the next seven days, which a dragged task is dropped on, or
/// tapped once a row is armed with Schedule, and a date picker for any later day. A hot tile lifts and washes sage under a drag.
struct SomedayDock: View {
    /// The days the strip offers, today first.
    let days: [Date]
    let now: Date
    /// The title of the task waiting for a day, or nil when none is.
    let armedTitle: String?
    /// False while dadi is out of reach: no ask can be sent.
    let enabled: Bool
    /// True in landscape, where the days are a grid of tiles beside the list instead of a strip under it.
    var grid = false
    /// Gives the waiting task this day.
    let pick: (Date) -> Void
    /// Gives the dropped task this day; false when it cannot take one.
    let drop: (String, Date) -> Bool

    @State private var hot: Date?
    @State private var later = Calendar.current.date(byAdding: .day, value: SomedayBoard.stripDays, to: Calendar.current.startOfDay(for: .now)) ?? .now

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            if let hint { Text(hint).font(.footnote).foregroundStyle(.inkMuted).lineLimit(grid ? 4 : 2) }
            if grid {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x2), count: 2), spacing: Spacing.x2) {
                    ForEach(days, id: \.self) { day in tile(day) }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.x2) {
                        ForEach(days, id: \.self) { day in tile(day) }
                    }
                }
            }
            if armedTitle != nil {
                DatePicker("Another date", selection: Binding(get: { later }, set: { later = $0; pick(Calendar.current.startOfDay(for: $0)) }), in: (days.first ?? now)..., displayedComponents: .date)
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
                    .disabled(!enabled)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, SheetLayout.inset)
        .padding(.top, Spacing.x3)
        .padding(.bottom, Spacing.x4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) { if !grid { Hairline() } }
        .background(Color.boneRaised.opacity(0.9))
        .dadiAnimation(Motion.snap, value: armedTitle)
    }

    /// The one line the dock says while it matters: nothing can be scheduled, or which task waits for a day.
    private var hint: String? {
        if !enabled { return "dadi is unreachable, so nothing can be scheduled right now" }
        if let armedTitle { return "Pick a day for “\(armedTitle)”" }
        return nil
    }

    private func tile(_ day: Date) -> some View {
        let words = SomedayBoard.tile(day, now: now)
        let isHot = hot == day
        return Button { if armedTitle != nil, enabled { pick(day) } } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(words.name).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
                Text(words.date).font(.footnote.monospacedDigit()).foregroundStyle(.inkMuted).lineLimit(1)
            }
            .padding(.horizontal, Spacing.x3)
            .frame(width: grid ? nil : 96, height: 64, alignment: .leading)
            .frame(maxWidth: grid ? .infinity : nil, alignment: .leading)
            .background(isHot || armedTitle != nil ? Color.sage.opacity(isHot ? 0.3 : 0.12) : Color.boneRaised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(isHot ? Color.sageDeep : .rule))
            .scaleEffect(isHot ? 1.05 : 1)
            .contentShape(.rect(cornerRadius: Radius.control))
        }
        .buttonStyle(.plain)
        .dropDestination(for: SomedayBoard.Drag.self) { items, _ in
            guard enabled, let task = items.first?.task else { return false }
            return drop(task, day)
        } isTargeted: { targeted in
            hot = targeted ? day : (hot == day ? nil : hot)
        }
        .dadiAnimation(Motion.snap, value: isHot)
        .accessibilityLabel("\(words.name), \(words.date)")
    }
}
