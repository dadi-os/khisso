import SwiftUI

/// The Agents tab's drawer: Talk to Dadi, then the filters that narrow the agent list (All, Unread, Working, Waiting,
/// Idle), each with how many agents it keeps and the chosen one tinted sage.
struct AgentsDrawer: View {
    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents
    let filter: AgentGroups.Filter
    /// Opens the router composer and closes the drawer.
    let talk: () -> Void
    /// Narrows the list and closes the drawer.
    let choose: (AgentGroups.Filter) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            talkToDadi
            VStack(alignment: .leading, spacing: 2) {
                Text("Show")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .padding(.horizontal, Spacing.x1)
                    .padding(.bottom, Spacing.x1)
                ForEach(AgentGroups.Filter.allCases) { row($0) }
            }
            if let error = threads.error {
                ProblemLabel(error)
                    .padding(.horizontal, Spacing.x1)
            }
        }
        .padding(.horizontal, Spacing.x3)
        .animation(Motion.snap, value: filter)
        .sensoryFeedback(.pick, trigger: filter)
    }

    private func row(_ option: AgentGroups.Filter) -> some View {
        DrawerRow(title: option.rawValue, detail: "\(option.count(in: threads.threads) { agents.running(of: $0).state })", current: filter == option) { choose(option) }
    }

    private var talkToDadi: some View {
        Button(action: talk) {
            HStack(spacing: Spacing.x3) {
                ZStack {
                    if threads.routing {
                        PulseOut()
                    }
                    Text("દ")
                        .font(.wordmark(21))
                        .foregroundStyle(threads.routing ? Color.sageDeep : .sageText)
                        .inkCentered(.letter, size: 21)
                        .frame(width: 34, height: 34)
                        .background(.sage.opacity(threads.routing ? 0.26 : 0.14), in: .circle)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Talk to Dadi")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.ink)
                    if threads.routing {
                        HStack(spacing: Spacing.x1) {
                            ProcessingMark()
                            Text("routing").font(.footnote).foregroundStyle(.sageText)
                        }
                        .transition(.opacity)
                    } else {
                        Text("Start something new")
                            .font(.footnote)
                            .foregroundStyle(.inkFaint)
                            .transition(.opacity)
                    }
                }
                Spacer()
            }
            .animation(Motion.settle, value: threads.routing)
            .padding(.horizontal, Spacing.x3)
            .padding(.vertical, Spacing.x2)
            .frame(maxWidth: .infinity)
            .contentShape(.rect(cornerRadius: Radius.card))
        }
        .buttonStyle(.plain)
    }
}

/// Thaali's live ring: a sage disc swelling out and fading behind a busy mark.
private struct PulseOut: View {
    @ReducedMotion private var reduceMotion

    var body: some View {
        Circle()
            .fill(.sage.opacity(0.45))
            .frame(width: 34, height: 34)
            .phaseAnimator([false, true]) { ring, out in
                ring.scaleEffect(out ? 1.55 : 1).opacity(out ? 0 : 0.55)
            } animation: { out in
                out && !reduceMotion ? .easeOut(duration: 2.4) : nil
            }
    }
}
