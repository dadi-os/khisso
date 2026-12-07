import SwiftUI

/// TimeBlock is one plan on the timeline, drawn as Thaali draws its plan cards: a round dot in the plan's tone before the
/// title (the accent while it is on, faint once it has ended); a video glyph when it has a call to join; the time range
/// trailing on the title's line; a check once attended and a dashed ring on a past plan whose attendance nobody has
/// answered. Under the title it writes as many lines as its height holds, in Thaali's order: where it stands while it is on
/// or next ("Now · 12 min left"), where it is, the agent that keeps it (its mark and name), where it stands otherwise
/// ("Ended 2h ago · Attended"), its own local time when that differs, and how long it is. Its colour is Ankur's two answers
/// (`PlanCardLook`): bright while nobody has answered, quiet grey once he is going, hatched grey when he is not, sage once
/// attended, light red when he was not there. The plan that is on carries the accent rim and a 2 pt line along its foot
/// that fills as it passes. A short block is the title's line alone, centred. A tap opens the plan; a hold lifts the block
/// with its menu.
struct TimeBlock: View {
    let plan: Plan
    let state: TimeState
    let height: CGFloat
    /// The block shares its row with another, so it has no room for its time range or its lines.
    let narrow: Bool
    let actions: PlannerActions

    /// One line under the title.
    private struct Line: Identifiable {
        let id: String
        let text: String
        /// An SF Symbol before the words.
        var symbol: String?
        /// The agent whose mark stands before the words.
        var agent: String?
        /// Written in the accent: the plan is on or next.
        var live = false
    }

    /// The tone dot before the title, across.
    private static let dot: CGFloat = 7

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @Environment(AgentsStore.self) private var agents

    var body: some View {
        let look = PlanCardLook(plan, state: state)
        let scale = TitleFit.lineScale(size: typeSize)
        let small = height < 30 * scale
        let line = (small ? 14 : 17) * scale
        let row = 15 * scale
        let lines = narrow || small ? [] : Array(self.lines(look).prefix(max(0, Int((height - line - 2 * Spacing.x1) / row))))
        let titleLines = narrow ? max(1, Int((height - 6) / line)) : 1
        let corner = min(Radius.chip, height / 3)
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: corner, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { actions.sheet = .plan($0) }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: narrow ? .top : .center, spacing: Spacing.x2) {
                    if !narrow {
                        Circle().fill(state == .now ? Color.sageDeep : state == .past || plan.declined ? .inkFaint : plan.tone).frame(width: Self.dot, height: Self.dot)
                    }
                    Text(plan.title)
                        .font((small || narrow ? Font.caption : .footnote).weight(state == .now ? .bold : .semibold))
                        .foregroundStyle(look.muted ? Color.inkMuted : .ink)
                        .lineLimit(min(titleLines, 3))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !narrow, meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkMuted) }
                    if !narrow, !small, let end = plan.endAt {
                        Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.inkMuted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    if !narrow { mark(look) }
                }
                .frame(minHeight: narrow ? nil : line)
                ForEach(lines) { item in
                    HStack(spacing: Spacing.x1) {
                        if let agent = item.agent { AgentTile(icon: agents.icon(of: agent), size: 12) }
                        if let symbol = item.symbol { Image(systemName: symbol).font(.caption2) }
                        Text(item.text).font(.caption).lineLimit(1)
                    }
                    .foregroundStyle(item.live ? Color.sageText : .inkMuted)
                    .frame(height: row)
                    .padding(.leading, Self.dot + Spacing.x2)
                }
            }
            .padding(.horizontal, narrow ? Spacing.x1 + 2 : Spacing.x3)
            .padding(.vertical, lines.isEmpty && !narrow ? 0 : Spacing.x1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: lines.isEmpty && !narrow ? .leading : .topLeading)
            .frame(height: height)
            .overlay(alignment: .bottomLeading) { if state == .now, !plan.declined { progress } }
            .planCardSurface(look, radius: corner)
            .clipShape(.rect(cornerRadius: corner, style: .continuous))
            .shadow(color: .black.opacity(look.raised ? 0.06 : 0), radius: 1, y: 1)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken(look))
        }
    }

    /// A check once attended; a dashed ring on a past plan whose attendance nobody has answered.
    @ViewBuilder
    private func mark(_ look: PlanCardLook) -> some View {
        if look.check {
            Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
        } else if state == .past, !plan.declined, plan.attended == nil {
            Circle().strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 11, height: 11)
        }
    }

    /// Every line the block could write, most telling first; its height decides how many it does.
    private func lines(_ look: PlanCardLook) -> [Line] {
        let live = state == .now || state == .next
        let phase = state == .later || plan.declined ? nil : PlanTime.status(plan, now: actions.clock.now, state: state)
        let words = [phase, look.caption].compactMap { $0 }.joined(separator: " · ")
        let standing = words.isEmpty ? [] : [Line(id: "standing", text: words, live: live)]
        var lines = live ? standing : []
        if let place = plan.place, plan.street != nil || place.room != nil || meetingLink(plan) == nil {
            lines.append(Line(id: "place", text: place.room.map { "\(place.title) · room \($0)" } ?? place.title, symbol: "mappin"))
        }
        if let agent = actions.agent(for: plan.owner) { lines.append(Line(id: "agent", text: actions.name(of: agent), agent: agent)) }
        if !live { lines += standing }
        if let there = PlanZone.plannedClock(plan) { lines.append(Line(id: "there", text: there)) }
        if let end = plan.endAt { lines.append(Line(id: "length", text: "\(Phrase.duration(end.timeIntervalSince(plan.startAt))) long")) }
        return lines
    }

    /// The line along the foot of the plan that is on, as wide as the share of it that has passed.
    private var progress: some View {
        let total = plan.endAt.map { $0.timeIntervalSince(plan.startAt) } ?? 0
        let passed = total > 0 ? min(1, max(0, actions.clock.now.timeIntervalSince(plan.startAt) / total)) : 0
        return GeometryReader { box in
            Rectangle().fill(Color.sageDeep).frame(width: box.size.width * passed, height: 2).frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    /// "Study block, 12:35 PM to 2:05 PM, Now · 12 min left, Going, at Wells Hall, kept by Coach".
    private func spoken(_ look: PlanCardLook) -> String {
        let range = plan.endAt.map { "\(Phrase.clock(plan.startAt)) to \(Phrase.clock($0))" } ?? Phrase.clock(plan.startAt)
        let agent = actions.agent(for: plan.owner).map { "kept by \(actions.name(of: $0))" }
        let parts = [plan.title, range, PlanTime.status(plan, now: actions.clock.now, state: state), look.caption, plan.place.map { "at \($0.title)" }, meetingLink(plan) == nil ? nil : "has a call", agent]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}
