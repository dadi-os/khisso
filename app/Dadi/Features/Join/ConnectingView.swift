import SwiftUI

/// Between joining and Home: only the દાદી mark, ink-centred on the full screen, breathing while an attempt reaches for dadi.
/// When the attempt fails, or dadi is powered off, the mark rests and a glass power button with a quiet "Forget this device"
/// under it fades in at the bottom without moving the mark; power starts a fresh attempt. Tapping the mark asks for a fresh
/// attempt too, with no visible hint, so a connection that stalls never strands him. Home fades in over it when dadi answers.
struct ConnectingView: View {
    let connection: Connection
    let wordmark: Namespace.ID

    private static let wordmarkSize: CGFloat = 84
    private static let powerSize: CGFloat = 56

    @State private var breathing = false
    @State private var confirmingForget = false

    /// Power and Forget are offered: the attempt failed, or dadi is off.
    private var resting: Bool { connection.state == .failed || connection.state == .off }

    var body: some View {
        ZStack {
            FieldBloom()
            if connection.state != .needsSetup && connection.state != .online {
                mark
            }
        }
        .confirmationDialog("Forget this device?", isPresented: $confirmingForget, titleVisibility: .visible) {
            Button("Forget this device", role: .destructive) { connection.forget() }
        } message: {
            Text("dadi will need a new setup code to join again.")
        }
        .animation(Motion.settle, value: resting)
    }

    private var mark: some View {
        Button { connection.reconnect() } label: {
            Text("દાદી")
                .font(.wordmark(Self.wordmarkSize))
                .inkCentered(.word, size: Self.wordmarkSize)
                .foregroundStyle(.sageDeep)
                .shadow(color: .sage.opacity(breathing && !resting ? 0.55 : 0.1), radius: breathing && !resting ? 30 : 8)
                .scaleEffect(resting ? 1 : breathing ? 1.02 : 0.98)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reconnect")
        .accessibilityIdentifier("connecting-wordmark")
        .matchedGeometryEffect(id: "wordmark", in: wordmark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Spacing.x4) {
                Button { withAnimation(Motion.settle) { connection.powerOn() } } label: {
                    Image(systemName: "power")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(width: Self.powerSize, height: Self.powerSize)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(Color.bone.opacity(0.6)).interactive(), in: .circle)
                .accessibilityLabel("Connect")
                .accessibilityIdentifier("connecting-power")
                Button("Forget this device") { confirmingForget = true }
                    .buttonStyle(.plain)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.inkMuted)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Spacing.x4)
                    .contentShape(.rect)
                    .focusEffectDisabled()
                    .accessibilityIdentifier("connecting-forget")
            }
            .padding(.bottom, Spacing.x3)
            .opacity(resting ? 1 : 0)
            .allowsHitTesting(resting)
            .accessibilityHidden(!resting)
        }
        .transition(.opacity)
        .ambient(Motion.breath, $breathing)
    }
}
