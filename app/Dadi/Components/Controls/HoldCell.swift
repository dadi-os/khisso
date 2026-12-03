import SwiftUI
import UIKit

/// HoldItem is one line of a hold menu: an action, drawn by UIKit in the context menu and offered to VoiceOver as the cell's
/// actions, or, with no `perform`, a line of detail the menu shows and nothing runs (a status pill's usage).
struct HoldItem: Identifiable {
    let title: String
    var symbol: String?
    /// Drawn in red and placed as the menu asks (Stop).
    var destructive = false
    /// Runs the action once the menu has closed; nil for a line of detail.
    let perform: (() -> Void)?

    init(title: String, symbol: String? = nil, destructive: Bool = false, perform: (() -> Void)? = nil) {
        self.title = title
        self.symbol = symbol
        self.destructive = destructive
        self.perform = perform
    }

    var id: String { title }
}

/// HoldCell is a tappable cell that a hold lifts with its menu, as a list cell does in UIKit: flat on the page at rest; at
/// touch-down a raised bone card fades in under the finger (0.12 s), and if the finger holds, the system lifts the live cell
/// on a bone platter with the same 16 pt continuous corners, so the card under the finger is the card that rises (no white
/// slab appearing around the content, no copy swapped in). The system owns the dip, lift, haptic, dimmed page, menu and
/// dismiss; the card fades out once the cell is set back, or 0.25 s after a tap, a cancel or a scroll. Chosen on the phone from
/// HoldLab's variants (V7, Ankur, 2026-12-03). UIKit because SwiftUI's `.contextMenu` cannot set the preview's platter or
/// show a touch-down state that is not captured inside the lift. The cell is hosted, so SwiftUI's environment is passed in.
/// A capsule (the status pill) passes half its height as `corner`, so the card and the platter are its shape.
struct HoldCell<Content: View>: UIViewRepresentable {
    /// What a tap does.
    let action: () -> Void
    /// The menu's title, over its sections; nil for none.
    var title: String?
    /// The card's and the platter's corner radius.
    var corner: CGFloat = Radius.card
    /// Takes its content's width, up to the width offered, instead of the whole width (a shut status pill).
    var hugs = false
    /// The menu's sections, divided by separators; empty sections are left out.
    let menu: [[HoldItem]]
    @ViewBuilder let content: Content

    func makeUIView(context: Context) -> HoldCellView {
        HoldCellView(root: root(context))
    }

    func updateUIView(_ view: HoldCellView, context: Context) {
        view.host.rootView = root(context)
        view.menu = menu.filter { !$0.isEmpty }
        view.title = title
        view.corner = corner
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HoldCellView, context: Context) -> CGSize? {
        let fit = uiView.host.sizeThatFits(in: CGSize(width: proposal.width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        return CGSize(width: hugs ? min(fit.width, proposal.width ?? fit.width) : proposal.width ?? fit.width, height: fit.height)
    }

    private func root(_ context: Context) -> AnyView {
        let items = menu.flatMap { $0 }.filter { $0.perform != nil }
        return AnyView(
            Button(action: action) { content.contentShape(.rect(cornerRadius: corner, style: .continuous)) }
                .buttonStyle(Unpressed())
                .accessibilityActions {
                    ForEach(items) { item in
                        Button(role: item.destructive ? .destructive : nil) { item.perform?() } label: {
                            if let symbol = item.symbol { Label(item.title, systemImage: symbol) } else { Text(item.title) }
                        }
                    }
                }
                .environment(\.self, context.environment)
        )
    }
}

/// No press visual of SwiftUI's: the card under the finger is HoldCellView's.
private struct Unpressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// HoldCellView carries HoldCell's hosted content, the card that fades in under the finger, and the context-menu interaction
/// whose highlight and dismissal previews are this view on the card's platter.
final class HoldCellView: UIView, UIContextMenuInteractionDelegate, UIGestureRecognizerDelegate {
    let host: UIHostingController<AnyView>
    /// The menu's sections, already without empty ones.
    var menu: [[HoldItem]] = []
    /// The menu's title.
    var title: String?
    /// The card's and the platter's corner radius.
    var corner: CGFloat = Radius.card {
        didSet { card.layer.cornerRadius = corner }
    }
    private let card = UIView()
    /// True from the lift until the menu has closed, so the end of the touch leaves the card up under the lifted cell.
    private var lifted = false

    init(root: AnyView) {
        host = UIHostingController(rootView: root)
        super.init(frame: .zero)
        backgroundColor = .clear
        card.backgroundColor = .boneRaised
        card.layer.cornerRadius = Radius.card
        card.layer.cornerCurve = .continuous
        card.alpha = 0
        card.isUserInteractionEnabled = false
        addSubview(card)
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        addSubview(host.view)
        addInteraction(UIContextMenuInteraction(delegate: self))
        let touch = UILongPressGestureRecognizer(target: self, action: #selector(touched(_:)))
        touch.minimumPressDuration = 0.06
        touch.allowableMovement = 8
        touch.cancelsTouchesInView = false
        touch.delaysTouchesBegan = false
        touch.delegate = self
        addGestureRecognizer(touch)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("HoldCellView is made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = bounds
        card.frame = bounds
    }

    @objc private func touched(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began: UIView.animate(withDuration: 0.12) { self.card.alpha = 1 }
        case .ended, .cancelled, .failed: if !lifted { settle() }
        default: break
        }
    }

    private func settle() { UIView.animate(withDuration: 0.25) { self.card.alpha = 0 } }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        guard !menu.isEmpty else { return nil }
        let sections = menu, title = title ?? ""
        return UIContextMenuConfiguration(identifier: "hold" as NSString, previewProvider: nil) { _ in
            UIMenu(title: title, children: sections.map { section in
                UIMenu(options: .displayInline, children: section.map { item in
                    let attributes: UIMenuElement.Attributes = item.perform == nil ? .disabled : item.destructive ? .destructive : []
                    return UIAction(title: item.title, image: item.symbol.flatMap { UIImage(systemName: $0) }, attributes: attributes) { _ in item.perform?() }
                })
            })
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        lifted = true
        card.alpha = 1
        return preview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        preview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        lifted = false
        if let animator { animator.addCompletion { self.settle() } } else { card.alpha = 0 }
    }

    private func preview() -> UITargetedPreview {
        let parameters = UIPreviewParameters()
        parameters.visiblePath = UIBezierPath(roundedRect: bounds, cornerRadius: corner)
        parameters.backgroundColor = .boneRaised
        return UITargetedPreview(view: self, parameters: parameters)
    }
}
