import SwiftUI

/// The one test of landscape that the shell and every page share.
enum LandscapeLayout {
    /// True when `vertical` is the compact height an iPhone has when turned on its side and the text is not at an accessibility
    /// size: there the panes of a landscape page no longer fit their words, so the page keeps its portrait layout.
    static func isLandscape(_ vertical: UserInterfaceSizeClass?, type: DynamicTypeSize = .large) -> Bool {
        vertical == .compact && !type.isAccessibilitySize
    }
}

extension EnvironmentValues {
    /// True while the phone is turned to landscape at a text size its landscape layouts fit, which each page reads once to
    /// choose its landscape view.
    var landscape: Bool { LandscapeLayout.isLandscape(verticalSizeClass, type: dynamicTypeSize) }
}
