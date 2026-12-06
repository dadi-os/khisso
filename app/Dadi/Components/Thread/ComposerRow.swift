import SwiftUI

/// ComposerRow is the composer's glass: the plus, the field and the send button as shapes of one liquid glass.
///
/// Seated in the dock (`open` false) it is the field alone, drawn on the dock's own glass with none of its own, its last line,
/// the send button small inside its end once there is something to send. Lifted (`open`), the send button flows out of the
/// field's end on one spring, the field drawing in to make room, and back in when it lands or empties; the plus flows out
/// of the field's start on the same spring once the composer stands `expanded`, and goes back in the moment it no longer does
/// (a finger takes the keyboard, a touch sets the composer down), before the row travels; the glass only melds while the shapes move. The plus opens the menu of sources, and Camera grows it
/// into the viewfinder in place while the field stays mounted, unseen, still holding the keyboard.
struct ComposerRow: View {
    @Binding var text: String
    /// Photos and files waiting to go with the message.
    @Binding var files: [DraftFile]
    /// What the empty field says, and what VoiceOver calls it.
    let prompt: String
    let label: String
    /// Whose words these are; the field's words change with it, the glass stays.
    let subject: String
    /// The dadi mark leads the words.
    let mark: Bool
    /// The mark's arc turns: Dadi is routing.
    let working: Bool
    /// A send is in flight: the button spins and another send waits.
    let busy: Bool
    /// False while dadi is out of reach.
    let enabled: Bool
    /// True once the row has lifted out of the dock: its own glass, as many lines as it needs, the send button beside the field.
    let open: Bool
    /// True while the composer stands expanded (the keyboard all the way up and still): the plus is out beside the field.
    let expanded: Bool
    /// 0 seated on the dock's glass, 1 on its own: the row's own rim comes with it.
    let morph: CGFloat
    /// The field's least height.
    let minHeight: CGFloat
    /// Whether the field has the keyboard.
    var focused: FocusState<Bool>.Binding
    /// Why the last photo or file was not added.
    @Binding var problem: String?
    /// Sends the message.
    let send: () -> Void

    @Namespace private var glass
    @ReducedMotion private var reduced
    @State private var plus = Plus.closed
    @State private var camera = CameraModel()
    @State private var batch = CaptureBatch<DraftFile>()
    @State private var libraryOpen = false
    @State private var filesOpen = false
    @State private var boxOpen = false
    @State private var opened = 0
    @State private var dismissing = false
    /// The row's width, which the open viewfinder fills.
    @State private var width: CGFloat = 0
    /// The words' own height, every line laid out, and the height of one line: the field shows between the two by `morph`.
    @State private var wordsHeight: CGFloat = 0
    @State private var lineHeight: CGFloat = 0

    /// What the plus is showing: itself, with its menu of sources, or the camera.
    private enum Plus: Equatable {
        case closed, camera
    }

    /// The gap between the shapes at rest, wider than `merge`, the distance within which their glass melds.
    private let gap: CGFloat = 10
    private let merge: CGFloat = 6
    /// The send button inside the seated field.
    private let seatedSend: CGFloat = 34
    /// The one spring every shape of the row moves on.
    private var flow: Animation? { reduced ? nil : .spring(response: 0.42, dampingFraction: 0.82) }

    /// The plus going back in, quicker than it comes out: it is out of the way before the row moves.
    private var retreat: Animation? { reduced ? nil : .spring(response: 0.26, dampingFraction: 0.9) }

    private var ready: Bool { Composer<EmptyView>.canSend(text: text, files: files.count, sending: busy) }

    /// The button is out while there is something to send or a send is in flight.
    private var showsSend: Bool { ready || busy }

    private var shape: some InsettableShape {
        RoundedRectangle(cornerRadius: minHeight / 2 + (ComposerPlacement.rowHeight / 2 - minHeight / 2) * morph, style: .continuous)
    }

    var body: some View {
        GlassEffectContainer(spacing: merge) {
            HStack(alignment: .bottom, spacing: plus == .closed ? gap : 0) {
                if open, expanded || plus == .camera { surface }
                field
                    .frame(maxWidth: plus == .closed ? .infinity : 0)
                    .clipped()
                    .opacity(plus == .closed ? 1 : 0)
                    .allowsHitTesting(plus == .closed)
                    .accessibilityHidden(plus != .closed)
                if open, plus == .closed, showsSend { sendControl(ComposerPlacement.rowHeight, arrow: .body.weight(.bold)) }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(reduced ? nil : .spring(response: 0.4, dampingFraction: 0.88), value: plus)
        .animation(flow, value: showsSend)
        .animation(flow, value: open)
        .animation(expanded ? flow : retreat, value: expanded)
        .animation(reduced ? nil : Motion.snap, value: subject)
        .sensoryFeedback(.arrive, trigger: opened)
        .addPickers(files: $files, text: $text, problem: $problem, library: $libraryOpen, documents: $filesOpen, box: $boxOpen, camera: camera)
        .onChange(of: open) { _, now in if !now { closeCamera() } }
        .onDisappear { batch.release(into: &files) }
    }

    private var field: some View {
        let seatedSendShown = !open && showsSend
        let trailing: CGFloat = seatedSendShown ? seatedSend + Spacing.x4 : Spacing.x4
        let rim: Double = 0.42 * Double(min(1, morph * 4))
        return words
            .padding(.leading, mark ? Spacing.x3 : Spacing.x4)
            .padding(.trailing, trailing)
            .padding(.vertical, Spacing.x3)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .contentShape(shape)
            .onTapGesture { focused.wrappedValue = true }
            .glassEffect(morph > 0 ? .regular.interactive() : .identity, in: shape)
            .glassEffectID("field", in: glass)
            .overlay { shape.strokeBorder(Color.sageLine.opacity(rim), lineWidth: 1) }
            .overlay(alignment: .trailing) {
                if seatedSendShown {
                    sendControl(seatedSend, arrow: .subheadline.weight(.bold)).padding(.trailing, (minHeight - seatedSend) / 2)
                }
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.6)
    }

    /// The mark and the words, which change with the subject inside the same glass. The words are always laid out whole and
    /// shown through a window that `morph` sizes (ComposerPlacement.shownWords), held to their last line: the lines fold away
    /// with the glass around them, on the one driver that places the row, never on a spring of their own.
    private var words: some View {
        HStack(spacing: Spacing.x2) {
            if mark { DadiMark(active: working).transition(.scale.combined(with: .opacity)) }
            TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(enabled ? Color.inkMuted : Color.inkFaint), axis: .vertical)
                .focused(focused)
                .lineLimit(1...6)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
                .frame(height: ComposerPlacement.shownWords(line: lineHeight, whole: wordsHeight, morph: morph), alignment: .bottom)
                .clipped()
                .background {
                    Text(verbatim: " ").fixedSize().hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { lineHeight = $0 }
                }
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .foregroundStyle(.ink)
                .onSubmit(submit)
                .accessibilityLabel(label)
                .id(subject)
                .transition(reduced ? AnyTransition.opacity : AnyTransition(.blurReplace))
        }
    }

    private func sendControl(_ diameter: CGFloat, arrow: Font) -> some View {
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
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(.sageDeep).interactive(), in: .circle)
        .glassEffectID("send", in: glass)
        .disabled(!ready)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityLabel("Send")
    }

    /// Sends, then lowers the keyboard, which sets the composer back down in the dock.
    private func submit() {
        closeCamera()
        guard ready else { return }
        send()
        focused.wrappedValue = false
    }

    /// The plus, which is also the viewfinder: a glass circle at the field's start whose menu offers the sources. Choosing
    /// Camera grows it into the viewfinder while the send button gives way; it shrinks back into the plus when closed. The
    /// viewfinder is laid out at its open size from the start and the growing surface uncovers it from the plus's corner, so
    /// the live preview never resizes mid-animation.
    private var surface: some View {
        // A true circle while it is the plus (the menu morphs out of and back into this glass shape); the rounded panel only
        // while it is the camera.
        let shape = plus == .camera ? AnyShape(RoundedRectangle(cornerRadius: 36, style: .continuous)) : AnyShape(Circle())
        return ZStack {
            switch plus {
            case .camera:
                CameraPanel(camera: camera, count: files.count, dismissing: dismissing, add: { files.append($0) }, batch: $batch, report: { problem = $0 }, close: closeCamera)
                    .frame(width: max(width, ComposerPlacement.rowHeight), height: CameraPanel.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.16)),
                        removal: .opacity.animation(.easeIn(duration: 0.2).delay(0.12))
                    ))
            case .closed:
                AddMenu(choose: chooseSource) {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(width: ComposerPlacement.rowHeight, height: ComposerPlacement.rowHeight)
                        .contentShape(.circle)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: plus == .closed ? ComposerPlacement.rowHeight : .infinity)
        .frame(height: plus == .camera ? CameraPanel.height : ComposerPlacement.rowHeight)
        .background(Color.black.opacity(plus == .camera ? 1 : 0), in: shape)
        .clipShape(shape)
        .glassEffect(.regular.interactive(), in: shape)
        .glassEffectID("plus", in: glass)
    }

    private func chooseSource(_ source: AddSource) {
        switch source {
        case .camera:
            problem = nil
            plus = .camera
            opened += 1
        case .library: libraryOpen = true
        case .files: filesOpen = true
        case .box: boxOpen = true
        }
    }

    /// Closes in one motion: the controls fade while the surface shrinks back into the plus, the frozen preview clipped
    /// inside it; the panel stops the camera as it leaves.
    private func closeCamera() {
        batch.release(into: &files)
        guard plus == .camera, !dismissing else { return }
        dismissing = true
        plus = .closed
        Task {
            do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
            dismissing = false
        }
    }
}
