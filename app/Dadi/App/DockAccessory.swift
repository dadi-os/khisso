import SwiftUI

/// What the tab bar's bottom accessory holds: Talk to Dadi's bar. It stays enabled while a thread is open: the thread hides the
/// tab bar, and the accessory goes and comes back with it in the same push and pop (never on its own a moment later), while the
/// thread keeps its own composer at its foot. The system places it above the tab bar and beside the single icon when the bar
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
