import SwiftUI

/// The Stop control's state: the call in flight, what Hath answered, and why it failed.
struct StopState: Equatable {
    var pending = false
    /// Hath's answer to the last stop of this agent; its `haltFailed` is never hidden.
    var result: StopResult?
    var error: String?
}

/// What Stop leaves to say, as rows under the sheet's actions: each helper task Hath could not halt, and why the stop
/// failed. The confirmation itself is the system dialog (`stopDialog`).
struct StopConfirm: View {
    let stop: StopState

    var body: some View {
        if let result = stop.result {
            ForEach(result.haltFailed, id: \.task) { failed in
                Text("Could not halt \(failed.task.replacingOccurrences(of: "task/", with: "")): \(failed.error)")
                    .font(.footnote)
                    .foregroundStyle(.danger)
                    .textSelection(.enabled)
            }
        }
        if let error = stop.error {
            Text(error).font(.footnote).foregroundStyle(.danger).textSelection(.enabled)
        }
    }
}

extension View {
    /// Asks before stopping an agent, as a system confirmation dialog: what Stop does, Stop, and Keep going.
    func stopDialog(_ confirming: Binding<Bool>, stop: @escaping () -> Void) -> some View {
        confirmationDialog("Stop this agent?", isPresented: confirming, titleVisibility: .visible) {
            Button("Stop", role: .destructive, action: stop)
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Ends the run and its helper tasks.")
        }
    }
}
