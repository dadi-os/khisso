import SwiftUI

/// PebbleRing is what circles a GlassPebble: nothing, a progress arc over a faint track (a lamp's brightness), or a dashed
/// ring (a thing out of reach).
enum PebbleRing: Equatable {
    case none
    /// A fraction from 0 to 1 in a colour.
    case progress(Double, Color)
    case dashed(Color)
}
