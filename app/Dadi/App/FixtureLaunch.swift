#if DEBUG
import SwiftUI

/// FixtureLaunch keeps the live app off the screen in test runs. With `-fixture thread` or `-fixture home` a debug build
/// starts no connection and shows nothing of its own, loads `DadiTests.xctest` from its plug-ins (there in builds
/// installed for testing) and hands it the window, so the phone bench can drive Home over the stubbed services with real
/// touches and never the box; the bench launches it with the test frameworks on the loader's path. As the host of a
/// unit-test run it likewise shows only the field until a test mounts a fixture.
enum FixtureLaunch {
    /// The page asked for, or nil on an ordinary launch.
    static var page: String? {
        let arguments = CommandLine.arguments
        guard let at = arguments.firstIndex(of: "-fixture"), arguments.indices.contains(at + 1) else { return nil }
        return arguments[at + 1]
    }

    /// True while the app is the host of a unit-test run. It shows nothing of its own then and starts no connection: the
    /// tests mount what they need over stubbed services, and nothing live is on screen before they do.
    static var hostsTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    /// Loads the test bundle and has its `FixtureShell` take the window.
    @MainActor static func mount(_ page: String) {
        guard let plugIns = Bundle.main.builtInPlugInsPath, let bundle = Bundle(path: plugIns + "/DadiTests.xctest"), bundle.load(),
              let shell = NSClassFromString("FixtureShell") as? NSObject.Type else { return NSLog("FixtureLaunch: no test bundle to load") }
        shell.perform(NSSelectorFromString("mount:"), with: page)
    }
}
#endif
