import SwiftUI

/// What is on now and what is next today as two quiet lines in one panel, each opening its plan's sheet; a line with nothing says so.
struct NowNextCards: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    /// False while dadi is out of reach.
    let online: Bool

    @State private var plans: [Plan] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let glance = PlannerDrawer.nowNext(actions.shown(plans), now: context.date)
            VStack(spacing: 0) {
                line("Now", plan: glance.current, detail: glance.current.map { PlanTime.status($0, now: context.date, state: .now) }, empty: "Nothing on now")
                Hairline()
                line("Next", plan: glance.next, detail: glance.next.map { PlanTime.status($0, now: context.date, state: .next) }, empty: "Nothing else today")
            }
            .padding(.horizontal, Spacing.x3)
            .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
            .opacity(online ? 1 : 0.6)
        }
        .task(id: planner.changes) { await load() }
    }

    private func line(_ label: String, plan: Plan?, detail: String?, empty: String) -> some View {
        Button {
            if let plan { actions.sheet = .plan(plan) }
        } label: {
            HStack(spacing: Spacing.x3) {
                Text(label).font(.caption.weight(.semibold)).foregroundStyle(plan == nil ? Color.inkFaint : .sageDeep).frame(width: 36, alignment: .leading)
                if let plan, let detail {
                    Text(plan.title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
                    Spacer(minLength: Spacing.x2)
                    Text(detail).font(.caption).foregroundStyle(.inkMuted).lineLimit(1)
                } else {
                    Text(empty).font(.subheadline).foregroundStyle(.inkMuted)
                    Spacer(minLength: 0)
                }
            }
            .frame(minHeight: 40)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(plan == nil)
        .accessibilityLabel(plan.map { "\(label): \($0.title)" } ?? "\(label): \(empty)")
    }

    private func load() async {
        let today = Calendar.current.startOfDay(for: .now)
        guard let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today) else { return }
        do {
            let fetched = try await planner.plans(from: today, to: tomorrow)
            actions.settle(fetched)
            plans = fetched
        } catch {
            return
        }
    }
}
