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
    /// True when the end moved while the list was held or still moving, so it goes to the new end once it comes to rest near it.
    private var drifted = false
    /// How many row height transitions are running; while any is, the end is not followed (see `hold`).
    private var holds = 0
    /// Where a scroll in flight ends, when it is not the end of the thread (`show`); nil follows the end.
    private var goal: CGFloat?

    /// How near the end, in points, the list counts as resting at it and so follows it as it grows: about one row.
    private static let slack: CGFloat = 56
    /// How far from the end a list coming to rest may be and still be carried to an end that moved while it moved.
    private static let reach: CGFloat = 120

    /// The id of the view at the end of the thread's content, which `reveal` scrolls to.
    static let end = "thread-end"

    /// Scrolls the thread's own list to its end through SwiftUI (`ScrollViewReader.scrollTo` on ``end``, unanimated), which
    /// builds the rows it lands among; set by the thread. A jump made by setting the scroll view's offset alone can land among
    /// rows the lazy stack has not built (it only had estimated heights for them), which stay blank until a real scroll.
    var reveal: (() -> Void)?

    /// The probe that finds the scroll view this scroller drives; place it inside the scroll view's content. The first time it
    /// finds it, the thread is revealed at its end once its first layout is done.
    func probe() -> some View {
        ScrollViewProbe { [weak self] view in
            guard let self else { return }
            let first = scrollView == nil
            drive(view)
            if first { DispatchQueue.main.async { [weak self] in self?.reveal?() } }
        }
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }

    /// Makes `view` the scroll view this scroller drives: the one the probe found, or a test's own.
    func drive(_ view: UIScrollView) {
        scrollView = view
    }

    /// Scrolls to the end of the thread: over ``duration`` on an ease-out curve, or at once when `animated` is false (Reduce
    /// Motion). A finger on the list ends it where it is.
    func toBottom(animated: Bool) {
        guard let view = scrollView else { return }
        stop()
        goal = nil
        view.setContentOffset(view.contentOffset, animated: false)
        guard animated else { return land(view) }
        start()
    }

    /// Brings a block that just opened into view, as the scroll to the end moves (`animated`), when its foot lies below what
    /// is visible: just far enough to show all of it, or, when it is taller than the screen, its top under the bar. A block
    /// already in view (an older work block opened mid-thread) leaves the list where it is. `frame` is in the scroll view's own
    /// coordinates (`.scrollView`).
    func show(_ frame: CGRect, animated: Bool) {
        guard let view = scrollView, link == nil, !view.isTracking, !view.isDecelerating else { return }
        let inset = view.adjustedContentInset
        let visibleBottom = view.bounds.height - inset.bottom
        guard frame.maxY > visibleBottom + 1 else { return }
        let room = visibleBottom - inset.top
        let delta = frame.height > room ? frame.minY - inset.top : frame.maxY - visibleBottom
        guard delta > 0 else { return }
        let target = min(view.contentOffset.y + delta, Self.bottom(of: view))
        guard animated else { view.contentOffset.y = target; return }
        goal = target
        start()
    }

    /// Starts moving the list frame by frame toward `goal`, or the end when it is nil.
    private func start() {
        began = CACurrentMediaTime()
        covered = 0
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Keeps the thread at its end while it rests there. The list is anchored to its bottom once, as it opens, but its rows have
    /// estimated heights until they are built (a history that arrives after the first frame, a row measured late) and the
    /// bottom inset changes under it (the dock expanding as the reader comes back down, the keyboard): each of those moves the
    /// end without moving the list, which then rests short of it, blank or under the composer and the dock. So whenever the
    /// content's height, the bottom inset or the visible height changes while the list was at the end, it is put at the new
    /// end at once, as a plain offset (no animation, so rows measured on the way never slide). While the list is held or still
    /// moving (the dock expands during the scroll back down), it waits until the list comes to rest (`settled`).
    func keepEnd(from old: ScrollGeometry, to new: ScrollGeometry) {
        if let place, let view = scrollView, old.contentSize.height != new.contentSize.height {
            view.contentOffset.y = place.offset + (new.contentSize.height - place.height)
            return
        }
        let moved = old.contentSize.height != new.contentSize.height || old.contentInsets.bottom != new.contentInsets.bottom || old.containerSize.height != new.containerSize.height
        guard moved, link == nil, holds == 0, let view = scrollView else { return }
        if view.isTracking || view.isDecelerating {
            if Self.distanceToEnd(old) <= Self.slack || old.contentInsets.bottom != new.contentInsets.bottom { drifted = true }
            return
        }
        guard Self.distanceToEnd(old) <= Self.slack else {
            if awaiting != nil { followOnceStill() }
            return
        }
        land(view)
    }

    /// Set while the list rests away from an end that is still moving (the keyboard or the dock mid-animation as the list came
    /// to rest, a row still easing shut as its hold ended): how near the end it must rest, once the end is still, to be
    /// carried there, and whether over ``duration`` or at once. Nil otherwise.
    private var awaiting: (within: CGFloat, animated: Bool)?
    /// The look that runs once the end has stopped moving (`followOnceStill`).
    private var stillCheck: DispatchWorkItem?
    /// How long the end must have been still before the list is looked at again.
    static let stillFor: TimeInterval = 0.15

    /// Looks again once the end has been still for a moment, and carries the list there if it now rests near enough.
    /// Following each step of the end's own animation would move the list toward an end that is still coming to meet it, so
    /// the list would pass it and come back.
    private func followOnceStill() {
        stillCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self, let wanted = awaiting, let view = scrollView else { return }
            awaiting = nil
            guard link == nil, holds == 0, !view.isTracking, !view.isDecelerating else { return }
            let short = Self.bottom(of: view) - view.contentOffset.y
            if short != 0, short <= wanted.within { toBottom(animated: wanted.animated) }
        }
        stillCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.stillFor, execute: check)
    }

    /// Where the list was, and how tall its content, when older history began to be put above it (`keepPlace`).
    private var place: (height: CGFloat, offset: CGFloat)?

    /// Keeps what is on screen where it is while an older page is put above it (View more, a block's earlier steps): until
    /// `releasePlace`, each change of the content's height moves the list by as much, so the rows read stay under the eye.
    func keepPlace() {
        guard let view = scrollView else { return }
        place = (view.contentSize.height, view.contentOffset.y)
    }

    /// Stops keeping the place once the older page is laid out (its rows are measured over the next frames).
    func releasePlace() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.place = nil }
    }

    /// Leaves the list where it is for `duration` while a row eases its height open or closed. Following the end on every frame
    /// of that transition re-pinned the offset as the content grew, which moved the content again, so the list never settled
    /// (the app never went idle); the opened row stays where Ankur tapped it instead, and the end is followed again after.
    /// Nothing else moves the list once the transition is over, and the row may still be easing as the hold ends, so the
    /// list is looked at once the end is still: resting within a row of the end (the last pill shut again, which left it
    /// 11 to 15 pt short with the pill's foot in the bar's fade), it is carried there over ``duration``.
    func hold(for duration: TimeInterval) {
        holds += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self else { return }
            holds -= 1
            guard holds == 0 else { return }
            awaiting = (Self.slack, true)
            followOnceStill()
        }
    }

    /// Called when the list comes to rest: an end that moved under the finger is followed now, over ``duration`` (at once when
    /// `animated` is false), if the list stopped near it. The end may still be moving then: a keyboard dragged away keeps
    /// falling after the finger lifts, and the dock is still expanding, so the list can look out of reach of an end that is
    /// on its way to it (measured: 212 pt from the end as the list came to rest, 40 pt once the keyboard was down, the last
    /// pill left under the composer). So when it is out of reach it is looked at once more when the inset has stopped moving.
    func settled(animated: Bool) {
        stillCheck?.cancel()
        awaiting = nil
        guard drifted, let view = scrollView else { return }
        drifted = false
        if Self.bottom(of: view) - view.contentOffset.y <= Self.reach { toBottom(animated: animated) } else { awaiting = (Self.reach, animated) }
    }

    /// How far `geometry` rests from the end of its content, past the bottom inset.
    static func distanceToEnd(_ geometry: ScrollGeometry) -> CGFloat {
        geometry.contentSize.height + geometry.contentInsets.bottom - (geometry.contentOffset.y + geometry.containerSize.height)
    }

    /// Puts the list at its end at once: as a plain offset when the end is within a screen, else through `reveal`, so a long
    /// jump lands among built rows.
    private func land(_ view: UIScrollView) {
        let target = Self.bottom(of: view)
        if abs(target - view.contentOffset.y) > view.bounds.height, let reveal {
            reveal()
        } else {
            view.contentOffset.y = target
        }
    }

    /// Ends a scroll in flight where it is.
    func stop() {
        link?.invalidate()
        link = nil
        goal = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let view = scrollView, !view.isTracking else { return stop() }
        let progress = min(1, (link.targetTimestamp - began) / Self.duration)
        let eased = 1 - pow(1 - progress, 3)
        let share = covered >= 1 ? 1 : (eased - covered) / (1 - covered)
        covered = eased
        let current = view.contentOffset.y
        let target = goal ?? Self.bottom(of: view)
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
