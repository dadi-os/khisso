import SwiftUI

/// One plan on the Month agenda: its start on the time column, a spine dot, its title and its fact; sage-filled with the
/// time left and a progress hairline while it is on, muted once ended or declined.
struct PlanRow: View {
    let plan: Plan
    let current: Bool
    let state: TimeState
    let now: Date
    let timeColumn: CGFloat
    let actions: PlannerActions

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let end = plan.endAt ?? plan.startAt
        let look = PlanCardLook(plan, state: state)
        if typeSize.isAccessibilitySize {
            stacked(end: end, look: look)
        } else {
            row(end: end, look: look)
        }
    }

    /// At accessibility text sizes the time column cannot hold a time, so the time sits over the title in a card that grows.
    private func stacked(end: Date, look: PlanCardLook) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(plan.allDay ? "All day" : Phrase.clock(plan.startAt)).font(.caption.monospacedDigit()).foregroundStyle(.inkMuted)
            Text(plan.title).font(.headline).foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink).strikethrough(look.struck).multilineTextAlignment(.leading)
            Text(fact(end: end, caption: look.caption)).font(.caption).foregroundStyle(current || look.check ? Color.sageDeep : .inkMuted).multilineTextAlignment(.leading)
        }
        .padding(Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .planCardSurface(look, radius: 16)
        .contentShape(.rect)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 16, style: .continuous))
        .contextMenu { PlanMenu(plan: plan, actions: actions) }
    }

    private func row(end: Date, look: PlanCardLook) -> some View {
        HStack(spacing: 0) {
            Text(plan.allDay ? "All day" : Phrase.clock(plan.startAt))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.inkMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: timeColumn - 8, alignment: .trailing)
                .padding(.trailing, Spacing.x2)
            ZStack {
                Hairline(axis: .vertical)
                if look.check {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep).padding(2).background(Color.slabAttended, in: .circle)
                } else {
                    Circle().fill(current ? Color.sageDeep : plan.tone).frame(width: 7, height: 7)
                }
            }
            .frame(width: 12)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Spacing.x1) {
                    Text(plan.title).font(.subheadline.weight(.semibold)).foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink).strikethrough(look.struck).lineLimit(1)
                    if meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint) }
                }
                Text(fact(end: end, caption: look.caption)).font(.caption.weight(look.check ? .semibold : .regular)).foregroundStyle(current || look.check ? Color.sageDeep : .inkMuted).lineLimit(1)
            }
            .padding(.leading, Spacing.x3)
            Spacer(minLength: 0)
        }
        .padding(.trailing, Spacing.x2)
        .frame(height: current ? WidgetLogic.currentHeight : WidgetLogic.planHeight)
        .overlay(alignment: .bottomLeading) {
            if current && !look.check {
                let total = end.timeIntervalSince(plan.startAt)
                GeometryReader { bar in
                    Rectangle().fill(Color.sageDeep).frame(width: bar.size.width * min(1, max(0, now.timeIntervalSince(plan.startAt) / max(total, 1))), height: 2)
                }
                .frame(height: 2)
            }
        }
        .clipShape(.rect(cornerRadius: Radius.chip, style: .continuous))
        .planCardSurface(rowLook(look), radius: 12)
        .contentShape(.rect)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
        .contextMenu { PlanMenu(plan: plan, actions: actions) }
        .accessibilityElement(children: .combine)
    }

    /// Quiet rows (upcoming, past) draw no card: only a plan on now, attended, missed or declined has a surface.
    private func rowLook(_ look: PlanCardLook) -> PlanCardLook {
        switch PlanCardState.of(plan, state: state) {
        case .upcoming, .past: PlanCardLook.row(ended: state == .past)
        default: look
        }
    }

    /// "12 min left · Wells Hall room B115" while on, otherwise "54 min · Wells Hall room B115"; Declined in place of the
    /// duration for a plan Ankur declined, and Ankur's answer first once he gave one.
    private func fact(end: Date, caption: String?) -> String {
        let length = caption ?? (plan.declined ? "Declined" : plan.allDay ? nil : current ? "\(Phrase.duration(end.timeIntervalSince(now))) left" : Phrase.duration(end.timeIntervalSince(plan.startAt)))
        let place = plan.place.map { place in place.room.map { "\(place.title) room \($0)" } ?? place.title }
        return [length, place].compactMap { $0 }.joined(separator: " · ")
    }
}
