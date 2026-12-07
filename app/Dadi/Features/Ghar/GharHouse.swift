import CoreGraphics
import Foundation

/// GharHouse reads the house the way the Ghar page shows it: every tag with its devices (widest first), the devices with no
/// tag last, and what each group says without opening it (3 of 5 on, 1 unreachable). It is the same reading as Thaali's
/// `features/ghar/model.ts` (`houseGroups`, `summarize`, `groupLine`, `houseLayout`), so both apps say the same thing about
/// the same house. Everything is derived from the one device list.
enum GharHouse {
    /// One group on the page: a tag with the devices that carry it, or the devices that carry no tag (`tag` nil).
    struct Group: Identifiable, Hashable {
        let id: String
        let tag: GharDevice.Tag?
        let name: String
        let devices: [GharDevice]
    }

    /// How a group's lights stand: every one on, some on, or none on.
    enum Power: Equatable {
        case on, mixed, off
    }

    /// A set of devices read as one thing.
    struct Summary: Equatable {
        /// How many devices the set holds.
        let devices: Int
        /// Its lights, and how many of them are reachable and on.
        let lights: Int
        let on: Int
        /// How its lights stand; nil when it holds no light, so it has no switch.
        let power: Power?
        /// Whether a brightness can be sent: it holds a reachable dimmable light.
        let dimmable: Bool
        /// The mean brightness 0 to 100 of its lit dimmable lights, 0 when none is lit.
        let level: Int
        /// How many of its devices Ghar cannot reach.
        let unreachable: Int
        /// The even mix of its lit lights' colours, which tints its controls; nil when none is lit.
        let color: LightColor?
    }

    /// The id and name of the group of devices with no tag.
    static let untaggedID = "untagged"
    static let untaggedName = "Untagged"

    /// Every tag any device carries, by name, each with its devices by name. A device appears under every tag it carries;
    /// Ghar deletes a tag no device carries, so every tag listed has a device.
    static func tagGroups(_ devices: [GharDevice]) -> [Group] {
        var found: [String: GharDevice.Tag] = [:]
        for tag in devices.flatMap(\.tags) { found[tag.id] = tag }
        return found.values.sorted { byName($0.name, $1.name) }.map { tag in
            Group(id: tag.id, tag: tag, name: tag.name, devices: sorted(devices.filter { $0.tags.contains(tag) }))
        }
    }

    /// The devices that carry no tag, by name.
    static func untagged(_ devices: [GharDevice]) -> [GharDevice] {
        sorted(devices.filter { $0.tags.isEmpty })
    }

    /// The house as the page lists it: every tag with the most devices first and then by name (an order that does not move
    /// while lights switch, and puts a tag that holds others above them), and last the devices with no tag, when there are any.
    static func groups(_ devices: [GharDevice]) -> [Group] {
        let tagged = tagGroups(devices).sorted { $0.devices.count != $1.devices.count ? $0.devices.count > $1.devices.count : byName($0.name, $1.name) }
        let bare = untagged(devices)
        return bare.isEmpty ? tagged : tagged + [Group(id: untaggedID, tag: nil, name: untaggedName, devices: bare)]
    }

    /// The group with this id: a tag's id or `untaggedID`.
    static func group(_ id: String, in devices: [GharDevice]) -> Group? {
        groups(devices).first { $0.id == id }
    }

    /// Reads a set of devices as one thing.
    static func summarize(_ devices: [GharDevice]) -> Summary {
        let lights = devices.filter(\.isLight)
        let lit = lights.filter(\.isLit)
        let levels = lit.filter { $0.has("level") }.map { $0.number("brightness") ?? 100 }
        return Summary(
            devices: devices.count,
            lights: lights.count,
            on: lit.count,
            power: lights.isEmpty ? nil : lit.isEmpty ? .off : lit.count == lights.count ? .on : .mixed,
            dimmable: devices.contains { $0.isLight && $0.isReachable && $0.has("on_off") && $0.has("level") },
            level: levels.isEmpty ? 0 : Int((levels.reduce(0, +) / Double(levels.count)).rounded()),
            unreachable: devices.filter { !$0.isReachable }.count,
            color: LightColor.blend(lit.map(GharLayout.color))
        )
    }

    /// A set's partial state in words: "Off", "3 of 5 on", "All 5 on", "On" for a lone light, or its device count when it
    /// holds no light.
    static func line(_ summary: Summary) -> String {
        switch summary.power {
        case nil: "\(summary.devices) \(summary.devices == 1 ? "device" : "devices")"
        case .off: "Off"
        case .on: summary.lights == 1 ? "On" : "All \(summary.lights) on"
        case .mixed: "\(summary.on) of \(summary.lights) on"
        }
    }

    /// A group's line under its name: its partial state and, when Ghar cannot reach some of it, how many: "3 of 5 on · 1 unreachable".
    static func detail(_ summary: Summary) -> String {
        summary.unreachable > 0 ? "\(line(summary)) · \(summary.unreachable) unreachable" : line(summary)
    }

    /// The lights a group's switch, brightness and the house's All off act on: lights that switch. A plug or fan under a tag is
    /// switched on its own.
    static func lights(_ devices: [GharDevice]) -> [GharDevice] {
        devices.filter { $0.isLight && $0.has("on_off") }
    }

    /// What one press of a group's switch sets its lights to: off when any is on, else on.
    static func switching(_ devices: [GharDevice]) -> Bool {
        !lights(devices).contains(where: \.isLit)
    }

    /// Every reachable light that is on: what All off turns off. All off shows only while this is not empty.
    static func lit(_ devices: [GharDevice]) -> [GharDevice] {
        lights(devices).filter(\.isLit)
    }

    private static func byName(_ a: String, _ b: String) -> Bool { a.localizedStandardCompare(b) == .orderedAscending }

    private static func sorted(_ devices: [GharDevice]) -> [GharDevice] { devices.sorted { byName($0.name, $1.name) } }
}

extension GharHouse {
    /// How the phone lays the house out: every group open on its devices as pebbles of one diameter, or a list of compact rows
    /// that each open onto their tag's page.
    enum Layout: Equatable {
        case open(pebble: CGFloat)
        case list
    }

    /// The pebble diameters an open layout tries, largest first, in points at the default text size. 88 is the page's own
    /// pebble, three cards across a phone.
    static let pebbleSizes: [CGFloat] = [120, 100, pagePebble, 72]
    static let pagePebble: CGFloat = 88

    /// The page's measures the layout is worked out from, in points at the default text size; the views draw to the same numbers.
    enum Measure {
        /// A device's card around its pebble, with the pinned agents' tile insets (PresenceGridLayout.cellInsets): the pebble
        /// and the insets across, and the pebble, its name on up to two lines, its one short line and the insets down.
        static func card(_ pebble: CGFloat) -> CGFloat { pebble + 2 * Spacing.x3 }
        static let cardText: CGFloat = 64 + 2 * Spacing.x2
        /// Between cards, across and down: the pinned agents' grid spacing (PresenceGridLayout's defaults).
        static let cardGap: CGFloat = Spacing.x3
        static let rowGap: CGFloat = Spacing.x6
        /// A group's head, the brightness bar under it when it has a dimmable light, and the space before its cards.
        static let head: CGFloat = 52
        static let level: CGFloat = 52
        static let beforeCards: CGFloat = Spacing.x2
        /// Between groups, and around a group inside its hold card.
        static let gap: CGFloat = Spacing.x4
        static let inset: CGFloat = Spacing.x3
        /// A compact row in the list, gap included.
        static let row: CGFloat = 80
        /// Between the bar and the first group.
        static let top: CGFloat = Spacing.x4
    }

    /// The list is chosen over an open layout that would scroll only when its rows fill at least this share of the height.
    /// Thaali's is 0.85; a phone page is short, so five tags already make a list there and three still open.
    static let listFills: CGFloat = 0.6

    /// The height of the open layout at `pebble`, one group under another, on a page `width` wide with text grown by `scale`.
    /// Every group's grid ends in one more pebble: Add for a tag, Tag for the devices with no tag.
    static func openHeight(_ groups: [Group], width: CGFloat, pebble: CGFloat, scale: CGFloat) -> CGFloat {
        let card = Measure.card(pebble) * scale
        let across = max(1, Int((width + Measure.cardGap) / (card + Measure.cardGap)))
        let cardHeight = pebble * scale + Measure.cardText * scale
        return groups.reduce(Measure.top) { total, group in
            let cards = group.devices.count + 1
            let rows = Int((Double(cards) / Double(across)).rounded(.up))
            let level = summarize(group.devices).dimmable ? Measure.level * scale : 0
            return total + Measure.gap + 2 * Measure.inset + Measure.head * scale + level + Measure.beforeCards + CGFloat(rows) * cardHeight + CGFloat(max(0, rows - 1)) * Measure.rowGap
        }
    }

    /// The layout that fills the page best: every group open on its devices with the largest pebbles at which the whole house
    /// fits without scrolling; when even the smallest does not fit, the list of compact rows if the rows alone fill most of the
    /// height, else the open layout at the page's own 88 pt pebbles, which scrolls. A house of few tags is its devices; a house
    /// of many is its tags. Not yet measured (a zero size) is the open layout at 88 pt.
    static func layout(_ groups: [Group], width: CGFloat, height: CGFloat, scale: CGFloat = 1) -> Layout {
        let resting = Layout.open(pebble: Self.pagePebble)
        guard !groups.isEmpty, width > 0, height > 0 else { return resting }
        if let pebble = pebbleSizes.first(where: { openHeight(groups, width: width, pebble: $0, scale: scale) <= height }) {
            return .open(pebble: pebble)
        }
        let list = Measure.top + CGFloat(groups.count) * Measure.row * scale
        return list >= height * listFills ? .list : resting
    }
}
