import SwiftUI
import UIKit

/// The long-press menu every plan offers, here, in Week and in the widget: its details, Attended or Didn't attend
/// once it has started, Going or Not going (which opens the agent's chat), Message agent and Directions.
struct PlanMenu: View {
    let plan: Plan
    let actions: PlannerActions

    @Environment(\.openURL) private var openURL

    var body: some View {
        let now = Date.now
        let agent = actions.agent(for: plan.owner)
        Button { actions.sheet = .plan(plan) } label: { Label("Details", systemImage: "info.circle") }
        if !plan.declined, !plan.allDay, plan.startAt <= now {
            Button { actions.setAttended(plan.attended == true ? nil : true, on: plan) } label: { Label("Attended", systemImage: plan.attended == true ? "checkmark.circle.fill" : "checkmark.circle") }
            Button { actions.setAttended(plan.attended == false ? nil : false, on: plan) } label: { Label("Didn’t attend", systemImage: plan.attended == false ? "xmark.circle.fill" : "xmark.circle") }
        }
        if agent != nil, !(plan.endAt.map { $0 <= now } ?? false) {
            Button { actions.tell(plan, going: true) } label: { Label("Going", systemImage: "hand.thumbsup") }
            Button { actions.tell(plan, going: false) } label: { Label("Not going", systemImage: "hand.thumbsdown") }
        }
        if agent != nil {
            Button { actions.messageOwner(plan.owner) } label: { Label("Message agent", systemImage: "bubble.left") }
        }
        if let call = meetingLink(plan) {
            Button { openURL(call.url) } label: { Label("Join call", systemImage: "video") }
        }
        if let url = Directions.url(to: plan.place) {
            Button { openURL(url) } label: { Label("Directions", systemImage: "map") }
        }
    }
}
