import SwiftUI

/// The router's one lane as the dock sees it: Ankur's draft, whether the
/// composer is open, and whether his words are with the router. Chats' list,
/// the tab bar's accessory and the composer over the page all read it.
@MainActor
@Observable
final class RouterDock {
    var draft = ""
    var files: [DraftFile] = []
    /// True while the composer is open over the page.
    var composing = false
    /// True while this device's words are with the router.
    private(set) var sending = false
    private(set) var handedOff = 0

    /// Opens the composer, starting it with `words` when it is empty.
    func compose(_ words: String = "") {
        if draft.isEmpty { draft = words }
        composing = true
    }

    /// Uploads the staged files to the month's Inbox through `nas`, then hands the router one link per file and the
    /// draft. `sent` runs with each message the router sent, once it is done; a run that sent nothing is a valid outcome
    /// and leaves the dock quiet. `failed` runs with the reason after the draft is back in the composer, the files
    /// with their own upload states so a retry skips those already on the box.
    func send(_ hath: HathClient, nas: NasClient, sent: @escaping @MainActor ([RoutedMessage]) -> Void, failed: @escaping @MainActor (String) -> Void) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !files.isEmpty, !sending else { return }
        draft = ""
        composing = false
        sending = true
        Task {
            defer { sending = false }
            do {
                let paths = try await Inbox.upload(files, now: .now, put: { folder, file in try await nas.upload(file.url, named: file.name, mediaType: file.mediaType, to: folder) }, report: { files.setUpload($0, $1) })
                let response = try await hath.route(Inbox.message(paths: paths, typed: text))
                files.forEach { $0.discard() }
                files = []
                if !response.messages.isEmpty {
                    handedOff += 1
                    sent(response.messages)
                }
            } catch {
                draft = text
                failed(error.localizedDescription)
            }
        }
    }
}

/// The router's mark: a ring around the Gujarati da, with a sage arc turning
/// around it while a run is active.
struct RouterMark: View {
    let active: Bool
    var size: CGFloat = 26

    @State private var turn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.sageLine, lineWidth: 1.5)
            if active {
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(Color.sage, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .padding(1)
                    .rotationEffect(.degrees(turn ? 360 : 0))
            }
            Text("દ")
                .font(.wordmark(size * 0.55, weight: .semibold))
                .inkCentered(.letter, size: size * 0.55)
                .foregroundStyle(.sageDeep)
        }
        .frame(width: size, height: size)
        .onChange(of: active, initial: true) {
            turn = false
            guard active, !reduceMotion else { return }
            withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { turn = true }
        }
        .accessibilityHidden(true)
    }
}

/// The dock: a glass capsule above the tab bar that opens the composer. It says
/// what the router is doing, whichever device started it.
struct RouterDockBar: View {
    let dock: RouterDock
    /// True while any router run is in flight, here or on another device.
    let active: Bool
    /// False while dadi is out of reach: the dock dims and cannot be opened.
    let online: Bool
    var body: some View {
        Button { dock.compose() } label: {
            HStack(spacing: 10) {
                RouterMark(active: active)
                Text(title)
                    .font(.body)
                    .foregroundStyle(online ? (dock.draft.isEmpty ? Color.inkMuted : .ink) : .inkFaint)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(!online)
        .opacity(online ? 1 : 0.6)
        .accessibilityLabel(title)
        .accessibilityHint(online ? "Opens the message field" : "")
    }

    private var title: String {
        if !online { return "dadi is offline" }
        return dock.draft.isEmpty ? "Talk to Dadi" : dock.draft
    }
}

/// The composer over the page: the page dims and the field sits above the keyboard. It stays mounted while closed, so
/// closing resigns the field and the composer glides down with the keyboard as it fades, with no view removed mid-motion.
/// A second send waits while the router is active.
struct RouterCompose: View {
    @Bindable var dock: RouterDock
    let active: Bool
    let send: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(dock.composing ? 0.18 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(dock.composing)
                .onTapGesture { dock.composing = false }
            VStack(alignment: .leading, spacing: 8) {
                Composer(form: .router, text: $dock.draft, files: $dock.files, placeholder: "Message Dadi…", busy: active, focusing: dock.composing, send: send)
                if active {
                    Text("Available when Dadi has finished routing")
                        .font(.caption)
                        .foregroundStyle(.inkMuted)
                        .padding(.horizontal, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .opacity(dock.composing ? 1 : 0)
            .allowsHitTesting(dock.composing)
            .accessibilityHidden(!dock.composing)
        }
        .animation(.easeOut(duration: 0.25), value: dock.composing)
    }
}
