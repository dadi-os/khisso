import SwiftUI
import os

/// What opens a lift menu: holding the item (every list row and message), or tapping it (a control whose only job is its menu,
/// such as the composer's plus).
enum LiftTrigger {
    case hold, tap
}

/// The app's one press-and-hold. Holding an item raises a copy of it exactly where it sits, 2 percent larger on a soft
/// shadow with a 1 pt sage hairline following its own corners, while the rest of the screen dims and blurs a little; nothing
/// reflows or shrinks. Its menu hangs from it, under it when there is room, else over it. A tap outside or a drag on the
/// dimmed screen settles it back with a quick fade; choosing an action does too. Selection haptic on the hold, a light impact
/// as it lands; Reduce Motion keeps the size and only fades.
///
/// It is a custom overlay rather than `.contextMenu(menuItems:preview:)`: the system menu moves and scales its preview to fit
/// the menu beside it, so a long message or a card shrinks and jumps (the smush), its platter cannot carry a border, it blurs
/// the screen heavily, and a liquid glass card that is `.interactive()` loses its preview altogether. The surface needs a
/// `.liftMenuHost()` above it.
private struct LiftMenu<Item: View, Actions: View>: View {
    let item: Item
    let corner: CGFloat
    let inset: CGFloat
    let trigger: LiftTrigger
    let actions: () -> Actions

    @Environment(LiftStage.self) private var stage: LiftStage?
    @State private var anchor = LiftAnchor.Box()
    @State private var id = UUID()

    var body: some View {
        let held = item
            .opacity(stage?.lift?.id == id ? 0 : 1)
            .background(LiftAnchor(box: anchor))
            .accessibilityActions { actions() }
        switch trigger {
        case .hold:
            held.gesture(LiftPress { lift() })
        case .tap:
            held
                .contentShape(.rect)
                .onTapGesture { lift() }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { lift() }
        }
    }

    /// Hands the stage the item itself (not a modifier's content, which draws nothing anywhere else) to copy over the screen.
    private func lift() {
        guard let stage else { return Logger(subsystem: "com.dadi.khisso", category: "lift").error("lift_without_host: no .liftMenuHost() above the held item") }
        stage.raise(id: id, from: anchor.view, corner: corner, inset: inset, content: AnyView(item), actions: AnyView(actions()))
    }
}

extension View {
    /// Lifts this view with `actions` when it is held (or tapped, for `.tap`): Buttons with a Label, a role and an action, as
    /// a context menu takes them; a destructive role reads in danger red, and any action settles the lift.
    /// - Parameters:
    ///   - corner: the view's own corner radius, which the lifted border follows.
    ///   - inset: how far the raised surface reaches past the view; give text without a surface of its own some room.
    func liftMenu<Actions: View>(corner: CGFloat, inset: CGFloat = 0, trigger: LiftTrigger = .hold, @ViewBuilder actions: @escaping () -> Actions) -> some View {
        LiftMenu(item: self, corner: corner, inset: inset, trigger: trigger, actions: actions)
    }
}
