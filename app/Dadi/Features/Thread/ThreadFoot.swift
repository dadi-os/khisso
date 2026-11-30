import SwiftUI

/// The foot of a thread, which the thread owns now that the tab bar steps aside inside it (as Messages does): the activity
/// chip and the scroll-to-newest button centred over the composer (the button grows out of the chip's glass when the chip is
/// there, and out of nothing when it is not), then what a send waits on (a problem, the quote, staged files, the
/// viewfinder), then the floating composer riding the keyboard; while the thread's search is open its place holds the
/// match count and the older and newer buttons. It is the scroll view's bottom bar, so the system's soft edge fades the
/// messages under it.
struct ThreadFoot: View {
    let agentId: String
    let name: String
    let draft: ThreadDraft
    /// What Hath says the agent is doing, for the chip.
    let state: AgentState
    /// True while the newest message is off screen, which brings the scroll-to-newest button.
    let awayFromBottom: Bool
    /// The camera the plus opens, prepared ahead by the thread.
    let camera: CameraModel
    /// False while the thread's search owns the keyboard, which takes the composer's place.
    let composing: Bool
    /// The search's matches and the index of the current one, while the search is open.
    var search: (count: Int, index: Int?) = (0, nil)
    /// Steps the search to an older (-1) or newer (+1) match.
    var step: (Int) -> Void = { _ in }
    /// Scrolls to the newest message.
    let toNewest: () -> Void

    @Namespace private var glass

    @Environment(ThreadsStore.self) private var threads
    @Environment(FilesStore.self) private var fileStore

    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }

    var body: some View {
        VStack(spacing: Spacing.x2) {
            if ActivityChip.label(state) != nil || (awayFromBottom && composing) {
                GlassEffectContainer(spacing: Spacing.x2) {
                    HStack(spacing: Spacing.x2) {
                        if ActivityChip.label(state) != nil { ActivityChip(glass: glass, state: state) }
                        if awayFromBottom && composing {
                            newest
                                .glassEffectID("newest", in: glass)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .transition(.opacity)
            }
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
            if draft.attaching == .camera {
                viewfinder
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if composing {
                composer
                    .transition(.opacity)
            } else {
                searchBar
                    .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: ActivityChip.label(state))
        .animation(Motion.snap, value: awayFromBottom)
        .animation(Motion.settle, value: draft.files)
        .animation(Motion.settle, value: draft.attaching)
        .animation(Motion.snap, value: draft.quote)
        .animation(Motion.snap, value: draft.sendError)
        .padding(.horizontal, Spacing.x4)
        .padding(.top, Spacing.x2)
        .padding(.bottom, Spacing.x2)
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

    /// The glass circle that returns to the newest message, beside the chip rather than over any text.
    private var newest: some View {
        Button(action: toNewest) {
            Image(systemName: "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.sageText)
                .frame(width: 36, height: 36)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .frostedBacking(.circle)
        .glassEffect(.regular.tint(Color.bone.opacity(0.6)).interactive(), in: .circle)
        .accessibilityLabel("Scroll to newest message")
    }

    private var composer: some View {
        Composer(form: .thread, text: drafting.text, files: drafting.files, placeholder: "Message \(name)\u{2026}", busy: draft.sending, focusing: draft.focusing, focusLost: { draft.focusing = false }, focusGained: { draft.focusing = true }, choose: { draft.attaching = $0 }) { draft.send(threads: threads, files: fileStore, to: agentId) }
    }

    /// The viewfinder the plus opens, in the thread's own surface.
    private var viewfinder: some View {
        CameraPanel(camera: camera, count: draft.files.count, dismissing: false, add: { draft.files.append($0) }, batch: drafting.shots, report: { draft.photoProblem = $0 }, close: { draft.attaching = nil })
            .frame(height: CameraPanel.height)
            .background(.black)
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
    }
}
