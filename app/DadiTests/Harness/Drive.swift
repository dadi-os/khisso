import SwiftUI
import UIKit
@testable import Khisso

/// Taps what a person would, through the accessibility tree and UIKit's alerts.
@MainActor
enum Drive {
    static func top(_ window: UIWindow) -> UIViewController? {
        var controller = window.rootViewController
        while let next = controller?.presentedViewController { controller = next }
        return controller
    }

    static func find(_ label: String, in root: NSObject, depth: Int = 0) -> NSObject? {
        guard depth < 200 else { return nil }
        if root.isAccessibilityElement, root.accessibilityLabel == label { return root }
        let count = root.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let element = root.accessibilityElement(at: index) as? NSObject, let found = find(label, in: element, depth: depth + 1) { return found }
            }
        }
        for case let element as NSObject in root.accessibilityElements ?? [] {
            if let found = find(label, in: element, depth: depth + 1) { return found }
        }
        if let view = root as? UIView {
            for sub in view.subviews { if let found = find(label, in: sub, depth: depth + 1) { return found } }
        }
        return nil
    }

    /// Presses `label`; true when something answered.
    static func tap(_ label: String, text: String?, window: UIWindow) -> Bool {
        guard let controller = top(window) else { return false }
        if let alert = controller as? UIAlertController {
            if let text, let field = alert.textFields?.first {
                field.text = text
                field.sendActions(for: .editingChanged)
                NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: field)
            }
            guard let action = alert.actions.first(where: { $0.title == label }) else { return false }
            typealias Handler = @convention(block) (UIAlertAction) -> Void
            if let block = action.value(forKey: "handler") { unsafeBitCast(block as AnyObject, to: Handler.self)(action) }
            alert.dismiss(animated: false)
            return true
        }
        guard let element = find(label, in: controller.view) ?? find(label, in: window) else { return false }
        return element.accessibilityActivate()
    }

    /// Types `text` into the first text field or text view in the window, as the keyboard would.
    static func type(_ text: String, window: UIWindow) -> Bool {
        func field(in view: UIView) -> UIView? {
            if view is UITextField || view is UITextView { return view }
            for sub in view.subviews { if let found = field(in: sub) { return found } }
            return nil
        }
        guard let root = top(window)?.view, let target = field(in: root) ?? field(in: window) else { return false }
        if let view = target as? UITextView {
            view.becomeFirstResponder()
            view.insertText(text)
        } else if let view = target as? UITextField {
            view.becomeFirstResponder()
            view.insertText(text)
        }
        return true
    }

    /// The thread's own scroll view: the tallest scroll view in the window.
    static func threadScrollView(_ window: UIWindow) -> UIScrollView? {
        var found: UIScrollView?
        func walk(_ view: UIView) {
            if let scroll = view as? UIScrollView, !(view is UITextView), scroll.bounds.height > (found?.bounds.height ?? 200) { found = scroll }
            view.subviews.forEach(walk)
        }
        walk(window)
        return found
    }

    /// Scrolls the thread to its top, or back to its end as a fling that comes to rest there does (animated, so the scroll
    /// view's own end and the thread's following of it both run).
    static func scrollThread(_ window: UIWindow, toEnd: Bool) {
        guard let view = threadScrollView(window) else { return }
        let inset = view.adjustedContentInset
        let y = toEnd ? max(-inset.top, view.contentSize.height - view.bounds.height + inset.bottom) : -inset.top
        view.setContentOffset(CGPoint(x: view.contentOffset.x, y: y), animated: true)
    }
}
