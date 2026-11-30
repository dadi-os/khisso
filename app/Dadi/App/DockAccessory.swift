import SwiftUI

/// What the tab bar's bottom accessory holds: Talk to Dadi's bar on every page but an open thread, which hides the tab bar and
/// keeps its own composer at its foot. The system places it above the tab bar and beside the single icon when the bar
/// minimizes, and animates the move itself.
struct DockAccessory: View {
    let router: RouterDock
    /// True while any router run is in flight.
    let active: Bool
    /// False while dadi is out of reach.
    let online: Bool

    var body: some View {
        RouterDockBar(dock: router, active: active, online: online)
    }
}
