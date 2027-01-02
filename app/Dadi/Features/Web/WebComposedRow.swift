import SwiftUI

/// A composed tab in the workspace popover's list: one row for the two to four tabs it holds. Where a tab wears its
/// icon it wears its layout key, the small picture of its real arrangement, then its name, how many panes it holds and
/// a chevron that turns when it is open, as a folder's does. Its name is ink while anything of it is loaded and muted
/// once it is all unloaded. One that cannot be read says so on the row and opens nothing.
struct WebComposedRow: View {
    let composed: WebComposed
    /// Whether anything of it is loaded.
    var lit = false
    /// Whether its panes are listed under it.
    var open = false

    var body: some View {
        HStack(spacing: Spacing.x3) {
            if let layout = composed.layout, composed.isReadable {
                WebLayoutKey(layout: layout, tint: lit ? Color.sageDeep : Color.inkMuted)
                    .frame(width: 32, height: 32)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            } else {
                Image(systemName: "rectangle.split.2x1.slash")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.inkMuted)
                    .frame(width: 32, height: 32)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(composed.tab.name).font(.subheadline.weight(.semibold)).foregroundStyle(lit ? Color.ink : Color.inkMuted).lineLimit(1)
                if let line = subline { Text(line).font(.subtext).foregroundStyle(Color.inkMuted).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if composed.isReadable {
                Text("\(composed.panes.count)").font(.subtext).foregroundStyle(Color.inkMuted).contentTransition(.numericText())
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).rotationEffect(.degrees(open ? 90 : 0))
            }
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .contentShape(.rect)
        .dadiAnimation(Motion.fast, value: open)
        .dadiAnimation(Motion.settle, value: lit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(composed.tab.name)
        .accessibilityValue(composed.isReadable ? "\(composed.panes.count) panes, \(open ? "open" : "closed")\(lit ? "" : ", Unloaded")" : "Could not be read")
    }

    /// The second line: that it cannot be read, else when an unpinned one goes.
    private var subline: String? {
        guard composed.isReadable else { return "Could not be read" }
        return composed.tab.expiresAt.map { "Expires \(RelativeAge.text($0, now: .now))" }
    }
}

/// The layout key: a composed tab's arrangement drawn small, one rounded cell for each pane where the pane really
/// sits. The cell of `current` is filled in full; the others stand back.
struct WebLayoutKey: View {
    let layout: WebLayout
    /// The pane on show, whose cell is filled; nil fills none, and every cell stands the same.
    var current: String?
    var tint = Color.sageDeep

    /// The key's drawn size inside its frame, and the space between its cells.
    private static let side: CGFloat = 18
    private static let seam: CGFloat = 2

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(x: (size.width - Self.side) / 2, y: (size.height - Self.side) / 2, width: Self.side, height: Self.side)
            for cell in layout.cells(in: frame, gap: Self.seam) {
                let shape = Path(roundedRect: cell.frame, cornerRadius: 2.5, style: .continuous)
                context.fill(shape, with: .color(tint.opacity(current == nil ? 0.75 : cell.id == current ? 1 : 0.3)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The layout key as a button on a pane's own page: one glass control that says which pane of the composed tab is on
/// show and, pressed, lists the panes by name to jump to another. The phone shows one pane at a time and never arranges.
struct WebPaneKey: View {
    let composed: WebComposed
    /// The pane on show.
    let current: String
    /// The button's height, which is also its width.
    var size: CGFloat = 44
    /// Shows another pane.
    let show: (WebTab) -> Void

    var body: some View {
        Menu {
            Section(composed.tab.name) {
                ForEach(composed.panes) { pane in
                    Button { show(pane) } label: {
                        Label(pane.name, systemImage: pane.id == current ? "checkmark" : TabLink.symbol(of: pane))
                    }
                    .disabled(pane.id == current)
                }
            }
        } label: {
            if let layout = composed.layout {
                WebLayoutKey(layout: layout, current: current, tint: Color.ink)
                    .frame(width: size, height: size)
                    .contentShape(.circle)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(composed.tab.name)
        .accessibilityValue(place)
        .accessibilityIdentifier("web-panes")
    }

    /// "2 of 3", for VoiceOver.
    private var place: String {
        let at = (composed.panes.firstIndex { $0.id == current } ?? 0) + 1
        return "\(at) of \(composed.panes.count)"
    }
}
