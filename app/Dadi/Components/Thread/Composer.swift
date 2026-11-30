import SwiftUI
import UIKit

/// The message composer, in two forms that share the field, the send button and the way a send lowers the keyboard.
///
/// `.router` is Talk to Dadi's: two shapes of one liquid glass. Once there is something to send, the button flows out of
/// the field's end on one spring and the field draws in to make room, and it flows back in when the field empties; the
/// glass only melds while the shapes move. Its plus grows into the viewfinder in place, and it picks its own photos and
/// files (`attachPickers` on it). Sending puts the keyboard away a beat after the bubble.
///
/// `.thread` is a thread's: a compact bar on glass at the foot of its page, whose plus hands the chosen source to
/// `choose` so the thread presents it above the bar. Its field rides the keyboard, and sending lowers both at once.
struct Composer: View {
    /// Which composer this is.
    enum Form {
        case router, thread
    }

    let form: Form
    @Binding var text: String
    /// Photos and files waiting to go with the message.
    @Binding var files: [DraftFile]
    let placeholder: String
    /// A send is in flight: the button spins and another send waits.
    let busy: Bool
    /// True while the cursor is wanted in the field. Turning it off resigns the field, which lowers the keyboard and the
    /// composer riding it in one motion.
    var focusing = false
    /// Called when the field loses the keyboard, so its owner can stop wanting it.
    var focusLost: (() -> Void)?
    /// Called when the field takes the keyboard by a tap on it, so its owner knows it is wanted.
    var focusGained: (() -> Void)?
    /// Thread form: called with the source the plus chose. The router form handles its sources itself.
    var choose: ((AttachSource) -> Void)?
    /// Sends the message.
    let send: () -> Void

    @Namespace private var glass
    @FocusState private var focused: Bool
    @State private var attach = Attach.closed
    @State private var camera = CameraModel()
    @State private var batch = CaptureBatch<DraftFile>()
    @State private var libraryOpen = false
    @State private var filesOpen = false
    @State private var problem: String?
    @State private var opened = 0
    @State private var dismissing = false
    /// The composer's width, which the open viewfinder fills.
    @State private var width: CGFloat = 0

    /// What the router's plus is showing: itself, with its menu of sources, or the camera.
    private enum Attach: Equatable {
        case closed, camera
    }

    /// The gap between field and button at rest, wider than `merge`.
    private let gap: CGFloat = 10
    /// How near the two shapes must be for their glass to meld.
    private let merge: CGFloat = 6
    /// How long the sent bubble leads before the keyboard starts down, so the two motions follow one another instead of
    /// landing together.
    private let keyboardLag: Duration = .milliseconds(160)

    /// Whether `text` or `files` give a message to send while nothing is `sending`.
    nonisolated static func canSend(text: String, files: Int, sending: Bool) -> Bool {
        !sending && (files > 0 || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var ready: Bool { Self.canSend(text: text, files: files.count, sending: busy) }

    /// The button is out while there is something to send or a send is in flight.
    private var showsSend: Bool { ready || busy }

    var body: some View {
        switch form {
        case .router: router
        case .thread: bar
        }
    }

    // MARK: Shared

    private var field: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .focused($focused)
            .lineLimit(1...(form == .router ? 6 : 4))
            .textFieldStyle(.plain)
            .foregroundStyle(.ink)
            .onSubmit(submit)
    }

    // The router's field as the bar draws it: the dadi mark leading, the words to its right.
    private var routerField: some View { HStack(spacing: Spacing.x2) { DadiMark(active: busy); field } }

    private func sendButton(diameter: CGFloat, arrow: Font) -> some View {
        Button(action: submit) {
            ZStack {
                if busy {
                    ProgressView().controlSize(.small).tint(.bone)
                } else {
                    Image(systemName: "arrow.up")
                        .font(arrow)
                        .foregroundStyle(.bone)
                }
            }
            .frame(width: diameter, height: diameter)
            .background { if form == .thread { Circle().fill(Color.sageDeep) } }
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
    }

    private var sendControl: some View {
        Group {
            switch form {
            case .router:
                sendButton(diameter: 46, arrow: .body.weight(.bold))
                    .glassEffect(.regular.tint(.sageDeep).interactive(), in: .circle)
                    .glassEffectID("send", in: glass)
            case .thread:
                sendButton(diameter: 34, arrow: .subheadline.weight(.bold))
            }
        }
        .disabled(!ready)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel("Send")
    }

    /// Sends, then lowers the keyboard: the router's a beat behind the bubble, the thread's with the bar.
    private func submit() {
        if form == .router { closeCamera() }
        guard ready else { return }
        send()
        switch form {
        case .router:
            Task {
                do { try await Task.sleep(for: keyboardLag) } catch { return }
                withAnimation(Motion.settle) { focused = false }
            }
        case .thread:
            focused = false
        }
    }

    // MARK: Thread

    /// Thaali's composer: one glass bar holding the plus (a menu of sources), the growing field and, once there is something to
    /// send, the sage send disc. Round while it is one line, a rounded rectangle when it grows.
    private var bar: some View {
        HStack(alignment: .bottom, spacing: Spacing.x1) {
            AttachMenu(choose: { choose?($0) }) {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.sageDeep)
                    .frame(width: 32, height: 32)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.circle)
            }
            field.frame(minHeight: 44)
            if showsSend {
                sendControl
                    .padding(.bottom, Spacing.x1)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.x1)
        .padding(.trailing, showsSend ? 0 : Spacing.x3)
        .frame(maxWidth: .infinity, minHeight: 44)
        .frostedBacking(.rect(cornerRadius: 24, style: .continuous))
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
        .animation(Motion.snap, value: showsSend)
        .onChange(of: focusing, initial: true) { _, now in focused = now }
        .onChange(of: focused) { _, has in if has { focusGained?() } else { focusLost?() } }
    }

    // MARK: Router

    private var router: some View {
        VStack(spacing: 0) {
            if !files.isEmpty {
                FileStrip(files: $files)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomLeading)))
            }
            if let problem {
                ProblemLabel(problem)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Spacing.x1)
                    .padding(.bottom, Spacing.x2)
                    .transition(.opacity)
            }
            fieldRow
        }
        .animation(Motion.settle, value: files)
        .animation(Motion.snap, value: problem)
        .sensoryFeedback(.arrive, trigger: opened)
        .frame(maxWidth: 680)
        .attachPickers(files: $files, problem: $problem, library: $libraryOpen, documents: $filesOpen, camera: camera)
        .onDisappear { batch.release(into: &files) }
        .onChange(of: focusing, initial: true) { _, now in focused = now }
    }

    /// The plus, which is also the viewfinder: a glass circle at the field's
    /// start whose menu offers the sources. Choosing Camera grows it into
    /// the viewfinder while the field stays mounted, unseen and still holding
    /// the keyboard, and the send button gives way; it shrinks back into the
    /// plus when closed. The viewfinder is laid out at its open size from the
    /// start and the growing surface uncovers it from the plus's corner, so the
    /// live preview never resizes mid-animation.
    private var surface: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        return ZStack {
            switch attach {
            case .camera:
                CameraPanel(camera: camera, count: files.count, dismissing: dismissing, add: { files.append($0) }, batch: $batch, report: { problem = $0 }, close: closeCamera)
                    .frame(width: max(width, 46), height: CameraPanel.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.16)),
                        removal: .opacity.animation(.easeIn(duration: 0.2).delay(0.12))
                    ))
            case .closed:
                AttachMenu(choose: chooseSource) {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(width: 46, height: 46)
                        .contentShape(.circle)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: attach == .closed ? (focusing ? 46 : 0) : .infinity)
        .frame(height: attach == .camera ? CameraPanel.height : 46)
        .opacity(focusing || attach == .camera ? 1 : 0)
        .background(Color.black.opacity(attach == .camera ? 1 : 0), in: shape)
        .clipShape(shape)
        .glassEffect(.regular.interactive(), in: shape)
        .glassEffectID("plus", in: glass)
    }

    private var fieldRow: some View {
        GlassEffectContainer(spacing: merge) {
            HStack(alignment: .bottom, spacing: attach == .closed && focusing ? gap : 0) {
                surface
                routerField
                    .padding(.leading, Spacing.x3)
                    .padding(.trailing, Spacing.x4)
                    .padding(.vertical, Spacing.x3)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 23, style: .continuous))
                    .glassEffectID("field", in: glass)
                    .overlay {
                        RoundedRectangle(cornerRadius: 23, style: .continuous)
                            .strokeBorder(Color.sageLine.opacity(0.42), lineWidth: 1)
                    }
                    .frame(maxWidth: attach == .closed ? .infinity : 0)
                    .clipped()
                    .opacity(attach == .closed ? 1 : 0)
                    .allowsHitTesting(attach == .closed)
                    .accessibilityHidden(attach != .closed)
                if attach == .closed, showsSend {
                    sendControl
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(.spring(response: 0.4, dampingFraction: 0.88), value: attach)
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: focusing)
        .animation(.spring(response: 0.42, dampingFraction: 0.82), value: showsSend)
    }

    private func chooseSource(_ source: AttachSource) {
        switch source {
        case .camera: openCamera()
        case .library: libraryOpen = true
        case .files: filesOpen = true
        }
    }

    /// Grows the plus into the viewfinder, leaving the keyboard where it is.
    private func openCamera() {
        problem = nil
        attach = .camera
        opened += 1
    }

    /// Closes in one motion: the controls fade while the surface shrinks back
    /// into the plus, the frozen preview clipped inside it; the panel stops the
    /// camera as it leaves.
    private func closeCamera() {
        batch.release(into: &files)
        guard attach == .camera, !dismissing else { return }
        dismissing = true
        attach = .closed
        Task {
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            dismissing = false
        }
    }
}
