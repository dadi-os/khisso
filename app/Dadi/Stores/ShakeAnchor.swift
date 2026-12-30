import UIKit

/// ShakeAnchor gives the system someone to ask when the phone is shaken. Its undo alert reads the undo manager of the
/// first responder, and a page with no field being typed in has none, so the shake would do nothing. The anchor is an
/// empty view in the key window that takes that place while nothing is being typed; its undo manager is the window's,
/// the one the ``UndoLedger`` writes to. A field takes the place from it when tapped, and keeps its own undo.
@MainActor
final class ShakeAnchor: UIView {
    private static let shared = ShakeAnchor(frame: .zero)
    /// The first responder found by `settle`, for the length of that call.
    private static weak var found: UIResponder?

    override var canBecomeFirstResponder: Bool { true }

    /// Takes the first responder's place in the key window unless something is being typed in.
    static func settle() {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        found = nil
        UIApplication.shared.sendAction(#selector(UIResponder.shakeAnchorFound(_:)), to: nil, from: nil, for: nil)
        guard !(found is UIKeyInput), found !== shared else { return }
        if shared.window !== window {
            shared.isHidden = true
            window.addSubview(shared)
        }
        shared.becomeFirstResponder()
    }

    /// Notes `responder` as the one `settle` asked for.
    fileprivate static func note(_ responder: UIResponder) {
        found = responder
    }
}

extension UIResponder {
    /// Answers ``ShakeAnchor/settle()``'s question: sent to nobody in particular, it lands on the first responder.
    @objc fileprivate func shakeAnchorFound(_ sender: Any?) {
        MainActor.assumeIsolated { ShakeAnchor.note(self) }
    }
}
