import Foundation

/// How a composed tab arranges its panes, as Nas keeps it: a pane, or a row or column of layouts, each with its share.
/// The phone reads it to draw the layout key and to order the panes; it never writes one.
indirect enum WebLayout: Decodable, Sendable, Hashable {
    /// Which way a split runs: a row sets its children side by side, a column stacks them.
    enum Axis: String, Decodable, Sendable, Hashable {
        case row, column
    }

    /// One tab, by its id.
    case pane(String)
    /// `children` along `axis`, each taking its fraction of `sizes`.
    case split(Axis, sizes: [Double], children: [WebLayout])

    /// The fewest and the most panes a composed tab holds.
    static let paneRange = 2...4

    private enum CodingKeys: String, CodingKey {
        case pane, split, sizes, children
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let pane = try c.decodeIfPresent(String.self, forKey: .pane) {
            self = .pane(pane)
            return
        }
        let axis = try c.decode(Axis.self, forKey: .split)
        let sizes = try c.decode([Double].self, forKey: .sizes)
        let children = try c.decode([WebLayout].self, forKey: .children)
        guard children.count >= 2, sizes.count == children.count, sizes.allSatisfy({ $0 > 0 }) else {
            throw DecodingError.dataCorruptedError(forKey: .sizes, in: c, debugDescription: "a split needs two or more children and one positive size for each")
        }
        self = .split(axis, sizes: sizes, children: children)
    }

    /// The ids of its panes in reading order: left to right, then top to bottom, as the tree is written.
    var leaves: [String] {
        switch self {
        case .pane(let id): [id]
        case .split(_, _, let children): children.flatMap(\.leaves)
        }
    }

    /// Whether `other` is the same arrangement: the same panes in the same splits, every share within `tolerance`, which
    /// is how far a divider may sit from its pin and still count as home.
    func matches(_ other: WebLayout, tolerance: Double = 0.005) -> Bool {
        switch (self, other) {
        case (.pane(let a), .pane(let b)):
            return a == b
        case (.split(let axis, let sizes, let children), .split(let otherAxis, let otherSizes, let otherChildren)):
            return axis == otherAxis && sizes.count == otherSizes.count && zip(sizes, otherSizes).allSatisfy { abs($0 - $1) <= tolerance }
                && children.count == otherChildren.count && zip(children, otherChildren).allSatisfy { $0.matches($1, tolerance: tolerance) }
        default:
            return false
        }
    }

    /// Where each pane sits in `frame`, in reading order, with `gap` between neighbours: the picture the layout key draws.
    func cells(in frame: CGRect, gap: CGFloat = 0) -> [Cell] {
        switch self {
        case .pane(let id):
            return [Cell(id: id, frame: frame)]
        case .split(let axis, let sizes, let children):
            let total = sizes.reduce(0, +)
            let along = (axis == .row ? frame.width : frame.height) - gap * CGFloat(children.count - 1)
            var start = axis == .row ? frame.minX : frame.minY
            var cells: [Cell] = []
            for (child, size) in zip(children, sizes) {
                let length = max(0, along) * CGFloat(size / total)
                let part = axis == .row
                    ? CGRect(x: start, y: frame.minY, width: length, height: frame.height)
                    : CGRect(x: frame.minX, y: start, width: frame.width, height: length)
                cells += child.cells(in: part, gap: gap)
                start += length + gap
            }
            return cells
        }
    }

    /// One pane's place in the layout key.
    struct Cell: Hashable, Sendable, Identifiable {
        let id: String
        let frame: CGRect
    }
}

/// A composed tab as the phone shows it: the tab that holds the seat and its panes in reading order, or why it cannot be read.
struct WebComposed: Hashable, Sendable, Identifiable {
    let tab: WebTab
    /// The layout Nas sent; nil when it could not be read.
    let layout: WebLayout?
    /// The panes in reading order; empty when the composed tab cannot be read.
    let panes: [WebTab]

    var id: String { tab.id }

    /// Whether the layout and the panes agree: a layout that decoded, whose leaves are exactly the tabs that say they are
    /// its panes, two to four of them. Anything else is shown as unreadable, never repaired and never spilled as rows.
    var isReadable: Bool { !panes.isEmpty }

    /// The pane `step` places from pane `id` in reading order; nil at either end, where paging stops rather than wraps.
    func neighbour(of id: String, step: Int) -> WebTab? {
        guard let at = panes.firstIndex(where: { $0.id == id }), panes.indices.contains(at + step) else { return nil }
        return panes[at + step]
    }
}

extension WebTree {
    /// The composed tab `tab` with its panes, read strictly (see ``WebComposed/isReadable``); nil when `tab` is not composed.
    func composed(_ tab: WebTab) -> WebComposed? {
        guard tab.isComposed else { return nil }
        let members = tabs.filter { $0.composedIn == tab.id }
        guard let layout = tab.layout else { return WebComposed(tab: tab, layout: nil, panes: []) }
        let leaves = layout.leaves
        let byId = Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let panes = leaves.compactMap { byId[$0] }
        let agree = WebLayout.paneRange.contains(leaves.count) && Set(leaves).count == leaves.count && panes.count == leaves.count
            && members.count == leaves.count && panes.allSatisfy { $0.isWeb || $0.isFile || $0.isTerminal }
        return WebComposed(tab: tab, layout: layout, panes: agree ? panes : [])
    }

    /// The composed tab that holds tab `id` as a pane; nil for a tab that is no pane, or whose composed tab cannot be read.
    func composed(holding id: String) -> WebComposed? {
        guard let pane = tabs.first(where: { $0.id == id }), let holder = pane.composedIn, let tab = tabs.first(where: { $0.id == holder }) else { return nil }
        return composed(tab).flatMap { $0.isReadable ? $0 : nil }
    }
}
