import Foundation
import Testing
@testable import Khisso

/// The house by tag reads as Thaali's `features/ghar/model.test.ts` says it does: the same fixtures, the same lines, except
/// that a tag lists its devices by name as Khisso always has. Pins the glyph table to Thaali's `KIND_GLYPH` kind for kind.
struct GharHouseTests {
    private func device(_ id: String, _ name: String, kind: String = "light", on: Bool? = nil, brightness: Int? = nil, mireds: Int? = nil, hue: (Int, Int)? = nil, tags: [String] = [], online: Bool = true, reachable: Bool? = nil, state extra: [String: Any] = [:], capabilities: [String]? = nil) throws -> GharDevice {
        var state: [String: Any] = extra
        if kind == "light" {
            state["on"] = on ?? false
            state["brightness"] = brightness ?? 100
        } else if let on {
            state["on"] = on
        }
        if let mireds { (state["color_temp"], state["color_mode"]) = (mireds, "color_temp") }
        if let hue { (state["hue"], state["saturation"], state["color_mode"]) = (hue.0, hue.1, "hue_sat") }
        if let reachable { state["reachable"] = reachable }
        let caps = capabilities ?? (kind == "light" ? ["on_off", "level", "color"] : ["on_off"])
        let json: [String: Any] = [
            "id": id, "name": name, "kind": kind, "product_name": "Smart RGBTW Bulb",
            "tags": tags.map { ["id": "t-\($0)", "name": $0] },
            "capabilities": caps.map { ["capability": $0, "config": $0 == "color" ? ["modes": ["hue_sat", "color_temp"]] : [String: Any]()] },
            "online": online,
            "state": state.mapValues { ["value": $0] },
        ]
        return try ServiceJSON.decoder.decode(GharDevice.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private var desk: GharDevice { get throws { try device("d1", "Desk Lamp", on: true, brightness: 80, mireds: 357) } }
    private var left: GharDevice { get throws { try device("d2", "Left Nightstand", hue: (13, 124), tags: ["Nightstands"]) } }
    private var right: GharDevice { get throws { try device("d3", "Right Nightstand", on: true, brightness: 60, hue: (13, 124), tags: ["Nightstands"]) } }
    private var kettle: GharDevice { get throws { try device("d4", "Kettle", kind: "plug", on: true) } }

    @Test func everyTagListsItsDevicesAndTheUntaggedComeApart() throws {
        let lamp = try device("d8", "Reading Lamp", on: true, tags: ["Nightstands", "all lights", "reading"])
        let groups = GharHouse.tagGroups([try desk, try left, try right, lamp, try kettle])
        #expect(groups.map { [$0.name] + $0.devices.map(\.id) } == [["all lights", "d8"], ["Nightstands", "d2", "d8", "d3"], ["reading", "d8"]])
        #expect(GharHouse.untagged([try desk, try left, try kettle]).map(\.id) == ["d1", "d4"])
        #expect(GharHouse.tagGroups([try desk, try kettle]).isEmpty)
    }

    @Test func aSetReadsAsOneThing() throws {
        let all = GharHouse.summarize([try desk, try left, try right, try kettle])
        #expect([all.devices, all.lights, all.on, all.level, all.unreachable] as [Int] == [4, 3, 2, 70, 0])
        #expect(all.power == .mixed && all.dimmable)
        let off = GharHouse.summarize([try left])
        #expect(off.on == 0 && off.power == .off && off.level == 0 && off.color == nil)
        #expect(GharHouse.summarize([try desk, try right]).power == .on)
        let plug = GharHouse.summarize([try kettle])
        #expect(plug.lights == 0 && plug.power == nil && !plug.dimmable)
    }

    @Test func aGroupSaysItsPartialStateInWords() throws {
        #expect(GharHouse.line(GharHouse.summarize([try desk, try left, try right])) == "2 of 3 on")
        #expect(GharHouse.line(GharHouse.summarize([try desk, try right])) == "All 2 on")
        #expect(GharHouse.line(GharHouse.summarize([try desk])) == "On")
        #expect(GharHouse.line(GharHouse.summarize([try left])) == "Off")
        #expect(GharHouse.line(GharHouse.summarize([try kettle])) == "1 device")
        let lost = try device("d10", "Porch", on: true, reachable: false)
        #expect(GharHouse.detail(GharHouse.summarize([try desk, lost])) == "1 of 2 on · 1 unreachable")
    }

    @Test func aLightGharCannotReachIsNotOnWhetherOfflineOrLostByItsBridge() throws {
        let offline = try device("d9", "Hall", on: true, online: false)
        let lost = try device("d10", "Porch", on: true, reachable: false)
        let summary = GharHouse.summarize([offline, lost, try desk])
        #expect(summary.lights == 3 && summary.on == 1 && summary.power == .mixed && summary.unreachable == 2)
        #expect(!lost.isReachable && !offline.isReachable && !lost.isLit)
        #expect(GharHouse.lit([lost, offline]).isEmpty)
    }

    @Test func aDeviceSaysItsStateUnderGharsOwnKeys() throws {
        #expect(GharLayout.status(try left) == "Off")
        #expect(GharLayout.status(try device("x", "Hall", on: true, online: false)) == "Unreachable")
        #expect(GharLayout.status(try device("x", "Porch", on: true, reachable: false)) == "Unreachable")
        #expect(GharLayout.status(try kettle) == "On")
        #expect(GharLayout.status(try device("b", "Blind", kind: "cover", state: ["open_percent": 60], capabilities: ["cover"])) == "60% open")
        #expect(GharLayout.status(try device("h", "Heat", kind: "thermostat", state: ["temperature": 21.5, "heat_setpoint": 21], capabilities: [])) == "21.5° · heat to 21°")
        #expect(GharLayout.status(try device("o", "Hall", kind: "occupancy", state: ["occupancy": true], capabilities: [])) == "Occupied")
        #expect(GharLayout.status(try device("o", "Hall", kind: "occupancy", capabilities: [])) == "Reachable")
        #expect(GharLayout.level(try desk) == "80%")
        #expect(GharLayout.level(try left) == "Off")
        #expect(GharLayout.level(try device("x", "Porch", on: true, reachable: false)) == "Unreachable")
    }

    @Test func theHouseListsTheWidestTagFirstAndTheUntaggedLast() throws {
        let (sofa, shelf, counter, bed, porch) = try house()
        #expect(GharHouse.groups([sofa, shelf, counter, bed, porch]).map { "\($0.name) \($0.devices.count) \($0.tag == nil)" } == [
            "all lights 4 false", "living 2 false", "bedroom 1 false", "kitchen 1 false", "Untagged 1 true",
        ])
        #expect(GharHouse.groups([sofa]).map(\.name) == ["all lights", "living"])
        #expect(GharHouse.group(GharHouse.untaggedID, in: [sofa, porch])?.devices.map(\.id) == ["h5"])
    }

    @Test func whereOnNamesTheNarrowestTagsThatHoldEveryLitLight() throws {
        let (sofa, shelf, counter, bed, porch) = try house()
        #expect(GharHouse.whereOn([sofa, shelf, counter, bed]) == ["kitchen", "living"])
        let hall = try device("h6", "Hall", on: true, tags: ["all lights"])
        #expect(GharHouse.whereOn([sofa, counter, hall]) == ["kitchen", "living", "all lights"])
        let litPorch = porch.with("on", .bool(true))
        #expect(GharHouse.whereOn([sofa, litPorch]) == nil)
    }

    @Test func theHouseInOneLine() throws {
        let (sofa, shelf, counter, bed, _) = try house()
        #expect(GharHouse.houseLine([sofa, shelf, counter, bed]) == "2 lights on: kitchen and living")
        #expect(GharHouse.houseLine([shelf, bed]) == "All lights are off")
        #expect(GharHouse.houseLine([sofa, bed.with("reachable", .bool(false))]) == "1 light on: living · 1 unreachable")
        #expect(GharHouse.houseLine([try kettle]) == "1 device")
        let many = try ["a", "b", "c", "d"].enumerated().map { try device("m\($0.offset)", $0.element, on: true, tags: [$0.element]) }
        #expect(GharHouse.houseLine(many) == "4 lights on")
    }

    @Test func aGroupSwitchesOffWhenAnyIsOnElseOnAndAllOffTakesTheLit() throws {
        #expect(GharHouse.switching([try desk, try left]) == false)
        #expect(GharHouse.switching([try left, try device("d7", "Other")]) == true)
        #expect(GharHouse.lit([try desk, try left, try right]).map(\.id) == ["d1", "d3"])
        #expect(GharHouse.lights([try desk, try left, try kettle]).map(\.id) == ["d1", "d2"])
    }

    @Test func aFewTagsOpenWithLargePebblesAndManyBecomeRows() throws {
        func room(_ index: Int, _ lights: Int) throws -> [GharDevice] {
            try (0..<lights).map { try device("r\(index)-\($0)", "Room \(index) \($0)", on: true, tags: [String(format: "room %02d", index)]) }
        }
        func groups(_ sizes: Int...) throws -> [GharHouse.Group] {
            GharHouse.groups(try sizes.enumerated().flatMap { try room($0.offset, $0.element) })
        }
        // An iPhone 17 Pro's page: 362 pt across, about 620 pt between the bar and the dock.
        #expect(GharHouse.layout(try groups(3), width: 362, height: 620) == .open(pebble: 128))
        #expect(GharHouse.layout(try groups(3, 2), width: 362, height: 620) == .open(pebble: 72))
        #expect(GharHouse.layout(try groups(3, 3, 3, 2, 2, 2, 2, 2, 1, 1, 1, 1), width: 362, height: 620) == .list)
        #expect(GharHouse.layout(try groups(4, 4, 3), width: 362, height: 620) == .open(pebble: 90))
        #expect(GharHouse.layout(try groups(4, 3, 3, 2, 2), width: 362, height: 620) == .list)
        #expect(GharHouse.layout(try groups(3), width: 0, height: 0) == .open(pebble: 90))
        // Larger text needs more room for the same house.
        #expect(GharHouse.openHeight(try groups(3, 2), width: 362, pebble: 90, scale: 1.4) > GharHouse.openHeight(try groups(3, 2), width: 362, pebble: 90, scale: 1))
    }

    @Test func theGlyphTableIsThaalis() {
        let thaali: [(String, String)] = [
            ("light", "bulb"), ("plug", "plug"), ("switch", "toggle"), ("fan", "fan"), ("air_purifier", "fan"),
            ("thermostat", "thermometer"), ("air_conditioner", "thermometer"), ("heat_pump", "thermometer"), ("lock", "lock"),
            ("cover", "blinds"), ("contact", "sensor"), ("occupancy", "motion"), ("temperature", "thermometer"),
            ("humidity", "droplet"), ("speaker", "speaker"), ("tv", "tv"), ("camera", "video"), ("doorbell", "video"),
            ("robot_vacuum", "vacuum"), ("other", "circles"), ("washer", "circles"),
        ]
        // Thaali's icon names, drawn on the phone by these symbols.
        let symbol: [String: String] = [
            "bulb": "lightbulb", "plug": "powerplug", "toggle": "switch.2", "fan": "fan", "thermometer": "thermometer",
            "lock": "lock", "blinds": "blinds", "sensor": "sensor", "motion": "figure.walk", "droplet": "humidity", "speaker": "hifispeaker",
            "tv": "tv", "video": "video", "vacuum": "robotic.vacuum", "circles": "circle.grid.2x2",
        ]
        for (kind, glyph) in thaali {
            let drawn = GharLayout.symbol(kind, on: false)
            #expect(drawn.hasPrefix(symbol[glyph] ?? "?"), "\(kind) wears \(drawn), Thaali's is \(glyph)")
        }
    }

    /// Thaali's house: four tagged lights under "all lights" and their rooms, and an untagged porch.
    private func house() throws -> (GharDevice, GharDevice, GharDevice, GharDevice, GharDevice) {
        (
            try device("h1", "Sofa", on: true, tags: ["all lights", "living"]),
            try device("h2", "Shelf", tags: ["all lights", "living"]),
            try device("h3", "Counter", on: true, tags: ["all lights", "kitchen"]),
            try device("h4", "Bed", tags: ["all lights", "bedroom"]),
            try device("h5", "Porch")
        )
    }
}
