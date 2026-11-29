import SwiftUI
import UIKit

/// Keeps the system's left-edge swipe back working on a navigation stack whose bar is hidden. UIKit's navigation controller
/// declines to start its interactive pop while its bar is hidden, so a pushed page drawn under Home's own floating bar could
/// only go back by a tap. Placed in a pushed page, it gives that stack's pop recogniser a delegate that lets it begin whenever
/// there is a page to go back from; the swipe, its animation and its cancel stay the system's.
struct SwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Probe { Probe() }

    func updateUIViewController(_ controller: Probe, context: Context) {}

    /// Finds the navigation controller it is pushed in and lets its pop recogniser begin.
    final class Probe: UIViewController, UIGestureRecognizerDelegate {
        private weak var stack: UINavigationController?

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let stack = navigationController, let pop = stack.interactivePopGestureRecognizer else { return }
            self.stack = stack
            pop.delegate = self
            pop.isEnabled = true
        }

        /// Begins whenever the stack has a page under the top one.
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            (stack?.viewControllers.count ?? 0) > 1
        }
    }
}
