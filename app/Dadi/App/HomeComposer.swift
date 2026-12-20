import SwiftUI

/// HomeComposer is the one composer as Home mounts it: Talk to Dadi's on a tab root, the open thread's in a thread. It is
/// one view either way (only whose words it holds changes), so opening a thread or coming back changes the words in the
/// dock and nothing else.
struct HomeComposer: View {
    let stage: ComposerStage
    @Bindable var router: RouterDock
    /// The open thread's agent, its name and its draft; nil on a tab root.
    let thread: (id: String, name: String, draft: ThreadDraft)?
    /// True while the router is routing, here or on another device.
    let routing: Bool
    /// False while dadi is out of reach.
    let online: Bool
    /// Hands the router's draft to the router.
    let sendToRouter: () -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(FilesStore.self) private var fileStore
    @Environment(\.holdsStill) private var held
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The page dims under a lifted Talk to Dadi, which is not the page's own; the tracker watches the socket and the page's
    /// touches; the carrier holds the composer where the keyboard carries it, with what it reads from the environment.
    var body: some View {
        ZStack {
            if thread == nil { ComposerScrim(stage: stage) }
            ComposerTracker(stage: stage, padding: stage.dismissPadding).allowsHitTesting(false)
            ComposerCarrier(stage: stage, rest: stage.rest) {
                composer
                    .environment(fileStore)
                    .environment(\.holdsStill, held)
                    .dynamicTypeSize(typeSize)
            }
        }
        .ignoresSafeArea()
    }

    private var composer: some View {
        let draft = thread.map { Bindable($0.draft) }
        return Composer(stage: stage, subject: thread?.id ?? "", text: draft?.text ?? $router.draft, files: draft?.files ?? $router.files,
                 placeholder: placeholder, brief: thread == nil ? placeholder : "Message\u{2026}", mark: thread == nil, working: routing,
                 busy: thread?.draft.sending ?? routing, enabled: online, focusing: draft?.focusing ?? $router.composing) {
            if let thread {
                if let message = thread.draft.sendError {
                    ProblemLabel(message).transition(.opacity)
                }
                if let quote = thread.draft.quote {
                    QuoteCard(message: quote, author: quote.fromUser ? "You" : thread.name) {
                        withAnimation(Motion.snap) { thread.draft.quote = nil }
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            } else if let message = router.sendError {
                ProblemLabel("Not sent: \(message.trimmingCharacters(in: CharacterSet(charactersIn: ". "))). Send again to retry.").transition(.opacity)
            } else if routing, router.composing {
                Text("Available when Dadi has finished routing")
                    .font(.caption)
                    .foregroundStyle(.inkMuted)
                    .padding(.horizontal, Spacing.x1)
            }
        } send: {
            if let thread { thread.draft.send(threads: threads, files: fileStore, to: thread.id) } else { sendToRouter() }
        }
        .dadiAnimation(Motion.snap, value: thread?.draft.quote)
        .dadiAnimation(Motion.snap, value: thread?.draft.sendError)
        .dadiAnimation(Motion.snap, value: router.sendError)
    }

    /// What the empty field says: who the words go to, or that Dadi is routing.
    private var placeholder: String {
        if let thread { return "Message \(thread.name)\u{2026}" }
        return routing && !router.composing ? "Dadi is routing\u{2026}" : "Talk to Dadi"
    }
}
