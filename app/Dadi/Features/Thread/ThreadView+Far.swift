import SwiftUI

extension ThreadView {
    /// Whether the end of the thread is more than one visible height below what is shown; once far, it stays far until it is
    /// within 0.9 of a screen, so the button does not flicker at the line.
    static func isFar(_ geometry: ScrollGeometry, wasFar: Bool) -> Bool {
        let distance = geometry.contentSize.height + geometry.contentInsets.bottom - (geometry.contentOffset.y + geometry.containerSize.height)
        return distance > geometry.containerSize.height * (wasFar ? 0.9 : 1)
    }
}
