import SwiftUI
import UIKit

/// WebPageView puts a controller's WebKit view on screen, filling its frame.
struct WebPageView: UIViewRepresentable {
    let controller: WebPageController
    /// How far the page's content is inset at the foot, so the island floating over it hides nothing.
    var bottomInset: CGFloat = 0

    func makeUIView(context: Context) -> UIView { controller.view }

    func updateUIView(_ uiView: UIView, context: Context) {
        let scroll = controller.view.scrollView
        guard scroll.contentInset.bottom != bottomInset else { return }
        UIView.animate(withDuration: 0.25) {
            scroll.contentInset.bottom = bottomInset
            scroll.verticalScrollIndicatorInsets.bottom = bottomInset
        }
    }
}
