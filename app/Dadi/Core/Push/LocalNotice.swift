import Foundation
import UserNotifications
import os

/// Something that went wrong on this phone, said as an iPhone notification: what Thaali says in a toast. The page it happened
/// on still shows it in place; this is so it is heard from any page, and waits in Notification Centre.
enum LocalNotice {
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "push")

    /// The request a failure is posted as. One `key` is one notification: a repeat replaces it.
    static func request(key: String, title: String, body: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "dadi.failure"
        return UNNotificationRequest(identifier: "failure." + key, content: content, trigger: nil)
    }

    /// Posts the failure under `key`. Without permission nothing is shown, which is logged; the page's own line stands.
    static func post(key: String, title: String, body: String, center: UNUserNotificationCenter = .current()) {
        center.add(request(key: key, title: title, body: body)) { error in
            if let error { log.error("code=notice_unshown key=\(key, privacy: .public) \(error.localizedDescription, privacy: .public)") }
        }
    }

    /// Whether a failure is one to tell: not a cancelled request, and not the owner closing Face ID himself.
    static func tells(_ error: Error) -> Bool {
        if error is CancellationError { return false }
        if let error = error as? URLError, error.code == .cancelled { return false }
        if let refused = error as? any QuietFailure, refused.isQuiet { return false }
        return true
    }

    /// Runs one of the owner's actions: a failure is posted under `key` as `title` over its reason and thrown on to the caller,
    /// who says it in place; a success takes an earlier one back. `unless` names a failure something else already tells.
    @MainActor
    static func watching<T>(_ key: String, _ title: String, unless told: (Error) -> Bool = { _ in false }, _ action: () async throws -> T) async throws -> T {
        do {
            let value = try await action()
            clear(key: key)
            return value
        } catch {
            if tells(error), !told(error) { post(key: key, title: title, body: error.localizedDescription) }
            throw error
        }
    }

    /// Takes a failure back once what failed has since worked.
    static func clear(key: String, center: UNUserNotificationCenter = .current()) {
        center.removeDeliveredNotifications(withIdentifiers: ["failure." + key])
    }
}
