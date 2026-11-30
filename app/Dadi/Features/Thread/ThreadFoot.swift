import SwiftUI

/// The foot of a thread, above the dock (which stays on screen in a thread; its bar says "Message <agent>…" and a tap focuses
/// the draft): only while composing, or while a quote, staged files, a failed send or the camera wait, or while searching,
/// it holds what a send needs (and the composer stays until the keyboard has finished hiding, riding it down, then fades) (the chip and the scroll-to-newest button float above it as an overlay, ThreadFloat, so they never change this
/// bar's height): what a send waits on (a problem, the quote, staged files, the
/// viewfinder), then the floating composer riding the keyboard; while the thread's search is open its place holds the
/// match count and the older and newer buttons. It is the scroll view's bottom bar, so the system's soft edge fades the
/// messages under it.
struct ThreadFoot: View {
    let agentId: String
    let name: String
    let draft: ThreadDraft
    /// The camera the plus opens, prepared ahead by the thread.
    let camera: CameraModel
    /// False while the thread's search owns the keyboard, which takes the composer's place.
    let composing: Bool
    /// The search's matches and the index of the current one, while the search is open.
    var search: (count: Int, index: Int?) = (0, nil)
    /// Steps the search to an older (-1) or newer (+1) match.
    var step: (Int) -> Void = { _ in }

    @Environment(ThreadsStore.self) private var threads
    @Environment(FilesStore.self) private var fileStore

    /// True from the keyboard's will-show until its did-hide. The composer lives as long as the keyboard does, so a tap off
    /// it (which drops focus at once) lets it ride the keyboard down instead of leaving before the keyboard has moved.
    @State private var keyboardUp = false
    @ReducedMotion private var reduceMotion

    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }

    /// Whether the draft holds something that needs the composer on screen with the keyboard down: a quote, staged files, a
    /// failed send or the camera.
    private var pending: Bool { draft.quote != nil || !draft.files.isEmpty || draft.sendError != nil || draft.adding != nil }

    /// Whether the foot shows anything at all; when it does not it takes no height, so the list sits on the dock.
    private var shown: Bool { !composing || draft.focusing || pending || keyboardUp }

    var body: some View {
        VStack(spacing: Spacing.x2) {
            if let message = draft.sendError {
                ProblemLabel(message)
                    .transition(.opacity)
            }
            if let quote = draft.quote {
                QuoteCard(message: quote, author: quote.fromUser ? "You" : name) {
                    withAnimation(Motion.snap) { draft.quote = nil }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if !draft.files.isEmpty {
                FileStrip(files: drafting.files)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomLeading)))
            }
            if draft.adding == .camera {
                viewfinder
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if composing {
                if draft.focusing || pending || keyboardUp {
                    composer
                        .transition(.asymmetric(insertion: reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)), removal: .opacity))
                }
            } else {
                searchBar
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: draft.focusing)
        .animation(.easeOut(duration: 0.2), value: keyboardUp)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in if composing { keyboardUp = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in keyboardUp = false }
        .animation(Motion.settle, value: draft.files)
        .animation(Motion.settle, value: draft.adding)
        .animation(Motion.snap, value: draft.quote)
        .animation(Motion.snap, value: draft.sendError)
        .padding(.horizontal, Spacing.x4)
        .padding(.vertical, shown ? Spacing.x2 : 0)
    }

    /// While the search is open: how many messages hold the words and which one is shown, and the older and newer buttons.
    private var searchBar: some View {
        HStack(spacing: Spacing.x3) {
            Text(search.count == 0 ? "No matches" : "\((search.index ?? 0) + 1) of \(search.count)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.inkMuted)
                .monospacedDigit()
            Spacer(minLength: 0)
            Button { step(-1) } label: { Image(systemName: "chevron.up").frame(width: 36, height: 36) }
                .accessibilityLabel("Older match")
            Button { step(1) } label: { Image(systemName: "chevron.down").frame(width: 36, height: 36) }
                .accessibilityLabel("Newer match")
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(.sageText)
        .disabled(search.count == 0)
        .padding(.leading, Spacing.x4)
        .padding(.trailing, Spacing.x1)
        .frame(minHeight: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var composer: some View {
        Composer(form: .thread, text: drafting.text, files: drafting.files, placeholder: "Message \(name)\u{2026}", busy: draft.sending, focusing: draft.focusing, focusLost: { draft.focusing = false }, focusGained: { draft.focusing = true }, choose: { draft.adding = $0 }) { draft.send(threads: threads, files: fileStore, to: agentId) }
    }

    /// The viewfinder the plus opens, in the thread's own surface.
    private var viewfinder: some View {
        CameraPanel(camera: camera, count: draft.files.count, dismissing: false, add: { draft.files.append($0) }, batch: drafting.shots, report: { draft.photoProblem = $0 }, close: { draft.adding = nil })
            .frame(height: CameraPanel.height)
            .background(.black)
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
    }
}
