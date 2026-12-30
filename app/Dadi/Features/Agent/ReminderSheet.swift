import SwiftUI

/// The popover a reminder opens over the agent sheet, in the agent sheet's language: its glyph (a repeat arrow when it repeats,
/// a bell when it does not) and its name centred in line; when it runs next as large as anything here with its clock, how it
/// repeats, when it last ran and how many times it has; its note (What it does for a repeating one, Note for a one-shot),
/// parsed once; the agent it belongs to; and
/// the one control Khisso has for it, Cancel reminder or Stop repeating, which asks first. It opens at once from what the agent
/// sheet holds and follows that sheet's refresh. The agent changes its own reminders; Hath has no edit for the owner.
struct ReminderSheet: View {
    let reminder: Reminder
    /// The owning agent's name.
    let agentName: String
    /// Cancels it; throws Hath's reason, which the popover shows.
    let cancel: () async throws -> Void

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
                    MessageText(blocks: MessageCache.shared.parsed("reminder/\(reminder.id)", reminder.note), compact: true).padding(.bottom, Spacing.x1)
                }
                PopoverFact(label: "Agent") { Text(agentName) }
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
