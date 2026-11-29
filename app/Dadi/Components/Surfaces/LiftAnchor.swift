import SwiftUI
import UIKit

/// An invisible marker under a held item or a lift host, whose UIKit view says where it is on screen when asked. It never
/// takes a touch, and nothing is measured until an item is actually lifted, so scrolling pays nothing for it.
struct LiftAnchor: UIViewRepresentable {
    /// Holds the marker's view once it is made.
    @MainActor
    final class Box {
        weak var view: UIView?
    }

    let box: Box

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        box.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        box.view = view
    }
}
