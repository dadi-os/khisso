import SwiftUI

/// The floating bar over every page: the menu button, the page's name in its glass bubble (the Planner's period or view
/// switch instead), and the page's one action.
struct HomeTopBar: View {
    let tab: HomeView.Tab
    /// The page shown in the tab: Agents shows a thread when one is open.
    let shown: HomeView.Page
    /// The name for the bubble; the Agents list has none, its search sits beside the menu button.
    let title: String?
    @Binding var planner: PlannerRoute
    /// The period the Planner shows, printed in its bar.
    let plannerLabel: String
    /// True while the Planner is turned to landscape, with a slim bar.
    let wide: Bool
    /// False until Home has settled in from Connecting, so the bar fades in after it.
    let arrived: Bool
    /// True while the router is choosing whom Ankur's words go to.
    let routing: Bool
    let toggleDrawer: () -> Void
    /// Opens the sheet of the agent whose thread is shown.
    let openDetails: (String) -> Void
    /// Opens Chaavi's new item sheet.
    let newItem: () -> Void
    /// False while dadi is out of reach: Talk to Dadi cannot open.
    let online: Bool
    /// Opens the Talk to Dadi composer; in landscape its mark sits by the menu button, since the dock's accessory is off there.
    let talk: () -> Void

    var body: some View {
        HStack {
            Button(action: toggleDrawer) {
                Image(systemName: "line.3.horizontal")
                    .font(.body.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .frostedBacking(.circle)
            .accessibilityLabel("Open sidebar")
            if wide {
                Button(action: talk) {
                    RouterMark(active: routing, size: 28).frame(width: 22, height: 22)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .frostedBacking(.circle)
                .disabled(!online)
                .accessibilityLabel("Talk to Dadi")
            }
            Spacer()
            if tab == .planner {
                if planner.section == .checklist {
                    NameBubble(title: "Checklist", details: nil)
                } else {
                    Text(plannerLabel)
                        .font(.headline)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .contentTransition(.opacity)
                }
            } else if let title {
                NameBubble(title: title, details: shown.isThread ? { if case .thread(let agentId) = shown { openDetails(agentId) } } : nil)
                    .id(title)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
            Spacer()
            if tab == .chaavi {
                Button(action: newItem) {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("New login or note")
            } else if tab == .planner, planner.section == .timeline, wide {
                PlannerViewPicker(route: $planner)
            } else if tab == .planner, planner.section == .timeline {
                Menu {
                    Picker("View", selection: Binding(get: { planner.mode }, set: { mode in withAnimation(Motion.settle) { planner.show(mode) } })) {
                        ForEach(PlannerMode.allCases, id: \.self) { mode in
                            Label(mode.rawValue, systemImage: mode.symbol).tag(mode)
                        }
                    }
                } label: {
                    HStack(spacing: Spacing.x1) {
                        Text(planner.mode.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.ink)
                            .contentTransition(.opacity)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.inkFaint)
                    }
                    .padding(.horizontal, Spacing.x3)
                    .padding(.vertical, Spacing.x2)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .accessibilityLabel("Planner view: \(planner.mode.rawValue)")
                .sensoryFeedback(.pick, trigger: planner.mode)
            } else if shown.isThread {
                RouterMark(active: routing)
                    .frame(width: 52, height: 52)
                    .opacity(routing ? 1 : 0)
            } else {
                Color.clear.frame(width: 52, height: 52).allowsHitTesting(false)
            }
        }
        .controlSize(wide ? .regular : .large)
        .padding(.horizontal, Spacing.x4)
        .padding(.top, wide ? 0 : Spacing.x1)
        .padding(.bottom, wide ? Spacing.x1 : Spacing.x3)
        .opacity(arrived ? 1 : 0)
        .animation(Motion.snap, value: shown)
    }
}
