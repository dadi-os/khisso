import SwiftUI

/// The foot of a thread, which the thread owns now that the tab bar steps aside inside it (as Messages does): the activity
/// chip centred over the composer with the scroll-to-newest button trailing on the same line, then what a send waits on (a
/// problem, the quote, staged files, the viewfinder), then the composer riding the keyboard. It sits in one bottom safe-area
/// inset, so messages fade out under it and never show through a gap.
struct ThreadFoot: View {
    let agentId: String
    let name: String
    let draft: ThreadDraft
    /// What Hath says the agent is doing, for the chip.
    let state: AgentState
    /// True while the newest message is off screen, which brings the scroll-to-newest button.
    let awayFromBottom: Bool
    /// Why Stop failed, if it did.
    let problem: String?
    /// The camera the plus opens, prepared ahead by the thread.
    let camera: CameraModel
    /// False while the thread's search owns the keyboard, which takes the composer's place.
    let composing: Bool
    /// Scrolls to the newest message.
    let toNewest: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(FilesStore.self) private var fileStore

    private var drafting: Bindable<ThreadDraft> { Bindable(draft) }

    var body: some View {
        VStack(spacing: Spacing.x2) {
            if ActivityChip.label(state) != nil || awayFromBottom {
                ZStack {
                    ActivityChip(state: state)
                    if awayFromBottom {
                        newest.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .transition(.opacity)
            }
            if let message = draft.sendError ?? problem {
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
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: Color.bone.opacity(0), location: 0), .init(color: Color.bone, location: 0.3)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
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
