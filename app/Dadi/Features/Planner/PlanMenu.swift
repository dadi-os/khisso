import SwiftUI

/// PlanMenu is the hold menu every plan offers (a block, a pinned chip, a row behind `+N`), for a HoldCell: its details; Attended or Didn't attend
/// once it has started; Going or Not going (which opens the agent's chat); Message agent; Join call and Directions.
enum PlanMenu {
    /// The menu's sections for `plan`, opening links with `openURL` and its details with `open`.
    @MainActor static func sections(_ plan: Plan, actions: PlannerActions, openURL: OpenURLAction, open: @escaping (Plan) -> Void) -> [[HoldItem]] {
        let now = actions.clock.now
        let agent = actions.agent(for: plan.owner)
        var attendance: [HoldItem] = []
        if !plan.declined, !plan.allDay, plan.startAt <= now {
            attendance = [
                HoldItem(title: "Attended", symbol: "checkmark.circle", checked: plan.attended == true) { actions.setAttended(plan.attended == true ? nil : true, on: plan) },
                HoldItem(title: "Didn’t attend", symbol: "xmark.circle", checked: plan.attended == false) { actions.setAttended(plan.attended == false ? nil : false, on: plan) },
            ]
        }
        var answer: [HoldItem] = []
        if agent != nil, !(plan.endAt.map { $0 <= now } ?? false) {
            answer = [
                HoldItem(title: "Going", symbol: "hand.thumbsup") { actions.tell(plan, going: true) },
                HoldItem(title: "Not going", symbol: "hand.thumbsdown") { actions.tell(plan, going: false) },
            ]
        }
        var reach: [HoldItem] = []
        if agent != nil { reach.append(HoldItem(title: "Message agent", symbol: "bubble.left") { actions.messageOwner(plan.owner) }) }
        if let call = meetingLink(plan) { reach.append(HoldItem(title: "Join call", symbol: "video") { openURL(call.url) }) }
        if let url = Directions.url(to: plan.place) { reach.append(HoldItem(title: "Directions", symbol: "map") { openURL(url) }) }
        return [[HoldItem(title: "Details", symbol: "info.circle") { open(plan) }], attendance, answer, reach]
    }
}
