import SwiftUI

/// The notice a Planner view shows over content it already has: dadi out of reach (the last answer, and when), or
/// Yaad failing to answer a refresh.
struct FeedBanner: View {
    /// False while dadi is out of reach.
    let online: Bool
    /// Why the last read failed, when it did.
    let error: String?
    /// When the shown data last arrived.
    let readAt: Date?

    var body: some View {
        if let error {
            if online { ModuleBanner(module: "Yaad", why: error) } else if let readAt { StaleBanner(since: readAt) }
        } else if !online, let readAt {
            StaleBanner(since: readAt)
        }
    }
}
