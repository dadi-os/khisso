import SwiftUI

/// A wake's outcome as plain type with a dot: running pulses in sage, waiting is tide, yielded stays quiet and
/// failed takes the late tone.
struct OutcomeWord: View {
    let outcome: WakeOutcome

    @State private var pulsing = false

    var body: some View {
        HStack(spacing: Spacing.x1) {
            Circle().fill(dot).frame(width: 6, height: 6).opacity(outcome == .running && pulsing ? 0.35 : 1)
            Text(WakeFormat.label(outcome)).fontWeight(.medium)
        }
        .foregroundStyle(outcome == .failed ? Color.lateInk : .inkMuted)
        .ambient(Motion.breath, $pulsing, while: outcome == .running)
        .accessibilityElement(children: .combine)
    }

    private var dot: Color {
        switch outcome {
        case .running: .sage
        case .waiting: .tide
        case .yielded: .inkFaint.opacity(0.7)
        case .failed: .lateInk
        }
    }
}

/// One wake of the timeline in the shared Expandable: why it began and how it ended on the first line, when and for
/// how long and what it did on the second. Opened, it lists its entries.
struct WakeRow: View {
    let wake: WakeSummary
    /// Whether the wake shows its entries.
    let open: Bool
    /// The wake's entries once read; nil until then.
    let detail: WakeDetail?
    /// Why the wake could not be read, when it could not.
    let detailError: String?
    /// The agent's routines and reminders, to name the wake one fired.
    let routines: Routines?
    let nameOf: (String) -> String
    /// The time the row's durations are measured to while the wake runs.
    let now: Date
    let toggle: () -> Void
    /// Opens the sheet of an agent a name in the wake points to.
    let selectAgent: (String) -> Void
    /// Reads the wake's entries again.
    let retry: () -> Void

    var body: some View {
        Expandable(isOpen: Binding { open } set: { _ in toggle() }, late: wake.outcome == .failed) {
            Text(WakeFormat.reasonText(wake.reason, routines: routines, nameOf: nameOf))
        } secondary: {
            VStack(alignment: .leading, spacing: 2) {
                Text(WakeFormat.facts(wake, now: now))
                if let error = wake.error {
                    Text(error).font(.caption).foregroundStyle(.lateInk).textSelection(.enabled)
                }
            }
        } trailing: {
            OutcomeWord(outcome: wake.outcome)
        } content: {
            entries
        }
    }

    /// The entries of an open wake, or why they are not there: loading, failed, or aged out.
    @ViewBuilder
    private var entries: some View {
        if let detailError, detail == nil {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                ProblemLabel("Could not read this wake: \(detailError)")
                Button("Try again", action: retry).font(.footnote.weight(.semibold)).foregroundStyle(.sageDeep)
            }
        } else if let detail {
            // No arrival animation: inside the sheet's list a skeleton cross-fading into entries of another height moved the
            // rows below up and down across each other, as animated rows did in the thread.
            loaded(detail)
        } else {
            WakeSkeleton()
        }
    }

    private func loaded(_ detail: WakeDetail) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            if wake.activityTrimmed {
                Text("Details expired").font(.footnote).foregroundStyle(.inkMuted)
            }
            if detail.entries.isEmpty {
                Text(wake.activityTrimmed ? "No messages were kept." : "Nothing recorded yet.").font(.footnote).foregroundStyle(.inkMuted)
            } else {
                WakeEntryList(agentId: wake.agentId, entries: detail.entries, nameOf: nameOf, selectAgent: selectAgent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
