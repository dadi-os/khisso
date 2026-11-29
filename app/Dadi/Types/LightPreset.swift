import Foundation

/// A light's quick setting in the light sheet.
struct LightPreset: Identifiable {
    /// What a preset sets on the light.
    enum Setting {
        case white(mireds: Int)
        case hue(Int, saturation: Int)
    }

    let name: String
    /// The preset's color as 0-1 red, green and blue, for the swatch.
    let swatch: (red: Double, green: Double, blue: Double)
    let setting: Setting

    var id: String { name }

    var command: GharCommand {
        switch setting {
        case .white(let mireds): .temperature(mireds: mireds)
        case .hue(let hue, let saturation): .hue(hue, saturation: saturation)
        }
    }

    /// Whether `device` shows this setting now.
    func matches(_ device: GharDevice) -> Bool {
        let mode = device.state["color_mode"]?.value.string
        switch setting {
        case .white(let mireds):
            guard mode == "color_temp", let current = device.number("color_temp") else { return false }
            return abs(current - Double(mireds)) <= 15
        case .hue(let hue, let saturation):
            guard mode == "hue_sat", let h = device.number("hue"), let s = device.number("saturation") else { return false }
            return abs(h - Double(hue)) <= 4 && abs(s - Double(saturation)) <= 12
        }
    }

    static let all = [
        LightPreset(name: "Candle", swatch: (1, 0.706, 0.420), setting: .white(mireds: 455)),
        LightPreset(name: "Warm white", swatch: (1, 0.886, 0.737), setting: .white(mireds: 370)),
        LightPreset(name: "Daylight", swatch: (0.957, 0.969, 1), setting: .white(mireds: 153)),
        LightPreset(name: "Peach", swatch: (1, 0.667, 0.510), setting: .hue(13, saturation: 124)),
        LightPreset(name: "Sage", swatch: (0.663, 0.780, 0.604), setting: .hue(71, saturation: 57)),
    ]
}
