import SwiftUI
import UIKit

/// ComposerCarrier is how the keyboard carries the composer. It holds the composer on a canvas the size of the screen whose
/// bottom edge is tied to the keyboard's top by a layout constraint (`keyboardLayoutGuide`), so the system itself moves the
/// canvas with the keyboard: the same animation in the same commit when the keyboard comes and goes, and the same layout
/// pass when a finger drags it. The composer is never placed from a reading of where the keyboard was.
///
/// The carrier decides, at the moment the system announces the keyboard, whether it is the composer's (its field holds it)
/// and writes that to the stage (`lifted`, `keyboardTop`) on the keyboard's own spring, so the composer changes shape on
/// the motion that moves it. While another field has the keyboard the canvas stays down and the composer stays seated.
struct ComposerCarrier<Content: View>: UIViewControllerRepresentable {
    let stage: ComposerStage
    @ViewBuilder let content: Content

    func makeUIViewController(context: Context) -> ComposerCarrierController<Content> { ComposerCarrierController(stage: stage, content: content) }

    func updateUIViewController(_ controller: ComposerCarrierController<Content>, context: Context) { controller.show(content) }
}

/// The carrier's controller: the canvas, its tie to the keyboard, and what the system announces about the keyboard.
final class ComposerCarrierController<Content: View>: UIViewController {
    private let stage: ComposerStage
    private let host: UIHostingController<Content>
    /// The canvas rides the keyboard's top, and never goes below where the composer rests (`floor`).
    private var riding: NSLayoutConstraint?
    private var floor: NSLayoutConstraint?
    /// The canvas stays at the foot of the screen: the keyboard is down or another field's.
    private var resting: NSLayoutConstraint?

    init(stage: ComposerStage, content: Content) {
        self.stage = stage
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ComposerCarrierController is made in code") }

    /// Shows the composer as it is now.
    func show(_ content: Content) { host.rootView = content }

    override func loadView() { view = ComposerCarrierView(stage: stage) }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        host.didMove(toParent: self)
        (view as? ComposerCarrierView)?.canvas = host.view
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        let riding = host.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        riding.priority = .defaultHigh
        let floor = host.view.bottomAnchor.constraint(lessThanOrEqualTo: view.topAnchor, constant: 0)
        let resting = host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        (self.riding, self.floor, self.resting) = (riding, floor, resting)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.widthAnchor.constraint(equalTo: view.widthAnchor),
            host.view.heightAnchor.constraint(equalTo: view.heightAnchor),
            resting,
        ])
        let center = NotificationCenter.default
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification] {
            center.addObserver(self, selector: #selector(keyboardMoves), name: name, object: nil)
        }
        for name in [UITextView.textDidBeginEditingNotification, UITextView.textDidEndEditingNotification, UITextField.textDidBeginEditingNotification, UITextField.textDidEndEditingNotification] {
            center.addObserver(self, selector: #selector(fieldChanged), name: name, object: nil)
        }
    }

    /// True while the composer's own field holds the keyboard.
    private var holdsKeyboard: Bool {
        /// True when `view` or a view under it is the first responder.
        func first(in view: UIView) -> Bool { view.isFirstResponder || view.subviews.contains(where: first(in:)) }
        return first(in: host.view)
    }

    /// Where the composer rests on screen, which the canvas never goes below while it rides.
    private var restBottom: CGFloat {
        switch stage.rest {
        case .dock(let socket): socket.maxY
        case .slot(let slot): slot.maxY
        case .none: view.bounds.maxY
        }
    }

    /// The system announced where the keyboard is going, inside the keyboard's own animation: the canvas is tied to it or
    /// left at the foot there and then, so the system moves it with the keyboard, and the stage follows on the same spring.
    @objc private func keyboardMoves(_ note: Notification) {
        var top: CGFloat?
        if note.name != UIResponder.keyboardWillHideNotification, let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            let edge = view.convert(end, from: nil).minY
            if edge < view.bounds.maxY - 1 { top = edge }
        }
        place(keyboardTop: top, lifted: top != nil && holdsKeyboard)
        view.layoutIfNeeded()
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : Motion.keyboard) { write(keyboardTop: top, lifted: top != nil && holdsKeyboard) }
    }

    /// A field took or gave up the keyboard without the keyboard moving (the composer's from a search field's, or back):
    /// once the system has had its say, the composer goes to its place by itself.
    @objc private func fieldChanged() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let top = stage.keyboardTop else { return }
            let lifted = holdsKeyboard
            guard lifted != stage.lifted else { return }
            let reduced = UIAccessibility.isReduceMotionEnabled
            UIView.animate(withDuration: reduced ? 0 : 0.3, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                self.place(keyboardTop: top, lifted: lifted)
                self.view.layoutIfNeeded()
            }
            withAnimation(reduced ? nil : .easeOut(duration: 0.3)) { self.write(keyboardTop: top, lifted: lifted) }
        }
    }

    /// Ties the canvas to the keyboard while the composer is lifted on it; while the keyboard goes down the tie stays (the
    /// keyboard sets the canvas down) and only the floor lifts.
    private func place(keyboardTop: CGFloat?, lifted: Bool) {
        let tied = lifted || (keyboardTop == nil && riding?.isActive == true)
        resting?.isActive = !tied
        riding?.isActive = tied
        floor?.constant = lifted ? restBottom : view.bounds.maxY
        floor?.isActive = tied
    }

    private func write(keyboardTop: CGFloat?, lifted: Bool) {
        if stage.keyboardTop != keyboardTop { stage.keyboardTop = keyboardTop }
        if stage.lifted != lifted { stage.lifted = lifted }
    }
}

/// The carrier's own view: clear, and untouchable except where the composer is.
final class ComposerCarrierView: UIView {
    private let stage: ComposerStage
    weak var canvas: UIView?

    init(stage: ComposerStage) {
        self.stage = stage
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ComposerCarrierView is made in code") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let canvas, stage.frame.contains(canvas.convert(point, from: self)) else { return nil }
        return super.hitTest(point, with: event)
    }
}
