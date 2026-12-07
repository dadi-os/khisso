import OSLog
import SwiftUI

/// The part of dadi a notice is about, which picks its symbol.
enum NoticeModule {
    case ghar, chaavi, yaad, hath, system, timeline, dadi

    var symbol: String {
        switch self {
        case .ghar: "house"
        case .chaavi: "key"
        case .yaad: "brain"
        case .hath: "point.3.connected.trianglepath.dotted"
        case .system: "server.rack"
        case .timeline: "calendar"
        case .dadi: "paperplane"
        }
    }
}

/// A follow-up a notice offers, such as Retry or Undo, for the notification that will carry it.
struct NoticeAction {
    let title: String
    /// What the follow-up does.
    let run: @MainActor () -> Void
}

/// Notice is one thing that happened that Ankur may want to hear about away from where it happened: a message routed, a
/// stop that failed, a light that refused a change. Nothing draws a notice; the place of action shows its own state inline,
/// and the notification pass (local and push notifications, once APNs is set up) turns notices into notifications.
struct Notice: Identifiable, Equatable {
    /// Notices with the same key fold into one.
    let key: String
    let title: String
    var detail: String?
    /// The symbol a notification would show; a module's symbol, or the chat bubble when none applies.
    var symbol = "bubble.left.fill"
    /// True for a failure.
    var failure = false
    /// What opening the notice does (the thread a message went to).
    var open: (@MainActor () -> Void)?
    /// A follow-up, such as Retry.
    var action: NoticeAction?

    var id: String { key }

    static func == (lhs: Notice, rhs: Notice) -> Bool {
        lhs.key == rhs.key && lhs.title == rhs.title && lhs.detail == rhs.detail && lhs.failure == rhs.failure
    }
}

/// Notices is the app's one stream of notices: every store and page posts here, the newest are kept (folded by key) for the
/// notification pass to observe, and each is logged by key. It draws nothing: there are no toasts in Khisso.
@MainActor
@Observable
final class Notices {
    /// How many recent notices are kept.
    static let kept = 20
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "notice")

    /// What Ankur can take back, by a shake or a notice's Undo.
    let undo: UndoLedger

    /// - Parameter undo: the app's undo ledger; a test passes one over its own undo manager.
    init(undo: UndoLedger = UndoLedger()) {
        self.undo = undo
    }

    /// The recent notices, newest first, one per key.
    private(set) var recent: [Notice] = []

    /// Records `notice`, replacing an earlier one under its key.
    func post(_ notice: Notice) {
        recent.removeAll { $0.key == notice.key }
        recent.insert(notice, at: 0)
        if recent.count > Self.kept { recent.removeLast(recent.count - Self.kept) }
        if notice.failure {
            Self.log.error("notice \(notice.key, privacy: .public) failed: \(notice.title, privacy: .private)")
        } else {
            Self.log.info("notice \(notice.key, privacy: .public): \(notice.title, privacy: .private)")
        }
    }
}
