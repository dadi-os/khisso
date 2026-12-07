import SwiftUI

/// ComposerRow is the composer's glass: the plus, the field and the send button as shapes of one liquid glass.
///
/// Seated in the dock (`open` false) it is the field alone, drawn on the dock's own glass with none of its own, its last line,
/// the send button small inside its end once there is something to send. Lifted (`open`), the plus stands at the field's
/// start and the send button, while there is something to send, at its end. It changes between the two in the transaction
/// that moves it (the keyboard's), with no animation of its own, so the shapes and the words inside them flow out and back
/// on the row's own motion; only the send button coming and going while the row stands still has a spring. The plus opens
/// the menu of sources, and Camera grows it into the viewfinder in place while the field stays mounted, unseen, still
/// holding the keyboard.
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
    /// True once the row has lifted out of the dock: as many lines as it needs, the plus and the send button beside the field.
    let open: Bool
    /// 0 seated on the dock's glass, 1 on its own, and between the two while it travels: its own glass and rim come with it.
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
    /// The field's height with every line laid out, the height the words span at the field's width, and the height of one line.
    @State private var wordsHeight: CGFloat = 0
    @State private var spanHeight: CGFloat = 0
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
    /// The spring the send button comes and goes on while the row stands still.
    private var flow: Animation? { reduced ? nil : .spring(response: 0.42, dampingFraction: 0.82) }

    private var ready: Bool { Composer<EmptyView>.canSend(text: text, files: files.count, sending: busy) }

    /// The button is out while there is something to send or a send is in flight.
    private var showsSend: Bool { ready || busy }

    /// The words show their last line alone: seated, once a line has been measured.
    private var folded: Bool { !open && lineHeight > 0 }

    private var shape: some InsettableShape {
        RoundedRectangle(cornerRadius: minHeight / 2 + (ComposerPlacement.rowHeight / 2 - minHeight / 2) * morph, style: .continuous)
    }

    var body: some View {
        GlassEffectContainer(spacing: merge) {
            HStack(alignment: .bottom, spacing: plus == .closed ? gap : 0) {
                if open { surface }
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
        .animation(reduced ? nil : Motion.snap, value: subject)
        .sensoryFeedback(.arrive, trigger: opened)
        .addPickers(files: $files, text: $text, problem: $problem, library: $libraryOpen, documents: $filesOpen, box: $boxOpen, camera: camera)
        .onChange(of: open) { _, now in if !now { closeCamera() } }
        .onDisappear { batch.release(into: &files) }
    }

    private var field: some View {
        let seatedSendShown = !open && showsSend
        let trailing: CGFloat = seatedSendShown ? seatedSend + Spacing.x4 : Spacing.x4
        return words
            .padding(.leading, mark ? Spacing.x3 : Spacing.x4)
            .padding(.trailing, trailing)
            .padding(.vertical, Spacing.x3)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .contentShape(shape)
            .onTapGesture { focused.wrappedValue = true }
            .modifier(FieldGlass(morph: morph, least: minHeight))
            .glassEffectID("field", in: glass)
            .overlay(alignment: .trailing) {
                if seatedSendShown {
                    sendControl(seatedSend, arrow: .subheadline.weight(.bold)).padding(.trailing, (minHeight - seatedSend) / 2)
                }
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.6)
    }

    /// The mark and the words, which change with the subject inside the same glass. The words are always laid out whole and
    /// shown through a window, every line open and their last line seated: the lines fold away with the glass around them
    /// in the transaction that changes the row's shape, never on a spring of their own. The last line is found from the
    /// words' own span, since the field keeps the height it had when a wider row re-wraps its words onto fewer lines.
    private var words: some View {
        HStack(spacing: Spacing.x2) {
            if mark { DadiMark(active: working).transition(.scale.combined(with: .opacity)) }
            TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(enabled ? Color.inkMuted : Color.inkFaint), axis: .vertical)
                .focused(focused)
                .lineLimit(1...6)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
                .background(alignment: .top) {
                    Text(verbatim: text.isEmpty ? " " : text + (text.hasSuffix("\n") ? " " : "")).lineLimit(6).fixedSize(horizontal: false, vertical: true).hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { spanHeight = $0 }
                }
                .offset(y: folded ? -max(0, spanHeight - lineHeight) : 0)
                .frame(height: folded ? lineHeight : wordsHeight, alignment: .top)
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
                .accessibilityAction { focused.wrappedValue = true }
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

/// FieldGlass is the field's own glass and rim, which come and go with `morph` as the row travels: the row keeps its glass
/// all the way down to the dock and gives way to the dock's only once it is seated, and takes it back the moment it leaves.
private struct FieldGlass: ViewModifier, Animatable {
    /// 0 seated on the dock's glass, 1 on its own.
    nonisolated var morph: CGFloat
    /// The field's least height, which rounds its ends.
    let least: CGFloat

    nonisolated var animatableData: CGFloat {
        get { morph }
        set { morph = newValue }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: least / 2 + (ComposerPlacement.rowHeight / 2 - least / 2) * morph, style: .continuous)
        content
            .glassEffect(morph > 0.01 ? .regular.interactive() : .identity, in: shape)
            .overlay { shape.strokeBorder(Color.sageLine.opacity(0.42 * Double(min(1, morph * 4))), lineWidth: 1) }
    }
}
