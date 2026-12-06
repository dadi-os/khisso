import SwiftUI

/// GharTagEditing renames a tag (an alert holding its name) and deletes it (a confirmation that says its devices stay),
/// wherever a tag's menu offers them: a tag's row on the Ghar page and the tag's own page. Setting `renaming` or `deleting`
/// to a tag asks; both go back to nil when the question closes.
struct GharTagEditing: ViewModifier {
    let store: GharStore
    @Binding var renaming: GharDevice.Tag?
    @Binding var deleting: GharDevice.Tag?

    @State private var name = ""
    /// The tag the open question is about, held while the alert or dialog closes.
    @State private var asked: GharDevice.Tag?

    func body(content: Content) -> some View {
        content
            .onChange(of: renaming) { _, tag in
                guard let tag else { return }
                (asked, name) = (tag, tag.name)
            }
            .onChange(of: deleting) { _, tag in if let tag { asked = tag } }
            .alert("Rename tag", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Tag name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    let next = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let tag = asked, !next.isEmpty, next != tag.name else { return }
                    Task { await store.rename(tag, to: next) }
                }
            }
            .confirmationDialog("Delete \(deleting?.name ?? asked?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete tag", role: .destructive) {
                    guard let tag = asked else { return }
                    Task { await store.delete(tag) }
                }
            } message: {
                let count = asked.map { store.devices(in: $0.id).count } ?? 0
                Text("The tag comes off its \(count == 1 ? "device" : "\(count) devices"). The devices stay.")
            }
    }
}

extension View {
    /// Renames or deletes the tag set in `renaming` or `deleting` (GharTagEditing).
    func gharTagEditing(_ store: GharStore, renaming: Binding<GharDevice.Tag?>, deleting: Binding<GharDevice.Tag?>) -> some View {
        modifier(GharTagEditing(store: store, renaming: renaming, deleting: deleting))
    }
}
