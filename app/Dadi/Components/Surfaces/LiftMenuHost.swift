import SwiftUI

/// Where a surface's lift menus are drawn: over everything the surface shows (its tab bar, dock and toasts included), with
/// one `LiftStage` placed in the environment for the `.liftMenu` items below. Home has one; a sheet that lifts its own rows
/// adds its own.
private struct LiftMenuHost: ViewModifier {
    @State private var stage = LiftStage()

    func body(content: Content) -> some View {
        content
            .environment(stage)
            .background { LiftAnchor(box: stage.host).ignoresSafeArea() }
            .overlay { LiftOverlay(stage: stage) }
            .sensoryFeedback(.pick, trigger: stage.lifts)
            .sensoryFeedback(.touch, trigger: stage.settles)
    }
}

extension View {
    /// Draws the lift menus of every `.liftMenu` item inside this view.
    func liftMenuHost() -> some View {
        modifier(LiftMenuHost())
    }
}
