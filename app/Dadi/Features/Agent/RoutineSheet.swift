import SwiftUI

/// The popover a routine or reminder opens over the agent sheet, in the agent sheet's language: its glyph and full title
/// centred in line, then what matters first, when it runs next (as large as anything here) with its clock, cadence and last
/// run; what it does (the procedure, parsed once); the runs the sheet has already listed; the agent it belongs to; and the one
/// control Khisso has for it, Cancel, which asks first. It opens at once from what the agent sheet holds and follows that
/// sheet's refresh. Hath has no pause, edit or run-now for a routine: the agent changes its own.
struct RoutineSheet: View {
    /// What the popover shows: a standing routine or a one-shot reminder.
    enum Item: Identifiable, Hashable {
        case routine(Routine)
        case reminder(Reminder)

        var id: String {
            switch self {
            case .routine(let routine): routine.id
            case .reminder(let reminder): reminder.id
            }
        }

        /// What the popover's title says: the routine's title or the reminder's note.
        var title: String {
            switch self {
            case .routine(let routine): routine.title
            case .reminder(let reminder): reminder.note
            }
        }

        /// The tile's symbol: a clock arrow for a routine, a bell for a reminder.
        var symbol: String {
            if case .routine = self { "clock.arrow.circlepath" } else { "bell" }
        }
    }

    let item: Item
    /// The owning agent's name.
    let agentName: String
    /// The agent's wakes the sheet has listed, newest first, for this routine's recent runs.
    let wakes: [WakeSummary]
    /// Cancels it; throws Hath's reason, which the popover shows.
    let cancel: () async throws -> Void

    /// The most runs the popover lists.
    private static let runsShown = 5

    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var pending = false
    @State private var problem: String?

    private var isRoutine: Bool { if case .routine = item { true } else { false } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: item.symbol, title: item.title)
                TimelineView(.everyMinute) { context in when(now: context.date) }
                if case .routine(let routine) = item, !routine.procedure.isEmpty {
                    PopoverCard(title: "What it does") {
                        AgentProse(key: "routine/\(routine.id)", source: routine.procedure).padding(.bottom, Spacing.x1)
                    }
                }
                runs
                PopoverFact(label: "Agent") { Text(agentName) }
                Button(role: .destructive) { confirming = true } label: {
                    Text(pending ? "Cancelling…" : isRoutine ? "Cancel routine" : "Cancel reminder")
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
        .confirmationDialog(isRoutine ? "Cancel this routine?" : "Cancel this reminder?", isPresented: $confirming, titleVisibility: .visible) {
            Button(isRoutine ? "Cancel routine" : "Cancel reminder", role: .destructive, action: run)
            Button("Keep", role: .cancel) {}
        } message: {
            Text(isRoutine ? "It will not run again." : "The agent will not be woken for it.")
        }
    }

    /// When it runs next, largest, then its clock and, for a routine, its cadence and last run.
    @ViewBuilder
    private func when(now: Date) -> some View {
        switch item {
        case .routine(let routine):
            PopoverCard(title: "Next run") {
                next(routine.nextRunAt, now: now)
                PopoverFact(label: "Runs") { Text(RoutineFormat.cadence(routine)) }
                let last = routine.lastRunAt.map { RelativeAge.text($0, now: now) } ?? "Never"
                PopoverFact(label: "Last ran") { Text(last).spokenAges(last) }
            }
        case .reminder(let reminder):
            PopoverCard(title: "Checks back") {
                next(reminder.runAt, now: now)
            }
        }
    }

    private func next(_ date: Date, now: Date) -> some View {
        let age = RelativeAge.text(date, now: now)
        return VStack(alignment: .leading, spacing: 2) {
            Text(age).font(.title2.weight(.semibold)).foregroundStyle(.ink).spokenAges(age)
            Text(AgentTime.clockWithDay(date, now: now)).font(.subheadline).foregroundStyle(.inkMuted)
        }
        .padding(.bottom, Spacing.x2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The wakes this routine or reminder started, as the agent sheet listed them: when, how long and how it ended.
    @ViewBuilder
    private var runs: some View {
        let started = wakes.filter { $0.reason.kind == .schedule && $0.reason.ref == item.id }.prefix(Self.runsShown)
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
