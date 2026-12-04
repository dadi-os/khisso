import SwiftUI

/// What the tab bar's bottom accessory holds: the composer's socket. The dock (tab bar and accessory) is always there, on
/// every screen, threads included, so it never pops in or out; the system draws its glass capsule and moves it (beside the
/// tab button when the tab bar minimises). The accessory itself is empty: the one composer rests on it, placed from where
/// this socket is drawn (ComposerStage), and leaves it only on the keyboard.
struct DockAccessory: View {
    let stage: ComposerStage
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        SocketProbe(stage: stage)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { _ in stage.wake() }
            .onChange(of: placement) { stage.wake() }
            .onDisappear { stage.wake() }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
