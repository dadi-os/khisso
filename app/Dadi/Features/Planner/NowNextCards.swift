import SwiftUI

/// What is on now and what is next today side by side in one slim panel (Now or Next and its timing in the shared subtext role,
/// the label semibold, over the plan's title; a label, not a section, so no section title), each half
/// opening its plan's sheet; a half with nothing says so.
struct NowNextCards: View {
    @Environment(PlannerStore.self) private var planner
    let actions: PlannerActions
    /// False while dadi is out of reach.
    let online: Bool

    @State private var plans: [Plan] = []

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let glance = PlannerGoTo.nowNext(actions.shown(plans), now: context.date)
            HStack(spacing: 0) {
                half("Now", plan: glance.current, detail: glance.current.map { PlanTime.status($0, now: context.date, state: .now).replacingOccurrences(of: "Now · ", with: "") }, empty: "Nothing on now")
                Rectangle().fill(.rule).frame(width: 1, height: 32)
                half("Next", plan: glance.next, detail: glance.next.map { PlanTime.status($0, now: context.date, state: .next).replacingOccurrences(of: "Starts ", with: "") }, empty: "Nothing next")
            }
            .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
            .opacity(online ? 1 : 0.6)
        }
        .task(id: planner.changes) { await load() }
    }

    private func half(_ label: String, plan: Plan?, detail: String?, empty: String) -> some View {
        Button {
            if let plan { actions.sheet = .plan(plan) }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Spacing.x1) {
                    Text(label).font(.subtext.weight(.semibold)).foregroundStyle(plan == nil ? Color.inkMuted : .primary)
                    Spacer(minLength: 0)
                    if let detail { Text(detail).font(.subtext.monospacedDigit()).foregroundStyle(.inkMuted).minimumScaleFactor(0.8) }
                }
                .lineLimit(1)
                Text(plan?.title ?? empty)
                    .font(.subheadline.weight(plan == nil ? .regular : .semibold))
                    .foregroundStyle(plan == nil ? Color.inkMuted : .ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, Spacing.x3)
            .padding(.vertical, Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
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
