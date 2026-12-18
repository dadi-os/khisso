import SwiftUI
import UIKit

/// WebPageView puts a controller's WebKit view on screen, filling its frame.
struct WebPageView: UIViewRepresentable {
    let controller: WebPageController

    func makeUIView(context: Context) -> UIView { controller.view }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
