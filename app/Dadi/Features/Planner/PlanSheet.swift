import SwiftUI
import UIKit

/// PlanSheet is a plan's popover, in the app's popover language (Chaavi's item) and closed with a swipe down: the title over
/// when it is and where the clock has it ("Starts in 25 min"), the owner's answer as a chip in the plan card's look (Going, Not
/// going hatched, Attended sage, Didn't attend light red), its reach as a row of glass buttons (message the agent, join the
/// call, directions), its one question (Going | Not going until the plan has ended, Attended | Didn't attend after; each
/// saves directly and the chosen one clears on a second tap), one card of its facts once each (local time, where, the call,
/// course, keeper), and its notes.
struct PlanSheet: View {
    /// The plan as it was opened; what shows is this with the owner's unsaved answer over it.
    let plan: Plan
    let actions: PlannerActions

    @Environment(\.openURL) private var openURL

    var body: some View {
        let plan = actions.shown(plan)
        let now = actions.clock.now
        let agent = actions.agent(for: plan.owner)
        let notes = ([plan.body] + plan.notes.map(\.title)).compactMap { $0 }.filter { !$0.isEmpty }
        ScrollView {
            VStack(spacing: Spacing.x4) {
                PopoverHeader(symbol: plan.allDay ? "calendar" : "clock", title: plan.title, description: "\(planWhen(plan))\n\(Self.standing(plan, now: now))")
                answerChip(plan)
                reach(plan, agent: agent)
                answers(plan, now: now)
                if let failure = actions.answerFailure { ProblemLabel(failure) }
                facts(plan, agent: agent)
                if !notes.isEmpty {
                    PopoverCard(title: "Notes") {
                        ForEach(Array(notes.enumerated()), id: \.offset) { _, text in
                            Text(text).font(.subheadline).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x1)
                        }
                    }
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .dadiAnimation(Motion.settle, value: plan)
        .popoverPresentation()
    }

    /// Where the clock has the plan: "Starts in 25 min", "Now · 12 min left", "Ended 2h ago", "All day". What the owner
    /// answered is the chip's to say, so a plan he is not going to still says when it is.
    static func standing(_ plan: Plan, now: Date, calendar: Calendar = .current) -> String {
        let state: TimeState = plan.ended(now) ? .past : plan.startAt <= now && plan.endAt != nil ? .now : .later
        return PlanTime.status(plan, now: now, state: state, calendar: calendar)
    }

    /// The owner's answer in the plan card's look, under the header; nothing while he has not answered.
    @ViewBuilder
    private func answerChip(_ plan: Plan) -> some View {
        let look = PlanCardLook(PlanCardState.of(plan))
        if let caption = look.caption {
            Label(caption, systemImage: look.check ? "checkmark" : "circle.fill")
                .labelStyle(PickLabel(marked: look.check))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(look.muted ? Color.inkMuted : .ink)
                .padding(.horizontal, Spacing.x3)
                .frame(minHeight: 28)
                .planCardSurface(look, radius: 14)
                .accessibilityLabel(caption)
        }
    }

    @ViewBuilder
    private func facts(_ plan: Plan, agent: String?) -> some View {
        let there = PlanZone.plannedClock(plan)
        let place = plan.place.flatMap { place in plan.street == nil && place.room == nil && meetingLink(plan) != nil ? nil : place }
        let call = meetingLink(plan)
        let course = plan.hub.flatMap { $0.title != plan.title ? $0.title : nil }
        if there != nil || place != nil || call != nil || course != nil || agent != nil {
            PopoverCard(flush: true) {
                if let there { PopoverFact(label: "Local time", wrap: true) { Text(there) }.padding(.horizontal, Spacing.x4) }
                if let place {
                    let line = place.room.map { "\(place.title) · room \($0)" } ?? place.title
                    TapFact(label: "Where", value: plan.street.map { "\(line)\n\($0)" } ?? line, open: Directions.url(to: place), copy: plan.street, copyTitle: "Copy address", hint: "Opens Apple Maps. Hold to copy the address.")
                }
                if let call {
                    TapFact(label: call.service, value: call.host, open: call.url, copy: call.url.absoluteString, copyTitle: "Copy link", hint: "Opens the call. Hold to copy the link.", glyph: "video")
                }
                if let course { PopoverFact(label: "Course") { Text(course) }.padding(.horizontal, Spacing.x4) }
                if let agent { PopoverFact(label: "Kept by") { KeeperName(agent: agent, actions: actions) }.padding(.horizontal, Spacing.x4) }
            }
        }
    }

    /// Message the agent, join the call and directions, as glass buttons under the header; nothing when the plan has none.
    @ViewBuilder
    private func reach(_ plan: Plan, agent: String?) -> some View {
        let call = meetingLink(plan)
        let directions = Directions.url(to: plan.place)
        if agent != nil || call != nil || directions != nil {
            HStack(spacing: Spacing.x4) {
                if agent != nil {
                    Button { actions.messageOwner(plan.owner) } label: { Image(systemName: "bubble.left") }.accessibilityLabel("Message agent")
                }
                if let call {
                    Button { openURL(call.url) } label: { Image(systemName: "video") }.accessibilityLabel("Join call")
                }
                if let directions {
                    Button { openURL(directions) } label: { Image(systemName: "map") }.accessibilityLabel("Directions")
                }
            }
            .planSheetButtons()
        }
    }

    /// The plan's one question: Going | Not going until it has ended, Attended | Didn't attend after.
    @ViewBuilder
    private func answers(_ plan: Plan, now: Date) -> some View {
        Group {
            if plan.ended(now) {
                pair("Attended", "Didn’t attend", chosen: plan.attended, no: .lateLine) { actions.setAttended(plan.attended == $0 ? nil : $0, on: plan) }
            } else {
                pair("Going", "Not going", chosen: plan.rsvp.map { $0 == .yes }, no: .inkFaint) { going in
                    let pick: Rsvp = going ? .yes : .no
                    actions.setGoing(plan.rsvp == pick ? nil : pick, on: plan)
                }
            }
        }
        .controlSize(.large)
    }

    /// Two answers side by side; the chosen one carries a check and its tint (the accent for yes, `no` for no).
    private func pair(_ first: String, _ second: String, chosen: Bool?, no: Color, pick: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: Spacing.x2) {
            ForEach([true, false], id: \.self) { value in
                Button { pick(value) } label: {
                    Label(value ? first : second, systemImage: chosen == value ? "checkmark" : value ? "circle" : "circle.slash")
                        .labelStyle(PickLabel(marked: chosen == value))
                        .fontWeight(.semibold)
                        .foregroundStyle(.ink)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .tint(chosen == value ? (value ? Color.sage : no).opacity(0.35) : nil)
                .accessibilityAddTraits(chosen == value ? .isSelected : [])
                .accessibilityHint(chosen == value ? "Clears your answer" : "")
            }
        }
    }
}

/// A choice button's label: its title, with its check only once it is the chosen answer.
private struct PickLabel: LabelStyle {
    let marked: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.x1) {
            if marked { configuration.icon }
            configuration.title.lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}

/// TapFact is a fact that is its own interaction: a tap opens its URL (Apple Maps for Where, the call), a trailing glyph says
/// so, and a hold lifts the row with its copy action, saying "Copied" in the glyph's place for a moment.
struct TapFact: View {
    let label: String
    let value: String
    let open: URL?
    /// What the hold copies; nil when there is nothing to copy.
    let copy: String?
    let copyTitle: String
    let hint: String
    var glyph = "arrow.up.right"

    @Environment(\.openURL) private var openURL
    @State private var copied = false

    var body: some View {
        HoldCell(action: open.map { url in { openURL(url) } }, corner: Radius.control, menu: [copy.map { text in [HoldItem(title: copyTitle, symbol: "doc.on.doc") { copyToPasteboard(text) }] } ?? []]) {
            HStack(alignment: .center, spacing: Spacing.x2) {
                PopoverFact(label: label, wrap: true, long: true) { Text(value) }
                if open != nil {
                    Group {
                        if copied { Text("Copied").font(.caption.weight(.semibold)) } else { Image(systemName: glyph).font(.caption.weight(.semibold)) }
                    }
                    .foregroundStyle(copied ? Color.sageDeep : .inkMuted)
                    .frame(minWidth: 24, minHeight: 32)
                }
            }
            .padding(.vertical, Spacing.x1)
            .padding(.horizontal, Spacing.x4)
            .contentShape(.rect)
            .accessibilityHint(open == nil ? "" : hint)
        }
    }

    /// Puts `text` on the pasteboard and says Copied in the glyph's place for a moment.
    private func copyToPasteboard(_ text: String) {
        UIPasteboard.general.string = text
        withAnimation(Motion.snap) { copied = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(Motion.snap) { copied = false }
        }
    }
}
