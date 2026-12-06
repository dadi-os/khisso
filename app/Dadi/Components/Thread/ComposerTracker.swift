import SwiftUI
import UIKit

/// ComposerTracker reads, on every frame they move, where the keyboard's top and the dock's socket are drawn, and writes them
/// to the stage in its own coordinates (it fills the composer's layer, so they are the composer's too). Both are moved by the system (the keyboard by its own animation or by a finger dragging it down, the socket
/// by the tab bar minimising), so it reads their presentation layers on a display link instead of guessing their curves: the
/// composer placed from these values moves with them whatever moves them, and stops when they stop. What is drawn from a
/// reading reaches the screen one frame later, so the keyboard's top is written where it will be then (ComposerPlacement.lead):
/// the row rides the keyboard's top on the frame it is drawn, not a frame behind it. The link runs only while
/// something is moving. It also tells the keyboard how far above itself a downward drag takes hold (`padding`), and
/// asks the lifted composer down (`leaving`) on a tap or a drag down on the page above it, in a thread and under Talk to Dadi alike.
struct ComposerTracker: UIViewRepresentable {
    let stage: ComposerStage
    /// How far above the keyboard a downward drag takes hold of it.
    let padding: CGFloat

    func makeUIView(context: Context) -> ComposerTrackerView { ComposerTrackerView(stage: stage) }

    func updateUIView(_ view: ComposerTrackerView, context: Context) { view.setDismissPadding(padding) }
}

/// SocketProbe stands in the dock's socket so the tracker can read where the socket is drawn.
struct SocketProbe: UIViewRepresentable {
    let stage: ComposerStage

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        stage.socketView = view
        stage.wake()
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

/// The tracker's view: a clear, untouchable view over the window holding a probe pinned to the keyboard's layout guide.
final class ComposerTrackerView: UIView, UIGestureRecognizerDelegate {
    private let stage: ComposerStage
    private let probe = UIView()
    private var link: CADisplayLink?
    /// Frames in a row in which nothing moved; the link pauses after `patience` of them.
    private var still = 0
    /// The keyboard's top as drawn at the last tick, and when, from which its speed is read.
    private var lastTop: CGFloat?
    private var lastTime: CFTimeInterval = 0
    private static let patience = 40
    /// The guide's top and this view's size as last laid out: the tracker wakes only when one of them changes.
    private var guideTop: CGFloat = -1
    private var laidOut: CGSize = .zero
    /// A tap or a drag down on the page above the lifted composer, watched on the window beside whatever else the touch does.
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(setDown))
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(dragged))
    /// How far down a drag on the page goes before it sets the composer down.
    private static let pull: CGFloat = 28

    init(stage: ComposerStage) {
        self.stage = stage
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        probe.isHidden = true
        probe.translatesAutoresizingMaskIntoConstraints = false
        addSubview(probe)
        keyboardLayoutGuide.usesBottomSafeArea = false
        NSLayoutConstraint.activate([
            probe.topAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
            probe.leadingAnchor.constraint(equalTo: leadingAnchor),
            probe.widthAnchor.constraint(equalToConstant: 1),
            probe.heightAnchor.constraint(equalToConstant: 1),
        ])
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardMoves), name: name, object: nil)
        }
        stage.wake = { [weak self] in self?.wake() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("ComposerTrackerView is made in code") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        link?.invalidate()
        link = nil
        for recognizer in [tap, pan] {
            recognizer.view?.removeGestureRecognizer(recognizer)
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            window?.addGestureRecognizer(recognizer)
        }
        guard window != nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        wake()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard probe.frame.minY != guideTop || bounds.size != laidOut else { return }
        (guideTop, laidOut) = (probe.frame.minY, bounds.size)
        readKeyboardTarget()
        wake()
    }

    /// Sets how far above the keyboard a downward drag takes hold of it, here and on the window's own guide.
    func setDismissPadding(_ padding: CGFloat) {
        guard keyboardLayoutGuide.keyboardDismissPadding != padding else { return }
        keyboardLayoutGuide.keyboardDismissPadding = padding
        window?.rootViewController?.view.keyboardLayoutGuide.keyboardDismissPadding = padding
    }

    /// The composer's top edge while it is lifted, tray included: touches above it are the page's.
    private var composerTop: CGFloat { (stage.keyboardTop ?? bounds.maxY) - stage.reserve }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        // Only the page: menus and sheets stand in the window beside the root view, and leave the composer up.
        guard stage.lifted, let page = window?.rootViewController?.view, touch.view?.isDescendant(of: page) == true else { return false }
        return touch.location(in: self).y < composerTop
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    @objc private func setDown() {
        stage.leaving = true
    }

    /// A drag down on the page sets the composer down once it has gone `pull`, unless the finger has reached the keyboard's
    /// own hold (the dismiss padding), where the keyboard and the composer follow it instead.
    @objc private func dragged() {
        let moved = pan.translation(in: self)
        guard pan.state == .changed, moved.y > Self.pull, moved.y > abs(moved.x) * 1.5 else { return }
        guard pan.location(in: self).y < (stage.keyboardTop ?? bounds.maxY) - stage.dismissPadding else { return }
        setDown()
    }

    @objc private func keyboardMoves(_ note: Notification) {
        if note.name != UIResponder.keyboardWillHideNotification, let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            let top = convert(end, from: nil).minY
            stage.keyboardFull = top < bounds.maxY - 1 ? top : nil
        }
        setNeedsLayout()
        wake()
    }

    private func wake() {
        if link?.isPaused != false { lastTop = nil }
        still = 0
        link?.isPaused = false
    }

    /// Where the keyboard is going: up while the guide's own top is above the bottom of the screen.
    private func readKeyboardTarget() {
        let up = probe.frame.minY < bounds.maxY - 1
        if stage.keyboardUp != up { stage.keyboardUp = up }
    }

    @objc private func tick(_ frame: CADisplayLink) {
        guard let window else { return }
        let drawn = probe.layer.presentation() ?? probe.layer
        let top = drawn.frame.minY
        let lead = lastTop.map { last in
            ComposerPlacement.lead(top: top, last: last, elapsed: frame.timestamp - lastTime, ahead: frame.targetTimestamp - frame.timestamp,
                                   full: stage.keyboardFull ?? top, bottom: bounds.maxY)
        } ?? top
        (lastTop, lastTime) = (top, frame.timestamp)
        let keyboardTop: CGFloat? = top < bounds.maxY - 0.5 ? lead : nil
        var socket: CGRect?
        if let view = stage.socketView, view.window === window {
            let layer = view.layer.presentation() ?? view.layer
            socket = convert(layer.convert(layer.bounds, to: window.layer.presentation() ?? window.layer), from: nil)
        }
        var moved = false
        if !Self.same(stage.keyboardTop, keyboardTop) { stage.keyboardTop = keyboardTop; moved = true }
        if !Self.same(stage.socket, socket) { stage.socket = socket; moved = true }
        still = moved ? 0 : still + 1
        if still > Self.patience { link?.isPaused = true }
    }

    private static func same(_ a: CGFloat?, _ b: CGFloat?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): abs(a - b) < 0.05
        default: false
        }
    }

    private static func same(_ a: CGRect?, _ b: CGRect?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): abs(a.minX - b.minX) < 0.05 && abs(a.minY - b.minY) < 0.05 && abs(a.width - b.width) < 0.05 && abs(a.height - b.height) < 0.05
        default: false
        }
    }
}
