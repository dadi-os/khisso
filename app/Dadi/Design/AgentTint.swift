import SwiftUI

/// AgentTint is an agent tile's colours exactly as Thaali draws them (`agentHue`, `.agent-avatar`): FNV-1a of the name
/// picks one of eight OKLCH hues from olive to tide (88 to 200 degrees); the tile is a pale wash of it and the glyph a deep
/// ink of it, swapped for dark mode. Colour is never stored.
enum AgentTint {
    /// The hues a tile may take, in OKLCH degrees.
    static let hues: [Double] = [88, 104, 120, 136, 152, 168, 184, 200]

    /// The agent's hue: FNV-1a over the name's UTF-16 units, as Thaali hashes it.
    static func hue(_ name: String) -> Double {
        var h: UInt32 = 0x811c9dc5
        for unit in name.utf16 { h = (h ^ UInt32(unit)) &* 0x01000193 }
        return hues[Int(h % UInt32(hues.count))]
    }

    /// The tile's fill.
    static func fill(_ name: String, _ scheme: ColorScheme) -> Color {
        scheme == .dark ? oklch(0.32, 0.042, hue(name)) : oklch(0.945, 0.03, hue(name))
    }

    /// The glyph's ink.
    static func ink(_ name: String, _ scheme: ColorScheme) -> Color {
        scheme == .dark ? oklch(0.84, 0.075, hue(name)) : oklch(0.41, 0.075, hue(name))
    }

    /// A strong version of the hue for marks drawn on glass (the working rim).
    static func accent(_ name: String) -> Color { oklch(0.62, 0.09, hue(name)) }

    /// OKLCH to an sRGB colour (Björn Ottosson's OKLab matrices).
    static func oklch(_ l: Double, _ c: Double, _ hDegrees: Double) -> Color {
        let h = hDegrees * .pi / 180
        let a = c * cos(h), b = c * sin(h)
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let lc = l_ * l_ * l_, mc = m_ * m_ * m_, sc = s_ * s_ * s_
        let r = 4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc
        let g = -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc
        let bl = -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc
        func encode(_ x: Double) -> Double {
            let v = min(max(x, 0), 1)
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return Color(red: encode(r), green: encode(g), blue: encode(bl))
    }
}
