import SwiftUI

/// Dims what is on screen a little and adds the quiet reconnecting state over it: a pulsing mark, then a "Reconnecting…" line with
/// Retry, both in the strip between the status bar and the top bar, then the failure card. Neither the mark nor the line moves or covers content.
private struct ReconnectIndicator: ViewModifier {
    let presentation: ReconnectPresentation
    let retry: () -> Void

    @State private var beat = false

    private var dimmed: Bool { presentation != .none }

    func body(content: Content) -> some View {
        content
            .saturation(dimmed ? 0.7 : 1)
            .opacity(dimmed ? 0.88 : 1)
            .overlay(alignment: .top) {
                switch presentation {
                case .pulse:
                    Circle()
                        .fill(Color.sageDeep)
                        .frame(width: Spacing.x2, height: Spacing.x2)
                        .scaleEffect(beat ? 1.5 : 1)
                        .opacity(beat ? 1 : 0.45)
                        .offset(y: -Spacing.x3)
                        .ambient(Motion.breath, $beat)
                        .accessibilityLabel("Reconnecting to dadi")
                        .accessibilityAddTraits(.updatesFrequently)
                        .transition(.opacity)
                case .failure(let message):
                    ErrorCard(service: "dadi", status: nil, message: message, retry: retry)
                        .padding(.horizontal, Spacing.x4)
                        .padding(.top, Spacing.x2)
                        .transition(.opacity)
                case .line:
                    HStack(spacing: Spacing.x2) {
                        Text("Reconnecting…").foregroundStyle(.inkMuted)
                        Button("Retry", action: retry).fontWeight(.semibold).tint(.sageDeep)
                    }
                    .font(.caption2)
                    .padding(.vertical, Spacing.x2)
                    .offset(y: -Spacing.x6)
                    .transition(.opacity)
                case .none, .splash:
                    EmptyView()
                }
            }
            .dadiAnimation(Motion.settle, value: presentation)
    }
}

extension View {
    /// Shows `presentation` over this view: nothing for `.none`, else the view dimmed slightly with the quiet reconnecting state,
    /// and `retry` for its Retry and Try again.
    func reconnecting(_ presentation: ReconnectPresentation, retry: @escaping () -> Void) -> some View {
        modifier(ReconnectIndicator(presentation: presentation, retry: retry))
    }
}
