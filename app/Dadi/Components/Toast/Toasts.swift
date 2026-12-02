import SwiftUI

/// The part of dadi a toast is about, which picks its symbol.
enum ToastModule {
    case ghar, chaavi, yaad, hath, system, timeline, dadi

    var symbol: String {
        switch self {
        case .ghar: "house"
        case .chaavi: "key"
        case .yaad: "brain"
        case .hath: "point.3.connected.trianglepath.dotted"
        case .system: "server.rack"
        case .timeline: "calendar"
        case .dadi: "paperplane"
        }
    }
}

/// A button on a toast, such as Retry: it runs `run` and puts the toast away.
struct ToastAction {
    let title: String
    /// What the button does.
    let run: @MainActor () -> Void
}

/// One toast: a title and detail, folded with an earlier toast of the same key.
struct Toast: Identifiable, Equatable {
    /// Toasts with the same key fold into one.
    let key: String
    let title: String
    var detail: String?
    /// The symbol before the title; a module's symbol, or the chat bubble when none applies.
    var symbol = "bubble.left.fill"
    /// True for a failure: the symbol and title read in the danger color.
    var failure = false
    /// Runs when the toast is tapped.
    var open: (@MainActor () -> Void)?
    /// A button at the toast's trailing edge, such as Retry.
    var action: ToastAction?
    /// True when it stays until it is tapped instead of holding for `Toaster.hold`.
    var sticky = false

    var id: String { key }

    static func == (lhs: Toast, rhs: Toast) -> Bool {
        lhs.key == rhs.key && lhs.title == rhs.title && lhs.detail == rhs.detail
    }
}

/// The toasts on screen, newest first. A toast holds for five seconds (a sticky one until it is tapped), a
/// repeat of its key replaces it and restarts the hold, and a tap runs its
/// action and puts it away.
@MainActor
@Observable
final class Toaster {
    /// How long a toast holds.
    static let hold: Duration = .seconds(5)
    /// Most toasts on screen at once.
    private static let limit = 3

    private(set) var toasts: [Toast] = []
    /// The views showing the toasts, oldest first; the last is the one that is on top.
    fileprivate var surfaces: [UUID] = []
    fileprivate var topSurface: UUID? { surfaces.last }
    private var holds: [String: Task<Void, Never>] = [:]

    /// Shows `toast`, folding it into one already up under its key.
    func show(_ toast: Toast) {
        withAnimation(Motion.snap) {
            toasts.removeAll { $0.key == toast.key }
            toasts.insert(toast, at: 0)
            if toasts.count > Self.limit { dismiss(toasts[Self.limit].key) }
        }
        holds[toast.key]?.cancel()
        guard !toast.sticky else { return holds[toast.key] = nil }
        holds[toast.key] = Task {
            do { try await Task.sleep(for: Self.hold) } catch { return }
            dismiss(toast.key)
        }
    }

    /// Puts the toast under `key` away.
    func dismiss(_ key: String) {
        holds[key]?.cancel()
        holds[key] = nil
        withAnimation(Motion.snap) { toasts.removeAll { $0.key == key } }
    }
}

extension View {
    /// Floats `toaster`'s toasts `inset` points under the top of the safe area, over the content, which they never move.
    /// Every surface that calls this (the page, a sheet over it) registers with the toaster, and only the newest one that is
    /// on screen shows the stack, so a toast appears once and above whatever covers the page.
    func toasts(_ toaster: Toaster, inset: CGFloat = 8) -> some View {
        modifier(ToastSurface(toaster: toaster, inset: inset))
    }
}

private struct ToastSurface: ViewModifier {
    let toaster: Toaster
    let inset: CGFloat
    @State private var surface = UUID()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if toaster.topSurface == surface { ToastStack(toaster: toaster).padding(.top, inset) }
            }
            .onAppear { toaster.surfaces.append(surface) }
            .onDisappear { toaster.surfaces.removeAll { $0 == surface } }
    }
}

/// The toasts, as glass cards 8 pt under the top bar.
struct ToastStack: View {
    let toaster: Toaster

    var body: some View {
        VStack(spacing: Spacing.x2) {
            ForEach(toaster.toasts) { toast in
                HStack(spacing: Spacing.x2) {
                    Button {
                        toast.open?()
                        toaster.dismiss(toast.key)
                    } label: {
                        HStack(alignment: .top, spacing: Spacing.x2) {
                            Image(systemName: toast.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(toast.failure ? Color.danger : .sageDeep)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(toast.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(toast.failure ? Color.danger : .ink)
                                    .lineLimit(1)
                                if let detail = toast.detail {
                                    Text(detail)
                                        .font(.footnote)
                                        .foregroundStyle(.inkMuted)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if let action = toast.action {
                        Button(action.title) {
                            toaster.dismiss(toast.key)
                            action.run()
                        }
                        .font(.subheadline.weight(.semibold))
                        .tint(.sageDeep)
                    }
                }
                .padding(.horizontal, Spacing.x3)
                .padding(.vertical, Spacing.x2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.x4)
        .frame(maxWidth: 520)
        .accessibilityElement(children: .contain)
    }
}
