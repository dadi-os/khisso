import SwiftUI

/// The Stop control's state: the call in flight, what Hath answered, and why it failed.
struct StopState: Equatable {
    var pending = false
    /// Hath's answer to the last stop of this agent; its `haltFailed` is never hidden.
    var result: StopResult?
    var error: String?
}

/// The line that eases open under the action rail: what Stop does, Stop and Keep going; and, once it ran, what Hath
/// could not halt.
struct StopConfirm: View {
    let stop: StopState
    @Binding var confirming: Bool
    let onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            if confirming {
                HStack(spacing: Spacing.x2) {
                    Text("Ends the run and its helper tasks.").font(.footnote).foregroundStyle(.inkMuted)
                    Spacer(minLength: 4)
                    Button("Stop", role: .destructive) {
                        confirming = false
                        onStop()
                    }
                    .buttonStyle(.bordered)
                    .disabled(stop.pending)
                    Button("Keep going") { confirming = false }
                        .buttonStyle(.plain)
                        .foregroundStyle(.inkMuted)
                        .frame(minHeight: 44)
                }
                .controlSize(.small)
                .padding(.horizontal, Spacing.x3)
                .padding(.vertical, Spacing.x1)
                .background(Color.sage.opacity(0.12), in: .rect(cornerRadius: Radius.chip, style: .continuous))
                .transition(.opacity.combined(with: .offset(y: -4)))
            }
            if let result = stop.result {
                ForEach(result.haltFailed, id: \.task) { failed in
                    Text("Could not halt \(failed.task.replacingOccurrences(of: "task/", with: "")): \(failed.error)")
                        .font(.caption)
                        .foregroundStyle(.danger)
                        .textSelection(.enabled)
                }
            }
            if let error = stop.error {
                Text(error).font(.caption).foregroundStyle(.danger).textSelection(.enabled)
            }
        }
        .animation(Motion.snap, value: confirming)
    }
}
