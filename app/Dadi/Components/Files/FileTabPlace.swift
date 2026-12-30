import SwiftUI

/// The file tab a file popover was opened from. A file tab is at one place, a folder or a file: the place names the tab
/// and is what a pin keeps. Looking around inside the popover is separate and changes neither; only `move` does.
struct FileTabPlace {
    /// Where the tab is.
    let place: FileLink
    /// Where a pinned tab returns to; nil for a tab that is not pinned.
    let pinned: FileLink?
    /// Moves the tab to what is on show: the one write of its place.
    let move: (FileLink) -> Void
    /// Pins the tab at its place, or moves its pin there.
    let pin: () -> Void
    /// Returns a pinned tab to its pin.
    let home: () -> Void
    /// Pops the popover back to the place.
    let back: () -> Void

    /// "Move tab here" for a row or a title that shows `link`; nothing for the place itself.
    @MainActor func moveItems(_ link: FileLink) -> [HoldItem] {
        link.path == place.path ? [] : [HoldItem(title: "Move tab here", symbol: "arrow.down.to.line") { move(link) }]
    }
}

extension EnvironmentValues {
    /// The file tab the file popover belongs to; nil for a link's popover, which is a look with no tab at all.
    @Entry var fileTab: FileTabPlace? = nil
}

/// The title of a file tab's popover: the place's name whatever is on show, since the place is what the tab is called.
/// Under it, the folder a file place is in; while something else is on show, a quiet line names that instead. A tap
/// returns to the place. A hold offers Move tab here (for what is on show), Back to pinned place and Pin here.
struct FileTabTitle: ViewModifier {
    /// What this page of the popover shows.
    let link: FileLink
    @Environment(\.fileTab) private var tab

    func body(content: Content) -> some View {
        if let tab {
            content.toolbar {
                ToolbarItem(placement: .principal) {
                    let looking = link.path != tab.place.path
                    HoldCell(action: looking ? tab.back : nil, corner: Radius.control, hugs: true, menu: menu(tab)) {
                        VStack(spacing: 0) {
                            Text(tab.place.name).font(.headline).foregroundStyle(Color.ink).lineLimit(1).truncationMode(.middle)
                            if let line = looking ? link.name : under(tab.place) {
                                Label(line, systemImage: looking ? "eye" : "folder")
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption2)
                                    .foregroundStyle(Color.inkMuted)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                        .padding(.horizontal, Spacing.x3)
                        .padding(.vertical, Spacing.x1)
                    }
                    .accessibilityIdentifier("file-tab-title")
                    .accessibilityLabel(looking ? "\(tab.place.name), looking at \(link.name)" : tab.place.name)
                }
            }
        } else {
            content
        }
    }

    /// The folder a file place is in, from Home; nil for a folder place, whose own path is on the page.
    private func under(_ place: FileLink) -> String? {
        guard !place.folder else { return nil }
        let trail = FileLink.trail(of: place.path).dropLast()
        return trail.count <= 1 ? "Home" : trail.dropFirst().map(\.name).joined(separator: "/")
    }

    private func menu(_ tab: FileTabPlace) -> [[HoldItem]] {
        var pins: [HoldItem] = []
        if let pinned = tab.pinned, pinned.path != tab.place.path {
            pins.append(HoldItem(title: "Back to pinned place", symbol: "arrow.uturn.backward", perform: tab.home))
        }
        if tab.pinned?.path != tab.place.path { pins.append(HoldItem(title: "Pin here", symbol: "pin", perform: tab.pin)) }
        return [tab.moveItems(link), pins]
    }
}
