import SwiftUI

/// What a list that loads from a service is showing before it has rows: still loading, failed, or loaded with nothing.
enum LoadPhase: Equatable {
    case loading
    case failed(String)
    case empty
    case ready

    /// `loaded` once the first read finished; `error` the last read's failure; `isEmpty` whether there is nothing to list.
    init(loaded: Bool, error: String?, isEmpty: Bool) {
        if let error { self = .failed(error) } else if !loaded { self = .loading } else if isEmpty { self = .empty } else { self = .ready }
    }
}

/// A list's placeholder for its phase: skeleton rows while loading, the empty state when there is nothing, and nothing once
/// there are rows. A failure is the caller's `ProblemLabel`, which sits where its screen wants it.
struct PhasePlaceholder: View {
    let phase: LoadPhase
    /// The skeleton's row count and row height.
    let rows: Int
    var rowHeight: CGFloat = 64
    let emptyTitle: String
    let emptyDetail: String
    var emptyTop: CGFloat = 40

    var body: some View {
        switch phase {
        case .loading: SkeletonRows(count: rows, height: rowHeight)
        case .empty: EmptyState(title: emptyTitle, detail: emptyDetail).padding(.top, emptyTop)
        case .failed, .ready: EmptyView()
        }
    }
}
