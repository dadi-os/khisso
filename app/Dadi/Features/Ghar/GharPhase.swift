import SwiftUI

/// GharPhase is what the pebble grid shows before it has pebbles: placeholder pebbles while Ghar is read, and the system's
/// unavailable view when Ghar answered with no devices or could not be read (with Try again). A failed read over devices already shown is the
/// page's own problem line, so the states stay apart.
struct GharPhase: View {
    let store: GharStore
    /// How many placeholder pebbles sit in a row.
    let columns: Int

    var body: some View {
        switch store.phase {
        case .loading:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x2), count: columns), spacing: Spacing.x5) {
                ForEach(0..<columns * 2, id: \.self) { _ in
                    VStack(spacing: Spacing.x2) {
                        Circle().fill(.quaternary).aspectRatio(1, contentMode: .fit).padding(.horizontal, Spacing.x2)
                        SkeletonBar(radius: Spacing.x1).frame(width: 56, height: 12)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
        case .empty:
            ContentUnavailableView("No devices yet", systemImage: "lightbulb", description: Text("Add devices from the Ghar page on your Mac or the box."))
        case .failed(let message) where store.devices.isEmpty:
            ContentUnavailableView {
                Label("Ghar is not answering", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") { Task { await store.load() } }.buttonStyle(.glass)
            }
        case .failed, .ready:
            EmptyView()
        }
    }
}
