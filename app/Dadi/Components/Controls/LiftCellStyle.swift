import SwiftUI

/// LiftCellStyle is the press of a Now tile or an Agents row: it draws nothing. The context menu lifts the live cell itself,
/// so any press effect of ours would be captured inside the lift (a shrunk or greyed copy); the system's own dip and lift are
/// the highlight, as in Notes and Mail.
struct LiftCellStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
