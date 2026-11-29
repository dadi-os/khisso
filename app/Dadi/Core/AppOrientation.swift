import UIKit
import os

/// Which interface orientations each screen of the app allows: every page of Home turns to landscape, while the join and
/// connecting screens, which only work upright, stay in portrait.
enum OrientationPolicy {
    /// The screens the policy tells apart.
    enum Screen: Equatable {
        case join, connecting, home
    }

    /// The orientations `screen` allows. Home allows both landscapes on every tab; sheets and the in-place camera follow the
    /// scene, so they turn with it.
    static func mask(for screen: Screen) -> UIInterfaceOrientationMask {
        switch screen {
        case .join, .connecting: .portrait
        case .home: .allButUpsideDown
        }
    }
}

/// The orientations the app delegate answers with, set by Home as the selected tab changes.
@MainActor
enum AppOrientation {
    private static let log = Logger(subsystem: "app.dadi", category: "orientation")
    private(set) static var allowed = UIInterfaceOrientationMask.portrait

    /// Allows `mask`; a screen already turned to an orientation outside it is turned back to portrait.
    static func allow(_ mask: UIInterfaceOrientationMask) {
        allowed = mask
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        guard !mask.contains(scene.effectiveGeometry.interfaceOrientation.mask) else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { error in
            log.error("could not turn back to portrait: \(error.localizedDescription)")
        }
    }
}

extension UIInterfaceOrientation {
    var mask: UIInterfaceOrientationMask {
        switch self {
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        case .portraitUpsideDown: .portraitUpsideDown
        default: .portrait
        }
    }
}

/// Answers which orientations a window supports from `AppOrientation`.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { AppOrientation.allowed }
    }
}
