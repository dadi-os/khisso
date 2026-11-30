import SwiftUI

/// DockStage is what the dock's bar and the composers share so one capsule can move between them: where the bar's content is
/// on screen (measured by the bar, nil while there is no bar, as in landscape), and whether a composer is standing in for it,
/// which fades the bar's content while the system's accessory container itself stays.
@MainActor
@Observable
final class DockStage {
    /// The bar's content in global coordinates; nil while the accessory is off.
    var bar: CGRect?
    /// True while a composer's capsule is out of the bar: from the tap until it has landed back on the bar.
    var covering = false
}
