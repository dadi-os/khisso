import SwiftUI

/// PlanMenu is the hold menu every plan offers (a block, a pinned chip, a row behind `+N`), for a HoldCell: its details;
/// Going or Not going until it has ended, and Attended or Didn't attend after (each saved directly, the chosen one checked
/// and cleared by choosing it again); Message agent; Join call and Directions. VoiceOver offers the same lines as the
/// cell's actions.
enum PlanMenu {
    /// The menu's sections for `plan`, opening links with `openURL` and its details with `open`.
    @MainActor static func sections(_ plan: Plan, actions: PlannerActions, openURL: OpenURLAction, open: @escaping (Plan) -> Void) -> [[HoldItem]] {
        let answer: [HoldItem] = plan.ended(actions.clock.now)
            ? [
                HoldItem(title: "Attended", symbol: "checkmark.circle", checked: plan.attended == true) { actions.setAttended(plan.attended == true ? nil : true, on: plan) },
                HoldItem(title: "Didn’t attend", symbol: "xmark.circle", checked: plan.attended == false) { actions.setAttended(plan.attended == false ? nil : false, on: plan) },
            ]
            : [
                HoldItem(title: "Going", symbol: "hand.thumbsup", checked: plan.rsvp == .yes) { actions.setGoing(plan.rsvp == .yes ? nil : .yes, on: plan) },
                HoldItem(title: "Not going", symbol: "hand.thumbsdown", checked: plan.rsvp == .no) { actions.setGoing(plan.rsvp == .no ? nil : .no, on: plan) },
            ]
        var reach: [HoldItem] = []
        if actions.agent(for: plan.owner) != nil { reach.append(HoldItem(title: "Message agent", symbol: "bubble.left") { actions.messageOwner(plan.owner) }) }
        if let call = meetingLink(plan) { reach.append(HoldItem(title: "Join call", symbol: "video") { openURL(call.url) }) }
        if let url = Directions.url(to: plan.place) { reach.append(HoldItem(title: "Directions", symbol: "map") { openURL(url) }) }
        return [[HoldItem(title: "Details", symbol: "info.circle") { open(plan) }], answer, reach]
    }
}
