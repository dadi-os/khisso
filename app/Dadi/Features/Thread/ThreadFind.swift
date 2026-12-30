import SwiftUI

/// ThreadFind is a thread's search as it stands: whether the field is up, the words, every place they stand (oldest
/// first) and the one the search is on.
struct ThreadFind: Equatable {
    var searching = false
    var query = ""
    var matches: [ThreadSearch.Match] = []
    var found: ThreadSearch.Match?

    /// The words to wash in the messages; none while the field is down.
    var words: String { searching ? query.trimmingCharacters(in: .whitespaces) : "" }
    /// The matches and where the current one is among them, for the bar that steps through them.
    var count: (count: Int, index: Int?) { (matches.count, found.flatMap { matches.firstIndex(of: $0) }) }
}

/// ThreadFinding puts the system's search field over a thread: typing finds every place the words stand and goes to
/// the newest, Return goes to the one before, and the field closes when it loses the keyboard empty or the composer takes
/// it. `go` scrolls to a match.
struct ThreadFinding: ViewModifier {
    @Binding var find: ThreadFind
    let messages: [DurableMessage]
    let draft: ThreadDraft
    /// A message's parsed words, the same blocks its row draws.
    let blocks: (DurableMessage) -> [MessageBlock]
    /// Scrolls to the message with this seq.
    let go: (Int) -> Void

    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .searchable(text: $find.query, isPresented: $find.searching, prompt: "Search this thread")
            .searchToolbarBehavior(.minimize)
            .searchFocused($focused)
            .onChange(of: focused) { _, now in if !now && find.query.isEmpty { find.searching = false } }
            .onSubmit(of: .search) { step(to: ThreadSearch.next(after: find.found, in: find.matches)) }
            .onChange(of: find.query) { _, words in
                find.matches = ThreadSearch.matches(in: messages, for: words, blocks: blocks)
                step(to: ThreadSearch.next(after: nil, in: find.matches))
            }
            .onChange(of: find.searching) { _, now in
                if now { focused = true } else { (find.query, find.matches, find.found) = ("", [], nil); focused = false }
            }
            .onChange(of: draft.focusing) { _, composing in if composing { find.searching = false } }
    }

    /// Makes `match` the current one and goes to its message; nothing when there is none.
    func step(to match: ThreadSearch.Match?) {
        find.found = match
        if let match { go(match.seq) }
    }
}
