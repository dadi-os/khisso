import SwiftUI
import UIKit

/// ComposerTracker is the composer's eyes in UIKit. It reads, on every frame it moves, where the dock's socket is drawn
/// (the system moves it when the tab bar minimises, so it reads the presentation layer on a display link that runs only
/// while the socket moves), and writes it to the stage in its own coordinates (it fills the screen, so they are the
/// composer's too). The keyboard is not read here: the system carries the composer with it (ComposerCarrier). It also tells the keyboard
/// how far above itself a downward drag takes hold (`padding`), and sets the lifted composer down on a tap or a drag down
/// on the page above it, in a thread and under Talk to Dadi alike.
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

/// The tracker's view: a clear, untouchable view over the screen.
final class ComposerTrackerView: UIView, UIGestureRecognizerDelegate {
    private let stage: ComposerStage
    private var link: CADisplayLink?
    /// Frames in a row in which the socket did not move; the link pauses after `patience` of them.
    private var still = 0
    private static let patience = 40
    /// A tap or a drag down on the page above the lifted composer, watched on the window beside whatever else the touch does.
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(setDown))
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(dragged))
    /// How far down a drag on the page goes before it sets the composer down.
    private static let pull: CGFloat = 28

    init(stage: ComposerStage) {
        self.stage = stage
        super.init(frame: .zero)
        isUserInteractionEnabled = false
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

    /// Lets the keyboard go, which sets the composer down with it.
    @objc private func setDown() {
        window?.endEditing(true)
    }

    /// A drag down on the page sets the composer down once it has gone `pull`, unless the finger has reached the keyboard's
    /// own hold (the dismiss padding), where the keyboard and the composer follow it instead.
    @objc private func dragged() {
        let moved = pan.translation(in: self)
        guard pan.state == .changed, moved.y > Self.pull, moved.y > abs(moved.x) * 1.5 else { return }
        guard pan.location(in: self).y < (stage.keyboardTop ?? bounds.maxY) - stage.dismissPadding else { return }
        setDown()
    }

    private func wake() {
        still = 0
        link?.isPaused = false
    }

    @objc private func tick(_ frame: CADisplayLink) {
        guard let window else { return }
        var socket: CGRect?
        if let view = stage.socketView, view.window === window {
            let layer = view.layer.presentation() ?? view.layer
            socket = convert(layer.convert(layer.bounds, to: window.layer.presentation() ?? window.layer), from: nil)
        }
        if Self.same(stage.socket, socket) {
            still += 1
        } else {
            stage.socket = socket
            still = 0
        }
        if still > Self.patience { link?.isPaused = true }
    }

    private static func same(_ a: CGRect?, _ b: CGRect?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): abs(a.minX - b.minX) < 0.05 && abs(a.minY - b.minY) < 0.05 && abs(a.width - b.width) < 0.05 && abs(a.height - b.height) < 0.05
        default: false
        }
    }
}
