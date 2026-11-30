import SwiftUI

/// GharMenu is the one glass button in the navigation bar that chooses what Ghar shows: Everywhere or a tag, each with what is
/// on, and a new tag; the scenes ride along so they are reachable from the bar too. While a tag is chosen it names the tag.
/// A tag chosen here stays chosen the next time the app opens.
struct GharMenu: View {
    let store: GharStore
    @Binding var filter: GharPage.Filter
    /// Opens the new tag sheet.
    let newTag: () -> Void

    @State private var switched = 0

    var body: some View {
        let tags = GharLayout.tags(store.devices)
        GlassMenu(title: "Show", symbol: "tag", active: tags.first { filter == .tag($0.id) }?.name) {
            Section {
                Button("All off", systemImage: "lightbulb.slash") {
                    switched += 1
                    store.setOn(false, store.devices)
                }
                Button("Evening", systemImage: "moon.stars") {
                    switched += 1
                    store.evening()
                }
            }
            Section("Show") {
                Picker("Show", selection: $filter.animation(Motion.snap)) {
                    choice("Everywhere", summary: GharLayout.summary(store.devices)).tag(GharPage.Filter.everywhere)
                    ForEach(tags) { set in
                        choice(set.name, summary: GharLayout.summary(set.devices)).tag(GharPage.Filter.tag(set.id))
                    }
                }
                .pickerStyle(.inline)
                Button("New tag", systemImage: "plus", action: newTag)
            }
        }
        .sensoryFeedback(.press, trigger: switched)
    }

    private func choice(_ title: String, summary: GharSummary) -> some View {
        Text(summary.total == 0 ? title : "\(title)  \(summary.on)/\(summary.total)")
    }
}
