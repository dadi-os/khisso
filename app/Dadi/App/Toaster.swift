import SwiftUI

// BRIDGE: PhoneHome.swift (a composer file, frozen while the composer work is open) still speaks in toasts. These aliases let
// it compile against the notice stream unchanged and draw nothing. Delete this file once PhoneHome takes `Notices`, calls
// `post(_:)`, drops `.toasts(_:inset:)` and calls `homeNotices(_:)`.

/// BRIDGE: the old name of `Notices`, for PhoneHome.
typealias Toaster = Notices
/// BRIDGE: the old name of `Notice`, for PhoneHome.
typealias Toast = Notice

extension Notices {
    /// BRIDGE: the old name of `post(_:)`, for PhoneHome.
    func show(_ notice: Notice) { post(notice) }
}

extension View {
    /// BRIDGE: the toast overlay PhoneHome still asks for; there are no toasts, so it adds nothing.
    func toasts(_ notices: Notices, inset: CGFloat = 8) -> some View { self }

    /// BRIDGE: the old name of `homeNotices(_:)`, for PhoneHome.
    func homeToasts(_ notices: Notices, routerSending: Bool) -> some View { homeNotices(notices) }
}
