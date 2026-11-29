import SwiftUI

/// Corner radii shared by cards, rows and controls, all continuous corners.
enum Radius {
    /// Chips and small fields.
    static let chip: CGFloat = 12
    /// Buttons and compact rows.
    static let control: CGFloat = 14
    /// Cards and rows.
    static let card: CGFloat = 16
    /// Panels and sheets' inner surfaces.
    static let panel: CGFloat = 20
}
