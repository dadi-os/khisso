import UIKit
import UserNotifications

/// The app's UIKit delegate: which orientations a window supports (`AppOrientation`) and the push entry points UIKit has no
/// SwiftUI form for: the notification centre's delegate and categories, APNs' token and its refusal, and the silent push that
/// clears a read thread's notifications.
final class AppDelegate: NSObject, UIApplicationDelegate {
    /// The phone's push, which the app reads and the notification centre's delegate answers to.
    let push: Push
    private let notifications: NotificationDelegate

    override init() {
        let push = MainActor.assumeIsolated { Push() }
        self.push = push
        notifications = MainActor.assumeIsolated { NotificationDelegate(push: push) }
        super.init()
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = notifications
        center.setNotificationCategories([NotificationDelegate.category])
        return true
    }

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { AppOrientation.allowed }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { await push.registered(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { await push.registrationFailed(error) }
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard case .clear(let agentId, let readSeq)? = PushPayload(userInfo: userInfo) else { return .noData }
        await NotificationClear.remove(agentId: agentId, through: readSeq)
        return .newData
    }
}
