import SwiftUI
import UIKit
import os

/// What a surface is lifting right now: the one held item, raised over a lightly dimmed screen with its menu beside it. A
/// `.liftMenuHost()` owns one and draws it; every `.liftMenu` below the host lifts through it, so only one item is up at a
/// time and the content under it never moves.
@MainActor
@Observable
final class LiftStage {
    /// One held item: a copy of it drawn exactly where it sits, and the menu that goes with it.
    struct Lift: Identifiable {
        let id: UUID
        /// Where the item sits, in the host's coordinates (the full screen, safe areas included).
        let frame: CGRect
        /// The item's own corner radius, which its border follows.
        let corner: CGFloat
        /// How far the raised surface and its border reach past the item, for an item drawn without a surface of its own.
        let inset: CGFloat
        let content: AnyView
        let actions: AnyView
    }

    private(set) var lift: Lift?
    /// True while the lift is up; it turns false first when it settles back, and the lift is removed after.
    private(set) var raised = false
    /// Bumped each time an item is lifted, for the selection haptic.
    private(set) var lifts = 0
    /// Bumped once a lift has risen, for the light impact that follows the selection.
    private(set) var settles = 0
    /// The host's marker, which items measure their place against.
    let host = LiftAnchor.Box()

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "lift")

    /// Lifts the item marked by `item` with `actions`, unless another is already up.
    func raise(id: UUID, from item: UIView?, corner: CGFloat, inset: CGFloat, content: AnyView, actions: AnyView) {
        guard lift == nil else { return }
        guard let item, let surface = host.view, item.window != nil, item.window == surface.window else {
            Self.log.error("lift_without_host: no .liftMenuHost() above the held item, or it is off screen")
            return
        }
        lift = Lift(id: id, frame: item.convert(item.bounds, to: surface), corner: corner, inset: inset, content: content, actions: actions)
        lifts += 1
        withAnimation(Motion.snap) { raised = true } completion: { [weak self] in self?.settles += 1 }
    }

    /// Settles the lifted item back with a quick fade, then hands its place back to the item itself.
    func drop() {
        guard lift != nil, raised else { return }
        withAnimation(Motion.fast) { raised = false } completion: { [weak self] in
            guard let self, !self.raised else { return }
            self.lift = nil
        }
    }

    /// The gap between the lifted item and its menu.
    nonisolated static let gap: CGFloat = 8
    /// How much a held item grows.
    nonisolated static let scale: CGFloat = 1.02

    /// The top-left corner of a `menu` for an item at `item`, inside `bounds` less `insets`: under the item when it fits, over
    /// it when that fits, else at the foot of the screen over the item. It lines up with the item's leading edge, or its
    /// trailing edge for an item that leans right (Ankur's bubbles), and stays inside a 16 pt gutter.
    nonisolated static func menuOrigin(item: CGRect, menu: CGSize, bounds: CGSize, insets: EdgeInsets) -> CGPoint {
        let lifted = item.insetBy(dx: -item.width * (scale - 1) / 2, dy: -item.height * (scale - 1) / 2)
        let gutter: CGFloat = 16
        let top = insets.top + gap
        let bottom = bounds.height - insets.bottom - gap
        let y: CGFloat
        if lifted.maxY + gap + menu.height <= bottom {
            y = lifted.maxY + gap
        } else if lifted.minY - gap - menu.height >= top {
            y = lifted.minY - gap - menu.height
        } else {
            y = max(top, bottom - menu.height)
        }
        let leansRight = item.midX > bounds.width / 2 && item.width < bounds.width * 0.9
        let x = leansRight ? lifted.maxX - menu.width : lifted.minX
        return CGPoint(x: min(max(gutter, x), max(gutter, bounds.width - gutter - menu.width)), y: y)
    }
}
