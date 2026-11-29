import SwiftUI

/// A module's stand-in for a first read that failed: the service, the HTTP
/// status when there was one, and Try again.
struct ErrorCard: View {
    let service: String
    /// The HTTP status the service answered with; nil when it did not answer at all.
    let status: Int?
    let message: String
    /// Reads the service again.
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            Label(status.map { "\(service) answered \($0)" } ?? "\(service) did not answer", systemImage: "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(.danger)
            Text(message).font(.subheadline).foregroundStyle(.inkMuted)
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
                .tint(.sageDeep)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, Spacing.x1)
        }
        .padding(Spacing.x4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
