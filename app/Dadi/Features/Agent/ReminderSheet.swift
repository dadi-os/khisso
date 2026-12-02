import SwiftUI

/// The popover a reminder opens over the agent sheet, in the agent sheet's language: its glyph (a repeat arrow when it repeats,
/// a bell when it does not) and its name centred in line; when it runs next as large as anything here with its clock, how it
/// repeats, when it last ran and how many times it has; its note (What it does for a repeating one, Note for a one-shot),
/// parsed once; that it continues a job, when it does; the runs the sheet has already listed; the agent it belongs to; and
/// the one control Khisso has for it, Cancel reminder or Stop repeating, which asks first. It opens at once from what the agent
/// sheet holds and follows that sheet's refresh. The agent changes its own reminders; Hath has no edit for Ankur.
struct ReminderSheet: View {
    let reminder: Reminder
    /// The owning agent's name.
    let agentName: String
    /// The agent's wakes the sheet has listed, newest first, for this reminder's recent runs.
    let wakes: [WakeSummary]
    /// Cancels it; throws Hath's reason, which the popover shows.
    let cancel: () async throws -> Void

    /// The most runs the popover lists.
    private static let runsShown = 5

    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var pending = false
    @State private var problem: String?

    private var repeating: Bool { ReminderFormat.repeats(reminder) }
    private var cancelTitle: String { repeating ? "Stop repeating" : "Cancel reminder" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: repeating ? "repeat" : "bell", title: ReminderFormat.name(reminder))
                TimelineView(.everyMinute) { context in when(now: context.date) }
                PopoverCard(title: repeating ? "What it does" : "Note") {
                    AgentProse(key: "reminder/\(reminder.id)", source: reminder.note).padding(.bottom, Spacing.x1)
                }
                runs
                VStack(alignment: .leading, spacing: 0) {
                    if reminder.jobId != nil { PopoverFact(label: "Continues a job") { Text("Yes") } }
                    PopoverFact(label: "Agent") { Text(agentName) }
                }
                Button(role: .destructive) { confirming = true } label: {
                    Text(pending ? "Cancelling…" : cancelTitle)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.lateInk)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .disabled(pending)
                if let problem { ProblemLabel(problem) }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .confirmationDialog(repeating ? "Stop this reminder repeating?" : "Cancel this reminder?", isPresented: $confirming, titleVisibility: .visible) {
            Button(cancelTitle, role: .destructive, action: run)
            Button("Keep", role: .cancel) {}
        } message: {
            Text(repeating ? "It will not run again." : "The agent will not be woken for it.")
        }
    }

    /// When it runs next, largest, with its clock; then how it repeats, when it last ran and how many times it has.
    private func when(now: Date) -> some View {
        let age = RelativeAge.text(reminder.nextRunAt, now: now)
        return PopoverCard(title: "Next run") {
            VStack(alignment: .leading, spacing: 2) {
                Text(age).font(.title2.weight(.semibold)).foregroundStyle(.ink).spokenAges(age)
                Text(AgentTime.clockWithDay(reminder.nextRunAt, now: now)).font(.subheadline).foregroundStyle(.inkMuted)
            }
            .padding(.bottom, Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
            PopoverFact(label: "Repeats") { Text(ReminderFormat.cadence(reminder)).accessibilityLabel(ReminderFormat.spoken(reminder)) }
            if let last = reminder.lastRunAt.map({ RelativeAge.text($0, now: now) }) {
                PopoverFact(label: "Last ran") { Text(last).spokenAges(last) }
            }
            if reminder.runs > 0 {
                PopoverFact(label: "Ran") { Text("\(reminder.runs) \(reminder.runs == 1 ? "time" : "times")") }
            }
        }
    }

    /// The wakes this reminder started, as the agent sheet listed them: when, how long and how it ended.
    @ViewBuilder
    private var runs: some View {
        let started = wakes.filter { $0.reason.kind == .schedule && $0.reason.ref == reminder.id }.prefix(Self.runsShown)
        if !started.isEmpty {
            PopoverCard(title: "Recent runs") {
                ForEach(Array(started)) { wake in
                    let words = "\(RelativeAge.text(wake.startedAt, now: .now)) · ran \(WakeFormat.duration(wake, now: .now))"
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                        Text(words).font(.subheadline).foregroundStyle(.ink).spokenAges(words)
                        Spacer(minLength: 0)
                        OutcomeWord(outcome: wake.outcome)
                    }
                    .frame(minHeight: 32)
                }
            }
        }
    }

    private func run() {
        pending = true
        problem = nil
        Task {
            defer { pending = false }
            do {
                try await cancel()
                dismiss()
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
