import Foundation
import Observation
import UIKit
import UserNotifications
import os

/// This phone's push: whether it may notify, its APNs token and whether Hath has it, and what a notification asked the app to
/// do. Hath decides what notifies; the phone receives it, and says its own failures as notices (`LocalNotice`). The app's node client is used
/// while the app has one; otherwise requests go straight to Hath over the device VPN (`HathClient.baseURL`), which is also how
/// the notification extension reaches it.
@MainActor
@Observable
final class Push {
    /// Where registration stands. Without the paid team's push entitlement APNs refuses the token (`registrationFailed`),
    /// which is expected until enrollment; nothing is faked then.
    enum Status: Equatable {
        /// Not asked yet: the phone has not reached dadi since launch.
        case idle
        /// The owner declined notifications, or the permission prompt failed.
        case denied
        /// Waiting for APNs to hand out a token.
        case requesting
        /// APNs refused to register, with its reason.
        case registrationFailed(String)
        /// APNs gave a token Hath does not have yet.
        case registered
        /// Hath refused or could not be reached for the token, with the reason; retried on the next foreground.
        case uploadFailed(String)
        /// Hath has the token; `push` is whether Hath is set up to send to it.
        case confirmed(PushRegistered.Push)
        /// Hath did not remove the token when this device was forgotten, with the reason.
        case removalFailed(String)
    }

    private(set) var status: Status = .idle {
        didSet {
            if status == .denied {
                Health.shared.set(.init(key: "notifications", symbol: "bell.slash", label: "Notifications off", detail: "Turn notifications on for dadi in Settings to hear from your agents."))
            } else {
                Health.shared.clear("notifications")
            }
        }
    }
    /// Where a tapped notification asked to go.
    enum Destination: Equatable {
        case thread(String)
        case planner
        case agents
    }

    /// Where the last tapped notification asked to go; Home goes there and clears this.
    var opening: Destination?

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "push")
    private static let confirmedKey = "push.confirmedToken"
    private static let tokenKey = "push.token"

    private let defaults: UserDefaults
    private let center: UNUserNotificationCenter
    private let direct: HathClient
    private var hath: HathClient?
    private var token: String?
    private var started = false

    /// - Parameters:
    ///   - defaults: where the token and the token Hath confirmed are kept, so a forget can remove them after a relaunch.
    ///   - direct: Hath over the device's own route, for when the app has no node.
    init(defaults: UserDefaults = .standard, center: UNUserNotificationCenter = .current(), direct: HathClient = HathClient(session: URLSession(configuration: .ephemeral))) {
        self.defaults = defaults
        self.center = center
        self.direct = direct
        token = defaults.string(forKey: Self.tokenKey)
    }

    private var confirmedToken: String? { defaults.string(forKey: Self.confirmedKey) }
    private var client: HathClient { hath ?? direct }

    /// The phone reached dadi: asks for notifications the first time (the system's prompt, only while it is undecided), asks
    /// APNs to register on each launch, and gives Hath the token when it does not have it. Later calls only give the token.
    func connected(hath: HathClient) async {
        self.hath = hath
        guard !started else { return await sync() }
        started = true
        do {
            if await center.notificationSettings().authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert])
            }
        } catch {
            Self.log.error("code=push_authorization_failed \(error.localizedDescription, privacy: .public)")
            status = .denied
            return
        }
        guard await center.notificationSettings().authorizationStatus != .denied else {
            Self.log.notice("code=push_denied notifications are off for dadi")
            status = .denied
            return
        }
        status = .requesting
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// The app came forward: notices notifications turned on or off in Settings since, and gives Hath the token when it does
    /// not have it yet.
    func foreground() async {
        if started, let hath {
            let allowed = await center.notificationSettings().authorizationStatus != .denied
            if allowed == (status == .denied) {
                if allowed {
                    started = false
                    await connected(hath: hath)
                } else {
                    status = .denied
                }
            }
        }
        await sync()
    }

    /// APNs handed out this launch's token.
    func registered(token data: Data) async {
        token = Self.hex(data)
        defaults.set(token, forKey: Self.tokenKey)
        status = .registered
        await sync()
    }

    /// APNs refused to register.
    func registrationFailed(_ error: Error) {
        Self.log.error("code=push_registration_failed \(error.localizedDescription, privacy: .public)")
        status = .registrationFailed(error.localizedDescription)
    }

    /// This device was forgotten: removes its token from Hath, stops registering and clears what is delivered.
    func forgotten() async {
        hath = nil
        started = false
        UIApplication.shared.unregisterForRemoteNotifications()
        center.removeAllDeliveredNotifications()
        Health.shared.reset()
        guard let token = token ?? confirmedToken else { return status = .idle }
        do {
            try await direct.removePushDevice(token: token)
            Self.log.notice("code=push_device_removed")
            self.token = nil
            defaults.removeObject(forKey: Self.tokenKey)
            defaults.removeObject(forKey: Self.confirmedKey)
            status = .idle
        } catch {
            Self.log.error("code=push_unregister_failed \(error.localizedDescription, privacy: .public)")
            status = .removalFailed(error.localizedDescription)
        }
    }

    private func sync() async {
        guard let token, token != confirmedToken else { return }
        do {
            let answer = try await client.registerPushDevice(PushDevice(token: token, environment: .current, name: UIDevice.current.name))
            defaults.set(token, forKey: Self.confirmedKey)
            Self.log.notice("code=push_device_registered push=\(answer.push.rawValue, privacy: .public)")
            status = .confirmed(answer.push)
        } catch {
            Self.log.error("code=push_upload_failed \(error.localizedDescription, privacy: .public)")
            status = .uploadFailed(error.localizedDescription)
        }
    }

    /// A tap or a Reply on a delivered notification.
    func handle(_ response: NotificationResponse) async {
        let tapped = response.action == UNNotificationDefaultActionIdentifier
        switch response.payload {
        case .message(let agentId, _):
            if response.action == PushCategory.reply, let text = response.text {
                await reply(text, to: agentId, answering: response.identifier)
            } else if tapped {
                opening = .thread(agentId)
            }
        case .notice(_, .planSoon, _) where tapped: opening = .planner
        case .notice(_, _, let agentId) where tapped: opening = agentId.map(Destination.thread) ?? .agents
        case .notice, .clear, nil: return
        }
    }

    /// Sends `text` to `agentId` as the composer does. The notification it answers is removed once Hath has it; a failure is
    /// logged and given back as a notification of its own, because the words typed into a notification have nowhere else to stay.
    private func reply(_ text: String, to agentId: String, answering identifier: String) async {
        do {
            _ = try await client.send(text, to: agentId)
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
        } catch {
            Self.log.error("code=push_reply_failed \(error.localizedDescription, privacy: .public)")
            let content = UNMutableNotificationContent()
            content.title = "Not sent"
            content.body = text
            content.threadIdentifier = agentId
            do { try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) } catch {
                Self.log.error("code=push_reply_failure_unshown \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// An APNs token as the lower-case hex Hath expects.
    nonisolated static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}
