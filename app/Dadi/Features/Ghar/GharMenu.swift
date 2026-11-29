import SwiftUI

/// Ghar's menu in the navigation bar: All off and Evening, then Everywhere and every tag with what is on, the one the page
/// shows checked. Choosing a tag narrows the page to it; the page's group switch and a tag's context menu switch it.
struct GharMenu: View {
    let store: GharStore
    @Binding var filter: GharPage.Filter

    @State private var switched = 0

    var body: some View {
        Menu {
            Section {
                Button("All off", systemImage: "lightbulb.slash") {
                    switched += 1
                    store.setOn(false, store.devices)
                }
                Button("Evening", systemImage: "moon") {
                    switched += 1
                    store.evening()
                }
            }
            Section("Show") {
                choice("Everywhere", summary: GharLayout.summary(store.devices), target: .everywhere)
                ForEach(GharLayout.tags(store.devices)) { set in
                    choice(set.name, summary: GharLayout.summary(set.devices), target: .tag(set.id))
                }
            }
        } label: {
            Label("Scenes and tags", systemImage: filter == .everywhere ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .sensoryFeedback(.press, trigger: switched)
    }

    /// Everywhere or a tag, with what is on under it.
    private func choice(_ title: String, summary: GharSummary, target: GharPage.Filter) -> some View {
        Toggle(isOn: Binding { filter == target } set: { _ in withAnimation(Motion.snap) { filter = target } }) {
            Text(title)
            Text(GharLayout.status(summary))
        }
    }
}
