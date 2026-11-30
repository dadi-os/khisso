import SwiftUI
import UIKit

/// ThreadScroller carries a thread to its newest message the way a finger does: it ends any momentum, then moves the
/// thread's own scroll view a little on every screen refresh along an ease-out curve, re-reading where the end is each frame.
///
/// It never animates SwiftUI's scroll position. An animated `scrollTo` runs inside an animation transaction, so the rows the
/// lazy stack builds and measures on the way (it only had estimated heights for them) take their corrected places animated
/// too, sliding up and down across each other before the list lands. Moved frame by frame, the stack lays rows out exactly as
/// it does under a drag or a fling: each frame is a plain offset, a row measured late only moves the end the next frame aims
/// at, and the content settles at the true bottom.
@MainActor
final class ThreadScroller: NSObject {
    /// How long the scroll to the newest message takes.
    static let duration: CFTimeInterval = 0.4

    private weak var scrollView: UIScrollView?
    private var link: CADisplayLink?
    private var began: CFTimeInterval = 0
    /// The curve's progress at the previous frame, so each frame covers its own share of what is left.
    private var covered: Double = 0

    /// The probe that finds the scroll view this scroller drives; place it inside the scroll view's content.
    func probe() -> some View {
        ScrollViewProbe { [weak self] in self?.scrollView = $0 }
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }

    /// Scrolls to the end of the thread: over ``duration`` on an ease-out curve, or at once when `animated` is false (Reduce
    /// Motion). A finger on the list ends it where it is.
    func toBottom(animated: Bool) {
        guard let view = scrollView else { return }
        stop()
        view.setContentOffset(view.contentOffset, animated: false)
        guard animated else {
            view.contentOffset.y = Self.bottom(of: view)
            return
        }
        began = CACurrentMediaTime()
        covered = 0
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Ends a scroll in flight where it is.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let view = scrollView, !view.isTracking else { return stop() }
        let progress = min(1, (link.targetTimestamp - began) / Self.duration)
        let eased = 1 - pow(1 - progress, 3)
        let share = covered >= 1 ? 1 : (eased - covered) / (1 - covered)
        covered = eased
        let current = view.contentOffset.y
        let target = Self.bottom(of: view)
        view.contentOffset.y = progress >= 1 ? target : current + (target - current) * share
        if progress >= 1 { stop() }
    }

    /// The offset that shows the end of the content above the bottom inset (the composer, the dock or the keyboard).
    private static func bottom(of view: UIScrollView) -> CGFloat {
        let inset = view.adjustedContentInset
        return max(-inset.top, view.contentSize.height - view.bounds.height + inset.bottom)
    }
}

/// A zero-sized view that hands its nearest enclosing `UIScrollView` to `found` once it is in a window.
private struct ScrollViewProbe: UIViewRepresentable {
    let found: (UIScrollView) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.found = found
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.found = found
    }
}

/// The UIKit side of ``ScrollViewProbe``: walks up its superviews to the scroll view when it joins a window.
private final class ProbeView: UIView {
    var found: ((UIScrollView) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        var ancestor = superview
        while let view = ancestor, !(view is UIScrollView) { ancestor = view.superview }
        if let scrollView = ancestor as? UIScrollView { found?(scrollView) }
    }
}
