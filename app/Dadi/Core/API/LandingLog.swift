#if DEBUG && targetEnvironment(simulator)
import UIKit

/// LandingLog measures where a thread lands, for the simulator bench (`-landingLog`): on every display frame it finds the
/// screen's tallest scroll view and, when anything about it changed, writes its title, offset, content height and how far
/// it rests from its true end to `tmp/landing.log` in the app's container. It reads only; nothing in the app depends on it,
/// and it is not compiled into device or Release builds.
@MainActor
final class LandingLog: NSObject {
    static var shared: LandingLog?
    /// Posted with a work block's id to open or shut it with no touch, so its unfold can be timed without a UI test's tap
    /// in the way: `-toggleBlock work-55:6,8` toggles that block 6 and 8 seconds after launch.
    static let toggleBlock = Notification.Name("LandingLog.toggleBlock")

    /// Starts the log when the app was launched with `-landingLog`.
    static func startIfAsked() {
        guard CommandLine.arguments.contains("-landingLog"), shared == nil else { return }
        shared = LandingLog()
        guard let at = CommandLine.arguments.firstIndex(of: "-toggleBlock"), CommandLine.arguments.count > at + 1 else { return }
        let parts = CommandLine.arguments[at + 1].split(separator: ":")
        for seconds in (parts.last ?? "").split(separator: ",").compactMap({ Double($0) }) {
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                NotificationCenter.default.post(name: toggleBlock, object: String(parts[0]))
            }
        }
    }

    /// Writes a line of its own into the log, with the time since launch: a duration the frames cannot show. Over real
    /// data it also goes into the request log, which is kept across launches.
    static func note(_ words: String) {
        if LiveReadOnly.enabled { LiveReadOnly.record("NOTE \(words)") }
        guard let shared else { return }
        shared.handle?.write(Data(String(format: "t=%.0f note %@\n", (CACurrentMediaTime() - shared.began) * 1000, words).utf8))
    }

    private let handle: FileHandle?
    private let began = CACurrentMediaTime()
    private var last = ""
    private var lastFrame = CACurrentMediaTime()
    /// The longest frame since the last line written, so a hitch between two lines is not lost.
    private var slowest = 0.0

    private override init() {
        let path = NSTemporaryDirectory() + "landing.log"
        FileManager.default.createFile(atPath: path, contents: nil)
        handle = FileHandle(forWritingAtPath: path)
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
    }

    @objc private func frame(_ link: CADisplayLink) {
        let now = CACurrentMediaTime(), took = (now - lastFrame) * 1000
        lastFrame = now
        slowest = max(slowest, took)
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        var found: UIScrollView?
        var title = ""
        func walk(_ view: UIView) {
            if view.isHidden || view.alpha == 0 { return }
            if let bar = view as? UINavigationBar, let name = bar.topItem?.title, !name.isEmpty { title = name }
            if let scroll = view as? UIScrollView, scroll.bounds.height > 300, scroll.bounds.width > 300, scroll.bounds.height > (found?.bounds.height ?? 0) - 1 { found = scroll }
            view.subviews.forEach(walk)
        }
        // A popover's own scroll view is the one measured while it is up.
        var front = window.rootViewController
        while let next = front?.presentedViewController { front = next }
        walk(front?.presentedViewController == nil && front !== window.rootViewController ? front?.view ?? window : window)
        guard let view = found else { return }
        let inset = view.adjustedContentInset
        let end = max(-inset.top, view.contentSize.height - view.bounds.height + inset.bottom)
        let x = view.convert(CGPoint.zero, to: window).x - view.contentOffset.x
        let state = String(format: "title=%@ view=%p x=%.0f off=%.1f content=%.1f height=%.0f top=%.0f bottom=%.0f fromEnd=%.1f touch=%@",
                           title.replacingOccurrences(of: " ", with: "_"), view, x, view.contentOffset.y, view.contentSize.height, view.bounds.height, inset.top, inset.bottom,
                           end - view.contentOffset.y, view.isTracking ? "t" : view.isDecelerating ? "d" : "-")
        guard state != last else { return }
        last = state
        handle?.write(Data(String(format: "t=%.0f frame=%.0f slowest=%.0f %@\n", (now - began) * 1000, took, slowest, state).utf8))
        slowest = 0
    }
}
#endif
