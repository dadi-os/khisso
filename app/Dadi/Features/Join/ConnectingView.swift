import SwiftUI

/// Between joining and Home: only the દાદી mark, ink-centred on the full screen. It breathes while the connection checks
/// the tunnel or an attempt reaches for dadi. When dadi is down (the check found it down, an attempt failed, or it was
/// powered off) the breath finishes at its rest, never cut short; then the mark glides up as the power button, the hero
/// (PowerButton, 112 pt, clear glass), fades in 24 pt beneath it, so mark and button end centred together, and a quiet
/// "Forget this device" fades in at the bottom edge, apart from them (Thaali's PowerButton.md). Power hides them and the mark breathes again while
/// an attempt runs; after a failed attempt "Unable to establish connection" sits under the button until the next one (the
/// connection logs each change of state). Tapping the mark does what power does, with no
/// visible hint. Home fades in over it when dadi answers. Reduce Motion: no breath, and every change is instant.
struct ConnectingView: View {
    let connection: Connection
    let wordmark: Namespace.ID

    private static let wordmarkSize: CGFloat = 96
    private static let powerSize: CGFloat = 112
    /// How tall the mark's ink is per point of its size, measured; its line box is taller, so the gap is set from the ink.
    private static let markInk: CGFloat = 0.91
    /// The gap between the mark's ink and the power button under it.
    private static let powerGap = Spacing.x6
    /// How far the mark rises when the button comes, so the two are centred together: half of what the button adds below.
    static func markLift(power: CGFloat, gap: CGFloat) -> CGFloat { (power + gap) / 2 }
    /// The mark's one glide, up as the button's room opens and back as it closes: smooth, no bounce.
    private static let glide = Animation.smooth(duration: 0.9)
    /// The button settles from this far below its place as it fades in.
    private static let powerRise: CGFloat = 8
    /// One way of a breath, in or out; a breath is two.
    private static let breathHalf: Duration = .seconds(1.5)

    @ReducedMotion private var reduced
    @State private var breathing = false
    /// The breath has come to rest after the connection stopped reaching, so the controls may show.
    @State private var settled = false
    @State private var confirmingForget = false

    /// The connection is checking or reaching for dadi: the mark breathes.
    private var reaching: Bool {
        switch connection.state {
        case .checking, .connecting: true
        default: false
        }
    }

    /// Power and Forget are offered: dadi is down and the breath has come to rest.
    private var offering: Bool { !reaching && settled }

    var body: some View {
        ZStack {
            FieldBloom()
            if connection.state != .needsSetup && connection.state != .connected {
                mark
            }
        }
        .confirmationDialog("Forget this device?", isPresented: $confirmingForget, titleVisibility: .visible) {
            Button("Forget this device", role: .destructive) { connection.forget() }
        } message: {
            Text("dadi will need a new setup code to join again.")
        }
        .task { await breathe() }
    }

    /// Breathes while the connection reaches, a whole breath at a time, so it always stops at its rest; then lets the
    /// controls in. Under Reduce Motion it never breathes and the controls follow the state at once.
    private func breathe() async {
        while !Task.isCancelled {
            if reaching && !reduced {
                settled = false
                withAnimation(.easeInOut(duration: Self.breathHalf / .seconds(1))) { breathing = true }
                do { try await Task.sleep(for: Self.breathHalf) } catch { return }
                withAnimation(.easeInOut(duration: Self.breathHalf / .seconds(1))) { breathing = false }
                do { try await Task.sleep(for: Self.breathHalf) } catch { return }
            } else {
                settled = !reaching
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    private var mark: some View {
        Button { connection.connect() } label: {
            Text("દાદી")
                .font(.wordmark(Self.wordmarkSize))
                .inkCentered(.word, size: Self.wordmarkSize)
                .foregroundStyle(.sageDeep)
                .shadow(color: .sage.opacity(breathing ? 0.55 : 0.1), radius: breathing ? 30 : 8)
                .scaleEffect(breathing ? 1.02 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Connect to dadi")
        .accessibilityIdentifier("connecting-wordmark")
        .matchedGeometryEffect(id: "wordmark", in: wordmark)
        .overlay {
            // Hung under the mark's ink, which sits at its frame's centre, so the two move as one.
            PowerButton(lit: false, label: "Connect to dadi", size: Self.powerSize, tinted: true) { connection.connect() }
                .accessibilityIdentifier("connecting-power")
                .overlay(alignment: .top) {
                    if connection.state == .failed {
                        Text("Unable to establish connection")
                            .font(.footnote)
                            .foregroundStyle(.inkMuted)
                            .fixedSize()
                            .offset(y: Self.powerSize + Spacing.x4)
                            .accessibilityIdentifier("connecting-failed")
                    }
                }
                .offset(y: Self.wordmarkSize * Self.markInk / 2 + Self.powerGap + Self.powerSize / 2 + (offering ? 0 : Self.powerRise))
                .opacity(offering ? 1 : 0)
                .animation(reduced ? nil : offering ? .easeOut(duration: 0.4).delay(0.35) : .easeIn(duration: 0.12), value: offering)
                .allowsHitTesting(offering)
                .accessibilityHidden(!offering)
        }
        .offset(y: offering ? -Self.markLift(power: Self.powerSize, gap: Self.powerGap) : 0)
        .animation(reduced ? nil : Self.glide, value: offering)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Forget this device") { confirmingForget = true }
                .buttonStyle(.plain)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.inkMuted)
                .frame(minHeight: 44)
                .padding(.horizontal, Spacing.x4)
                .contentShape(.rect)
                .focusEffectDisabled()
                .accessibilityIdentifier("connecting-forget")
                .padding(.bottom, Spacing.x6)
                .opacity(offering ? 1 : 0)
                .animation(reduced ? nil : offering ? .easeOut(duration: 0.4).delay(0.7) : .easeIn(duration: 0.12), value: offering)
                .allowsHitTesting(offering)
                .accessibilityHidden(!offering)
        }
        .transition(.opacity)
    }
}
