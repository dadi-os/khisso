import SwiftUI

/// A light's color as red, green and blue from 0 to 1.
struct LightColor: Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// The white of a light at `kelvin`: Tanner Helland's fit of the
    /// black-body curve, leaning toward the warmth slider's cool blue above
    /// 4500 K so a daylight bulb still reads as lit on bone.
    static func white(kelvin: Double) -> LightColor {
        let body = blackBody(kelvin: kelvin)
        guard kelvin > 4500 else { return body }
        return body.mixed(with: LightColor(red: 0.788, green: 0.855, blue: 1), by: min(0.8, (kelvin - 4500) / 2000 * 0.8))
    }

    private static func blackBody(kelvin: Double) -> LightColor {
        let t = kelvin / 100
        let red = t <= 66 ? 255 : 329.698727446 * pow(t - 60, -0.1332047592)
        let green = t <= 66 ? 99.4708025861 * log(t) - 161.1195681661 : 288.1221695283 * pow(t - 60, -0.0755148492)
        let blue = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * log(t - 10) - 305.0447927307
        func unit(_ v: Double) -> Double { min(255, max(0, v)) / 255 }
        return LightColor(red: unit(red), green: unit(green), blue: unit(blue))
    }

    /// A color at full value from Matter's 0–254 hue and saturation.
    static func hue(_ hue: Double, saturation: Double) -> LightColor {
        let h = (hue / 254).truncatingRemainder(dividingBy: 1) * 6
        let s = min(1, max(0, saturation / 254))
        let x = 1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (1, x, 0)
        case 1: (x, 1, 0)
        case 2: (0, 1, x)
        case 3: (0, x, 1)
        case 4: (x, 0, 1)
        default: (1, 0, x)
        }
        return LightColor(red: 1 - s * (1 - r), green: 1 - s * (1 - g), blue: 1 - s * (1 - b))
    }

    /// The even mix of `colors`, or nil when there are none.
    static func blend(_ colors: [LightColor]) -> LightColor? {
        guard !colors.isEmpty else { return nil }
        let n = Double(colors.count)
        return LightColor(red: colors.map(\.red).reduce(0, +) / n, green: colors.map(\.green).reduce(0, +) / n, blue: colors.map(\.blue).reduce(0, +) / n)
    }

    /// This color moved `amount` of the way to `other`.
    func mixed(with other: LightColor, by amount: Double) -> LightColor {
        LightColor(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount, blue: blue + (other.blue - blue) * amount)
    }

    static let black = LightColor(red: 0, green: 0, blue: 0)
    static let white = LightColor(red: 1, green: 1, blue: 1)
    /// dadi's sage, for devices that are on but give no light.
    static let sage = LightColor(red: 0.561, green: 0.639, blue: 0.510)
}

/// How one device reads on the Ghar pages: its light, its glyph and its state in a few words. How the house and its tags
/// read is GharHouse.
enum GharLayout {
    /// The white a light that reports none is drawn in.
    static let defaultKelvin: Double = 2700

    /// The coolest and warmest whites the warmth slider offers, in kelvin.
    static let warmthRange: ClosedRange<Double> = 2000...6500

    /// The light `device` gives: its hue or white for a light, sage for
    /// anything else that is on.
    static func color(_ device: GharDevice) -> LightColor {
        guard device.kind == "light" else { return .sage }
        let mode = device.state["color_mode"]?.value.string
        if mode == "hue_sat", let hue = device.number("hue"), let saturation = device.number("saturation") {
            return .hue(hue, saturation: saturation)
        }
        if let mireds = device.number("color_temp"), mireds > 0 {
            return .white(kelvin: 1_000_000 / mireds)
        }
        return .white(kelvin: defaultKelvin)
    }

    /// The light's color in words: "Warm white", "Peach", "Blue"; nil for a
    /// light with no color or white control.
    static func colorName(_ device: GharDevice) -> String? {
        guard device.kind == "light", device.has("color") else { return nil }
        let mode = device.state["color_mode"]?.value.string
        if mode == "hue_sat", let hue = device.number("hue"), let saturation = device.number("saturation") {
            return hueName(hue, saturation: saturation)
        }
        if let mireds = device.number("color_temp"), mireds > 0 {
            return whiteName(kelvin: 1_000_000 / mireds)
        }
        return nil
    }

    /// The lit lights' colors in words, each once: "Warm white · peach".
    static func colorNames(_ devices: [GharDevice]) -> String? {
        var names: [String] = []
        for device in devices where device.isLit {
            if let name = colorName(device), !names.contains(name) { names.append(name) }
        }
        guard let first = names.first else { return nil }
        return ([first] + names.dropFirst().map { $0.lowercased() }).joined(separator: " · ")
    }

    /// The name of a white at `kelvin`.
    static func whiteName(kelvin: Double) -> String {
        switch kelvin {
        case ..<2450: "Candle"
        case ..<3300: "Warm white"
        case ..<4500: "Soft white"
        case ..<5600: "Neutral white"
        default: "Daylight"
        }
    }

    /// The name of a color on Matter's 0–254 hue and saturation scales.
    static func hueName(_ hue: Double, saturation: Double) -> String {
        let degrees = hue / 254 * 360
        let s = saturation / 254
        guard s >= 0.12 else { return "White" }
        switch degrees {
        case 12..<40: return s < 0.6 ? "Peach" : "Orange"
        case 40..<55: return "Amber"
        case 55..<70: return "Yellow"
        case 70..<150: return s < 0.45 ? "Sage" : "Green"
        case 150..<190: return "Teal"
        case 190..<215: return "Sky"
        case 215..<255: return "Blue"
        case 255..<290: return "Violet"
        case 290..<345: return "Pink"
        default: return s < 0.5 ? "Rose" : "Red"
        }
    }

    /// What a device is doing now, in a few words, read from Ghar's own state keys: "80% · Warm white", "Off", "On",
    /// "Unreachable", "60% open", "21.5° · heat to 21°", "Occupied", a reading, or "Reachable" when it reports nothing more.
    static func status(_ device: GharDevice) -> String {
        guard device.isReachable else { return "Unreachable" }
        if let on = device.isOn {
            guard on else { return "Off" }
            let level = device.has("level") ? device.number("brightness").map { "\(Int($0))%" } : nil
            let parts = [level, colorName(device)].compactMap { $0 }
            return parts.isEmpty ? "On" : parts.joined(separator: " · ")
        }
        switch device.kind {
        case "cover":
            if let open = device.number("open_percent") { return "\(Int(open.rounded()))% open" }
        case "thermostat":
            let parts = [device.number("temperature").map { "\(degrees($0))°" }, device.number("heat_setpoint").map { "heat to \(degrees($0))°" }].compactMap { $0 }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
        case "occupancy":
            if let occupied = device.state["occupancy"]?.value.bool { return occupied ? "Occupied" : "Not occupied" }
        default:
            break
        }
        if let celsius = device.number("temperature") { return "\(degrees(celsius))°" }
        if let humidity = device.number("humidity") { return "\(Int(humidity))% humidity" }
        return "Reachable"
    }

    /// The one short line under a pebble: "60%" for a lit dimmable light, else what `status` says.
    static func level(_ device: GharDevice) -> String {
        guard device.isLit, device.has("level") else { return status(device) }
        return "\(Int((device.number("brightness") ?? 100).rounded()))%"
    }

    /// A temperature as Ghar reports it, without a trailing ".0": "21", "21.5".
    private static func degrees(_ celsius: Double) -> String {
        celsius.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// A symbol for each kind of device: the same table as Thaali's `KIND_GLYPH` (`features/ghar/Pebble.tsx`), kind for kind,
    /// pinned by GharHouseTests. A kind with no glyph of its own wears the four dots in both apps.
    static func symbol(_ kind: String, on: Bool) -> String {
        switch kind {
        case "light": on ? "lightbulb.fill" : "lightbulb"
        case "plug": "powerplug.fill"
        case "switch": "switch.2"
        case "fan", "air_purifier": "fan.fill"
        case "thermostat", "air_conditioner", "heat_pump": "thermometer.medium"
        case "lock": "lock.fill"
        case "cover": "blinds.horizontal.closed"
        case "contact": "sensor.fill"
        case "occupancy": "figure.walk.motion"
        case "temperature": "thermometer"
        case "humidity": "humidity.fill"
        case "speaker": "hifispeaker.fill"
        case "tv": "tv.fill"
        case "camera", "doorbell": "video.fill"
        case "robot_vacuum": "robotic.vacuum.fill"
        default: "circle.grid.2x2.fill"
        }
    }
}
