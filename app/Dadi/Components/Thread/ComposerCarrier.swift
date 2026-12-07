import SwiftUI
import UIKit

/// ComposerCarrier is how the keyboard carries the composer. It holds the composer on a canvas the size of the screen whose
/// foot is the composer's bottom edge, and keeps that edge to one rule by layout constraints: on the keyboard's top
/// (`keyboardLayoutGuide`, less `ComposerPlacement.keyboardGap`) and never below where the composer rests. The system
/// solves the rule in the same layout pass that moves the keyboard under a finger; while the keyboard animates by itself
/// the carrier gives the canvas the keyboard's own path held to the same rule (`ride`), so in every frame the composer is
/// on the keyboard or at rest, never between.
///
/// The carrier decides, when the system announces the keyboard, whether it is the composer's (its field holds it) and
/// writes that to the stage on the keyboard's spring, which is the one transaction the composer changes shape in. While
/// another field has the keyboard the canvas stays where the composer rests.
struct ComposerCarrier<Content: View>: UIViewControllerRepresentable {
    let stage: ComposerStage
    /// Where the composer rests, read here so the canvas follows the dock's socket as it moves.
    let rest: ComposerPlacement.Rest
    @ViewBuilder let content: Content

    func makeUIViewController(context: Context) -> ComposerCarrierController<Content> { ComposerCarrierController(stage: stage, content: content) }

    func updateUIViewController(_ controller: ComposerCarrierController<Content>, context: Context) { controller.show(content, rest: rest) }
}

/// The carrier's controller: the canvas, its tie to the keyboard, and what the system announces about the keyboard.
final class ComposerCarrierController<Content: View>: UIViewController {
    private let stage: ComposerStage
    private let host: UIHostingController<Content>
    private var rest = ComposerPlacement.Rest.none
    /// The canvas's foot on the keyboard's top; off while the keyboard is another field's.
    private var tie: NSLayoutConstraint?
    /// The canvas's foot never below where the composer rests, and there when nothing lifts it.
    private var floor: NSLayoutConstraint?
    private var seat: NSLayoutConstraint?
    /// Stands on the keyboard's top with nothing holding it back: the keyboard's own motion, as the system animates it.
    private let sentinel = UIView()

    init(stage: ComposerStage, content: Content) {
        self.stage = stage
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ComposerCarrierController is made in code") }

    /// Shows the composer as it is now, resting at `rest`.
    func show(_ content: Content, rest: ComposerPlacement.Rest) {
        host.rootView = content
        self.rest = rest
        settle()
    }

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
        sentinel.isHidden = true
        sentinel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sentinel)
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        let tie = host.view.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -ComposerPlacement.keyboardGap)
        tie.priority = .defaultHigh
        let floor = host.view.bottomAnchor.constraint(lessThanOrEqualTo: view.topAnchor)
        let seat = host.view.bottomAnchor.constraint(equalTo: view.topAnchor)
        seat.priority = .defaultLow
        (self.tie, self.floor, self.seat) = (tie, floor, seat)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.widthAnchor.constraint(equalTo: view.widthAnchor),
            host.view.heightAnchor.constraint(equalTo: view.heightAnchor),
            tie, floor, seat,
            sentinel.topAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            sentinel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sentinel.widthAnchor.constraint(equalToConstant: 1),
            sentinel.heightAnchor.constraint(equalToConstant: 1),
        ])
        let center = NotificationCenter.default
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification] {
            center.addObserver(self, selector: #selector(keyboardMoves), name: name, object: nil)
        }
        for name in [UITextView.textDidBeginEditingNotification, UITextView.textDidEndEditingNotification, UITextField.textDidBeginEditingNotification, UITextField.textDidEndEditingNotification] {
            center.addObserver(self, selector: #selector(fieldChanged), name: name, object: nil)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        settle()
        ride()
    }

    /// Where the composer rests, as the floor under the canvas.
    private func settle() {
        let bottom = ComposerPlacement.restBottom(rest, screen: view.bounds)
        guard floor?.constant != bottom else { return }
        floor?.constant = bottom
        seat?.constant = bottom
    }

    /// True while the composer's own field holds the keyboard.
    private var holdsKeyboard: Bool {
        /// True when `view` or a view under it is the first responder.
        func first(in view: UIView) -> Bool { view.isFirstResponder || view.subviews.contains(where: first(in:)) }
        return first(in: host.view)
    }

    /// The system announced where the keyboard is going, inside the keyboard's own animation: the canvas is tied to it or
    /// left at rest there and then, and the stage follows on the keyboard's spring. A keyboard going down keeps the tie it
    /// had, so it sets the composer down.
    @objc private func keyboardMoves(_ note: Notification) {
        var top: CGFloat?
        if note.name != UIResponder.keyboardWillHideNotification, let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            let edge = view.convert(end, from: nil).minY
            if edge < view.bounds.maxY - 1 { top = edge }
        }
        let lifted = top != nil && holdsKeyboard
        if top != nil { tie?.isActive = lifted }
        view.layoutIfNeeded()
        withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : Motion.keyboard) { write(keyboardTop: top, lifted: lifted) }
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
                self.tie?.isActive = lifted
                self.view.layoutIfNeeded()
            }
            withAnimation(reduced ? nil : .easeOut(duration: 0.3)) { self.write(keyboardTop: top, lifted: lifted) }
        }
    }

    private func write(keyboardTop: CGFloat?, lifted: Bool) {
        if stage.keyboardTop != keyboardTop { stage.keyboardTop = keyboardTop }
        if stage.lifted != lifted { stage.lifted = lifted }
    }

    /// Gives the canvas the keyboard's own path, held to the composer's rule, whenever the system starts animating the
    /// keyboard. Layout alone would animate the canvas straight from where it was to where it ends, parting it from the
    /// keyboard for as long as the keyboard is under the resting place; here the canvas stays at rest until the keyboard
    /// reaches it and is on the keyboard from then on (and the other way round going down). The path is read from the
    /// system's own animations on the sentinel, in the transaction that starts them, so nothing is measured after the fact.
    /// An animation of another kind than the keyboard's springs is left to layout.
    private func ride() {
        let layer = host.view.layer
        let moved = (layer.animationKeys() ?? []).filter { $0 != Self.rideKey && (layer.animation(forKey: $0) as? CAPropertyAnimation)?.keyPath?.hasPrefix("position") == true }
        guard tie?.isActive == true, !moved.isEmpty else { return }
        let now = sentinel.layer.convertTime(CACurrentMediaTime(), from: nil)
        var flights: [KeyboardFlight] = []
        for key in sentinel.layer.animationKeys() ?? [] {
            guard let animation = sentinel.layer.animation(forKey: key) as? CAPropertyAnimation, animation.keyPath?.hasPrefix("position") == true else { continue }
            guard let flight = KeyboardFlight(animation, now: now) else { return }
            flights.append(flight)
        }
        guard let duration = flights.map(\.remaining).max(), duration > 0 else { return }
        let end = sentinel.frame.minY, bottom = floor?.constant ?? view.bounds.maxY, half = layer.bounds.height / 2
        let steps = max(2, Int((duration * 240).rounded(.up)))
        let path = CAKeyframeAnimation(keyPath: "position.y")
        path.values = (0...steps).map { step in
            let after = duration * Double(step) / Double(steps)
            let top = end + flights.reduce(0) { $0 + $1.offset(after: after) }
            return ComposerPlacement.bottom(rest: bottom, keyboardTop: top) - half
        }
        path.calculationMode = .linear
        path.duration = duration
        for key in moved { layer.removeAnimation(forKey: key) }
        layer.add(path, forKey: Self.rideKey)
    }

    private static var rideKey: String { "composer.ride" }
}

/// KeyboardFlight is one of the system's animations of the keyboard's top, as put on a view that stands on it: an additive
/// spring from an offset to none.
struct KeyboardFlight {
    /// How far from its end the keyboard's top starts, down the screen.
    let from: CGFloat
    /// How long the animation has run already, and how long it runs in all.
    let elapsed: CFTimeInterval
    let duration: CFTimeInterval
    let mass: CGFloat
    let stiffness: CGFloat
    let damping: CGFloat
    let velocity: CGFloat

    /// How much longer it runs.
    var remaining: CFTimeInterval { max(0, duration - elapsed) }

    /// Reads `animation` at the layer's time `now`; nil for anything but an additive spring on the position.
    init?(_ animation: CAPropertyAnimation, now: CFTimeInterval) {
        guard let spring = animation as? CASpringAnimation, spring.isAdditive else { return nil }
        switch (spring.keyPath, spring.fromValue) {
        case ("position", let value as NSValue): from = value.cgPointValue.y
        case ("position.y", let value as NSNumber): from = CGFloat(value.doubleValue)
        case ("position.x", _): from = 0
        default: return nil
        }
        elapsed = spring.beginTime > 0 ? max(0, now - spring.beginTime) : 0
        (duration, mass, stiffness, damping, velocity) = (spring.duration, spring.mass, spring.stiffness, spring.damping, spring.initialVelocity)
    }

    /// Makes the flight of a spring from `from`, for a test.
    init(from: CGFloat, duration: CFTimeInterval, mass: CGFloat, stiffness: CGFloat, damping: CGFloat) {
        (self.from, elapsed, self.duration, self.mass, self.stiffness, self.damping, velocity) = (from, 0, duration, mass, stiffness, damping, 0)
    }

    /// How far from its end the keyboard's top is `after` seconds from now.
    func offset(after: CFTimeInterval) -> CGFloat {
        let time = elapsed + after
        guard time < duration else { return 0 }
        return from * (1 - Self.response(mass: mass, stiffness: stiffness, damping: damping, velocity: velocity, at: time))
    }

    /// A spring's progress from 0 to 1 at `time`, for a unit mass-spring-damper released with `velocity`.
    static func response(mass: CGFloat, stiffness: CGFloat, damping: CGFloat, velocity: CGFloat, at time: CFTimeInterval) -> CGFloat {
        let natural = (stiffness / mass).squareRoot(), ratio = damping / (2 * (stiffness * mass).squareRoot())
        let decay = exp(-ratio * natural * time)
        if abs(ratio - 1) < 0.001 { return 1 - decay * (1 + (natural - velocity) * time) }
        if ratio < 1 {
            let damped = natural * (1 - ratio * ratio).squareRoot()
            return 1 - decay * (cos(damped * time) + (ratio * natural - velocity) / damped * sin(damped * time))
        }
        let rate = natural * (ratio * ratio - 1).squareRoot()
        return 1 - decay * (cosh(rate * time) + (ratio * natural - velocity) / rate * sinh(rate * time))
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
