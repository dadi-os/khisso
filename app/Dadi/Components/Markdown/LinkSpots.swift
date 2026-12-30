import SwiftUI

/// Marks a link's run in a message's text with its address, so the laid-out text can say where each link is.
struct LinkMark: TextAttribute {
    let url: URL
}

extension AttributedString {
    /// The string as Text with every link's run marked by a ``LinkMark``. Text without links is made as it always is.
    var linkMarked: Text {
        guard runs.contains(where: { $0.link != nil }) else { return Text(self) }
        return runs.reduce(Text(verbatim: "")) { whole, run in
            let piece = Text(AttributedString(self[run.range]))
            return Text("\(whole)\(run.link.map { piece.customAttribute(LinkMark(url: $0)) } ?? piece)")
        }
    }
}

/// Tells the HoldCell above where each link of the text below is (``HoldSpot``), so a hold on a link lifts that link
/// with the link's own menu and a hold anywhere else lifts the message with the message's. It reads the laid-out
/// lines, so a link that wraps is every line's part of it. Off, it adds nothing.
struct LinkSpots: ViewModifier {
    /// Whether anything above offers a link menu.
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content.overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { proxy in
                    Color.clear.preference(key: HoldSpot.Key.self, value: Self.spots(layouts, proxy))
                }
            }
        } else {
            content
        }
    }

    private static func spots(_ layouts: [Text.LayoutKey.AnchoredLayout], _ proxy: GeometryProxy) -> [HoldSpot] {
        let frame = proxy.frame(in: .named(HoldSpot.space))
        var spots: [HoldSpot] = []
        for anchored in layouts {
            let origin = proxy[anchored.origin]
            for line in anchored.layout {
                for run in line {
                    guard let mark = run[LinkMark.self] else { continue }
                    let rect = run.typographicBounds.rect.offsetBy(dx: origin.x + frame.minX, dy: origin.y + frame.minY)
                    // One spot for a link's neighbouring runs on a line (a searched word washes part of a link into its own run).
                    if let last = spots.last, last.key == mark.url.absoluteString, abs(last.rect.midY - rect.midY) < 1 {
                        spots[spots.count - 1] = HoldSpot(key: last.key, rect: last.rect.union(rect))
                    } else {
                        spots.append(HoldSpot(key: mark.url.absoluteString, rect: rect))
                    }
                }
            }
        }
        return spots
    }
}

/// Stands a clear shield over each link of selectable text inside a HoldCell (a document's paragraph), so a hold on a
/// link is the link's menu and not the start of a selection, while the words around it still select. The shield takes
/// the tap the text under it no longer gets and opens the link by the one handler.
struct LinkShields: ViewModifier {
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(HoldSpot.Key.self) { spots in
            GeometryReader { proxy in
                let origin = proxy.frame(in: .named(HoldSpot.space)).origin
                ForEach(Array(spots.enumerated()), id: \.offset) { _, spot in
                    Color.clear.contentShape(Rectangle())
                        .frame(width: spot.rect.width, height: spot.rect.height)
                        .offset(x: spot.rect.minX - origin.x, y: spot.rect.minY - origin.y)
                        .onTapGesture { if let url = URL(string: spot.key) { openURL(url) } }
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
