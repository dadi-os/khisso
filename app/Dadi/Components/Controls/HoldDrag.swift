import SwiftUI
import UIKit

/// HoldDrag lets a HoldCell be moved by a hold and then a move: a finger that rests on the cell for a moment and then
/// travels takes the cell along; one that keeps still gets the cell's menu as before. Once the menu is open the system
/// gives the touch to the menu, so the move starts before it. The cells of one list share a `field`, which says where
/// the finger is among them as it moves; the list decides what that means.
struct HoldDrag {
    /// What the cell is, as its list reads it.
    let key: String
    /// The list's cells, and what hears the move.
    let field: HoldDragField
}

/// Where a moving cell's finger is among the cells of its list.
enum HoldDragSpot: Equatable {
    /// On the cell `key`, in its upper or lower half.
    case on(String, upper: Bool)
    /// On no cell: between the nearest cell above and the nearest below (nil at an end of the list), nearer the one above
    /// or the one below.
    case between(above: String?, below: String?, nearerAbove: Bool)
}

/// The cells of one list that can be moved, and the list's ears for a move: `began` when a held cell first moves, `moved`
/// as the finger goes (only when the spot changes), `ended` when it lets go (true) or the touch is taken away (false).
@MainActor
final class HoldDragField {
    /// A cell has left its place: its key.
    var began: (String) -> Void = { _ in }
    /// The finger is somewhere else among the cells.
    var moved: (HoldDragSpot) -> Void = { _ in }
    /// The move is over; true when the finger let go, false when the touch was taken away.
    var ended: (Bool) -> Void = { _ in }

    private var cells: [String: WeakCell] = [:]
    private var last: HoldDragSpot?

    private struct WeakCell {
        weak var view: UIView?
    }

    /// Notes that `view` draws the cell `key`.
    func hold(_ view: UIView, as key: String) {
        if cells[key]?.view !== view { cells[key] = WeakCell(view: view) }
    }

    /// Where `point` of the window is among the cells that are on screen now.
    func spot(at point: CGPoint) -> HoldDragSpot {
        var above: (key: String, gap: CGFloat)?, below: (key: String, gap: CGFloat)?
        for (key, cell) in cells {
            guard let view = cell.view, view.window != nil else { continue }
            let frame = view.convert(view.bounds, to: nil)
            if point.y >= frame.minY && point.y < frame.maxY { return .on(key, upper: point.y < frame.midY) }
            if frame.maxY <= point.y, above.map({ point.y - frame.maxY < $0.gap }) ?? true { above = (key, point.y - frame.maxY) }
            if frame.minY > point.y, below.map({ frame.minY - point.y < $0.gap }) ?? true { below = (key, frame.minY - point.y) }
        }
        return .between(above: above?.key, below: below?.key, nearerAbove: (above?.gap ?? .infinity) <= (below?.gap ?? Spacing.x2))
    }

    /// The finger is at `point` of the window.
    func move(to point: CGPoint) {
        let now = spot(at: point)
        guard now != last else { return }
        last = now
        moved(now)
    }

    /// The move is over.
    func end(dropped: Bool) {
        last = nil
        ended(dropped)
    }
}

/// HoldMover is the move itself for one HoldCellView, read from the cell's raw touch (``HoldTouches``; the cell's other
/// recognizers hear a touch only once the scroll has let it go): a finger that has rested, less long than the menu's
/// hold, and then travels. Past a small distance it floats a picture of the cell under the finger, with a tap of the
/// haptic engine, and tells the field where the finger is until it lets go. A finger that travels before it has rested
/// is a scroll and is left alone, and the menu's hold fails by itself once the finger has moved.
@MainActor
final class HoldMover {
    /// What the cell carries now; nil while it stays in place.
    var drag: HoldDrag?
    /// The cell's raw touch; the cell adds it to itself.
    let touches = HoldTouches()
    /// How long the finger rests before a move takes the cell.
    static let rest: TimeInterval = 0.25
    /// How far the finger travels before the cell goes with it.
    static let slack: CGFloat = 6

    private var start = CGPoint.zero
    private var down: TimeInterval = 0
    /// False once this touch has travelled without resting: it is a scroll.
    private var mayMove = false
    private var float: UIView?
    /// Where the float's centre is from the finger.
    private var grip = CGSize.zero

    init() {
        touches.heard = { [weak self] phase, touch in self?.track(phase, touch) }
    }

    /// Notes that `view` is the cell, so the field finds it under a finger.
    func place(in view: UIView) {
        if let drag { drag.field.hold(view, as: drag.key) }
    }

    /// Follows the cell's touch from its first moment to its last.
    private func track(_ phase: UITouch.Phase, _ touch: UITouch) {
        guard let view = touches.view, let drag else { return }
        let point = touch.location(in: nil)
        switch phase {
        case .began:
            (start, down, mayMove) = (point, touch.timestamp, true)
        case .moved:
            if float == nil {
                guard mayMove, hypot(point.x - start.x, point.y - start.y) > Self.slack else { return }
                guard touch.timestamp - down >= Self.rest else { return mayMove = false }
                lift(view, at: point)
                guard float != nil else { return mayMove = false }
                drag.field.began(drag.key)
            }
            float?.center = CGPoint(x: point.x + grip.width, y: point.y + grip.height)
            drag.field.move(to: point)
        case .ended, .cancelled:
            guard float != nil else { return }
            let gone = float
            float = nil
            UIView.animate(withDuration: 0.18) { gone?.alpha = 0 } completion: { _ in gone?.removeFromSuperview() }
            drag.field.end(dropped: phase == .ended)
        default:
            break
        }
    }

    /// Floats a picture of the cell over the window and takes the touch from what scrolls under it.
    private func lift(_ view: UIView, at point: CGPoint) {
        var above = view.superview
        while let current = above {
            for pan in current.gestureRecognizers ?? [] where pan is UIPanGestureRecognizer && pan.isEnabled {
                pan.isEnabled = false
                pan.isEnabled = true
            }
            above = current.superview
        }
        guard let window = view.window, let picture = view.snapshotView(afterScreenUpdates: false) else { return }
        let frame = view.convert(view.bounds, to: nil)
        let card = UIView(frame: frame)
        card.backgroundColor = .boneRaised
        card.layer.cornerRadius = (view as? HoldCellView)?.corner ?? Radius.card
        card.layer.cornerCurve = .continuous
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.18
        card.layer.shadowRadius = 14
        card.layer.shadowOffset = CGSize(width: 0, height: 6)
        card.isUserInteractionEnabled = false
        picture.frame = card.bounds
        card.addSubview(picture)
        window.addSubview(card)
        grip = CGSize(width: frame.midX - point.x, height: frame.midY - point.y)
        float = card
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

/// HoldTouches hears one finger on a cell as it happens and never recognizes anything, so it takes nothing from the
/// tap, the menu or the scroll.
final class HoldTouches: UIGestureRecognizer {
    /// Each phase of the finger that went down first.
    var heard: (UITouch.Phase, UITouch) -> Void = { _, _ in }
    private weak var finger: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        heard(.began, touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        if let finger, touches.contains(finger) { heard(.moved, finger) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        heard(.ended, finger)
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let finger, touches.contains(finger) else { return }
        heard(.cancelled, finger)
        state = .failed
    }

    override func reset() {
        finger = nil
    }
}
