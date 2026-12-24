import SwiftUI

/// An agent that keeps or owns a plan or task, named by its name, for a
/// sheet's Kept by and Owner rows.
struct KeeperName: View {
    let agent: String
    let actions: PlannerActions

    var body: some View {
        Text(actions.name(of: agent))
    }
}
