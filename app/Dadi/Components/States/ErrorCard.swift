import SwiftUI

/// A module's stand-in for a first read that failed, as the system says it: the service and the HTTP status when there was
/// one, the reason, and Try again.
struct ErrorCard: View {
    let service: String
    /// The HTTP status the service answered with; nil when it did not answer at all.
    let status: Int?
    let message: String
    /// Reads the service again.
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(status.map { "\(service) answered \($0)" } ?? "\(service) did not answer", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}
