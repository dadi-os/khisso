import SwiftUI

/// Dims what is on screen a little and adds the quiet reconnecting state over it: a pulsing mark, then a "Reconnecting…" line, both
/// in the strip between the status bar and the top bar. The app keeps trying by itself; tapping the line asks for a fresh attempt
/// at once, with no visible hint. Neither the mark nor the line moves or covers content.
private struct ReconnectIndicator: ViewModifier {
    let presentation: ReconnectPresentation
    let reconnect: () -> Void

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
                case .line:
                    Button(action: reconnect) {
                        Text("Reconnecting…").font(.caption2).foregroundStyle(.inkMuted)
                            .padding(.vertical, Spacing.x2).padding(.horizontal, Spacing.x4)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reconnect")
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
    /// and `reconnect` for a tap on its Reconnecting line.
    func reconnecting(_ presentation: ReconnectPresentation, reconnect: @escaping () -> Void) -> some View {
        modifier(ReconnectIndicator(presentation: presentation, reconnect: reconnect))
    }
}
