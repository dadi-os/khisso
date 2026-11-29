import SwiftUI

/// dadi's haptics by meaning, for `.sensoryFeedback(_:trigger:)`.
extension SensoryFeedback {
    /// A choice moved between options: a tab, mode, filter, date or step.
    static let pick = SensoryFeedback.selection
    /// Something finished or was saved.
    static let done = SensoryFeedback.success
    /// A destructive or irreversible step is pending.
    static let caution = SensoryFeedback.warning
    /// An action failed.
    static let fail = SensoryFeedback.error
    /// A deliberate press that changes the screen.
    static let press = SensoryFeedback.impact(weight: .medium)
    /// A light touch: a message sent.
    static let touch = SensoryFeedback.impact(weight: .light)
    /// Something soft arriving: a quote taken, a message received.
    static let arrive = SensoryFeedback.impact(flexibility: .soft)
}
