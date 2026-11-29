import SwiftUI
import UIKit

/// Press and hold as UIKit recognises it: 0.4 s still within 10 pt. A UIKit recogniser rather than SwiftUI's long press
/// gesture, because it fails as soon as a scroll or the drawer's swipe moves 10 pt. It recognises alongside the gestures under it
/// (SwiftUI otherwise lets a Button's own gesture win and the hold never begins), and cancels them when it begins, so a held
/// card neither scrolls nor opens.
struct LiftPress: UIGestureRecognizerRepresentable {
    /// Called once, when the hold is recognised.
    let began: () -> Void

    /// Lets the hold run beside the gestures of the view it is on, and cancels them once it begins.
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var tracking: [WeakRecognizer] = []

        /// Every gesture tracks beside the hold (a moving finger fails the hold itself); each is remembered so the hold can
        /// cancel it once it begins.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            tracking.append(WeakRecognizer(recognizer: other))
            return true
        }

        /// Cancels the gestures tracking beside the hold, so the Button under a held card does not also open it on release.
        func cancelOthers() {
            for other in tracking.compactMap(\.recognizer) where other.isEnabled {
                other.isEnabled = false
                other.isEnabled = true
            }
            tracking.removeAll()
        }
    }

    /// A recogniser held without keeping it alive.
    struct WeakRecognizer {
        weak var recognizer: UIGestureRecognizer?
    }

    /// Makes the delegate.
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    /// Makes the long-press recogniser.
    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.4
        press.allowableMovement = 10
        press.delegate = context.coordinator
        return press
    }

    /// Lifts once the hold begins.
    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began:
            context.coordinator.cancelOthers()
            began()
        case .ended:
            context.coordinator.cancelOthers()
        default:
            break
        }
    }
}
