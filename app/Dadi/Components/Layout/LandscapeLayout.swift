import SwiftUI

/// The one test of landscape that the shell and every page share.
enum LandscapeLayout {
    /// True when `vertical` is the compact height an iPhone has when turned on its side.
    static func isLandscape(_ vertical: UserInterfaceSizeClass?) -> Bool {
        vertical == .compact
    }
}

extension EnvironmentValues {
    /// True while the phone is turned to landscape, which each page reads once to choose its landscape view.
    var landscape: Bool { LandscapeLayout.isLandscape(verticalSizeClass) }
}
