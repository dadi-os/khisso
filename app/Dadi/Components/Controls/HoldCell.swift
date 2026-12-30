import SwiftUI
import UIKit

/// HoldItem is one line of a hold menu: an action, drawn by UIKit in the context menu and offered to VoiceOver as one of the
/// cell's actions; or a submenu of such lines (a light's Brightness), which VoiceOver offers as "Brightness, 75%" and so on.
@MainActor struct HoldItem: @MainActor Identifiable {
    let title: String
    var symbol: String?
    /// Drawn in red and placed as the menu asks (Stop).
    var destructive = false
    /// Drawn with a checkmark: the state the line sets is the current one (a tag the light carries).
    var checked = false
    /// Runs the action once the menu has closed; nil for a submenu.
    let perform: (() -> Void)?
    /// A submenu's lines; empty for an action.
    var children: [HoldItem] = []

    init(title: String, symbol: String? = nil, destructive: Bool = false, checked: Bool = false, perform: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.destructive = destructive
        self.checked = checked
        self.perform = perform
    }

    /// A submenu of `children`.
    init(title: String, symbol: String? = nil, children: [HoldItem]) {
        self.title = title
        self.symbol = symbol
        self.perform = nil
        self.children = children
    }

    var id: String { title }

    /// Every action under `sections` as VoiceOver offers it: a submenu's lines named "<submenu>, <line>".
    static func actions(_ sections: [[HoldItem]]) -> [HoldItem] {
        sections.flatMap { $0 }.flatMap { item -> [HoldItem] in
            guard item.perform == nil else { return [item] }
            return item.children.compactMap { child in
                child.perform.map { HoldItem(title: "\(item.title), \(child.title)", symbol: child.symbol, destructive: child.destructive, checked: child.checked, perform: $0) }
            }
        }
    }

    /// The UIKit element this line draws as.
    func element() -> UIMenuElement {
        guard let perform else {
            return UIMenu(title: title, image: symbol.flatMap { UIImage(systemName: $0) }, children: children.map { $0.element() })
        }
        return UIAction(title: title, image: symbol.flatMap { UIImage(systemName: $0) }, attributes: destructive ? .destructive : [], state: checked ? .on : .off) { _ in perform() }
    }
}

/// HoldCell is a tappable cell that a hold lifts with its menu, as a list cell does in UIKit: flat on the page at rest; at
/// touch-down a raised bone card fades in under the finger (0.12 s), and if the finger holds, the system lifts the live cell
/// on a bone platter with the same 16 pt continuous corners, so the card under the finger is the card that rises (no white
/// slab appearing around the content, no copy swapped in). The system owns the dip, lift, haptic, dimmed page, menu and
/// dismiss; the card fades out once the cell is set back, or 0.25 s after a tap, a cancel or a scroll. Chosen on the phone from
/// HoldLab's variants (V7, the owner, 2026-12-03). UIKit because SwiftUI's `.contextMenu` cannot set the preview's platter or
/// show a touch-down state that is not captured inside the lift. The cell is hosted, so SwiftUI's environment is passed in.
/// A capsule passes half its height as `corner`, so the card and the platter are its shape. Every hold menu in the app is a
/// HoldCell; a cell with nothing to do on a tap (a message, a service tile) passes no `action`.
struct HoldCell<Content: View>: UIViewRepresentable {
    /// What a tap does; nil when a tap does nothing (the content's own buttons still work).
    var action: (() -> Void)?
    /// The menu's title, over its sections; nil for none.
    var title: String?
    /// The card's and the platter's corner radius.
    var corner: CGFloat = Radius.card
    /// Takes its content's width, up to the width offered, instead of the whole width (a shut status pill).
    var hugs = false
    /// The menu's sections, divided by separators; empty sections are left out.
    let menu: [[HoldItem]]
    /// The menu of a spot inside the cell (a link in a message), by the spot's key; a hold on the spot lifts the spot
    /// alone with this menu in place of the cell's. Nil, or no sections, leaves the cell's own.
    var spotMenu: (@MainActor (String) -> [[HoldItem]])?
    /// Lets the cell be moved once held (``HoldDrag``); nil keeps it in place.
    var drag: HoldDrag?
    @ViewBuilder let content: Content

    func makeUIView(context: Context) -> HoldCellView {
        HoldCellView(root: AnyView(EmptyView()))
    }

    func updateUIView(_ view: HoldCellView, context: Context) {
        view.host.rootView = root(context, view)
        view.menu = menu.filter { !$0.isEmpty }
        view.spotMenu = spotMenu
        view.mover.drag = drag
        view.mover.place(in: view)
        view.answers = action != nil || !view.menu.isEmpty
        view.pressed = context.environment.holdCardShown
        view.title = title
        view.corner = corner
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HoldCellView, context: Context) -> CGSize? {
        let fit = uiView.host.sizeThatFits(in: CGSize(width: proposal.width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        return CGSize(width: hugs ? min(fit.width, proposal.width ?? fit.width) : proposal.width ?? fit.width, height: fit.height)
    }

    private func root(_ context: Context, _ view: HoldCellView) -> AnyView {
        let items = HoldItem.actions(menu)
        return AnyView(
            tappable
                .coordinateSpace(.named(HoldSpot.space))
                .onPreferenceChange(HoldSpot.Key.self) { [weak view] spots in view?.spots = spots }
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

    @ViewBuilder private var tappable: some View {
        if let action {
            Button(action: action) { content.contentShape(.rect(cornerRadius: corner, style: .continuous)) }
                .buttonStyle(Unpressed())
        } else {
            content.contentShape(.rect(cornerRadius: corner, style: .continuous))
        }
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
    /// The spots inside the cell that have a menu of their own.
    var spots: [HoldSpot] = []
    /// Gives a spot's menu by its key.
    var spotMenu: (@MainActor (String) -> [[HoldItem]])?
    /// What moves the cell after a hold.
    let mover = HoldMover()
    /// The rectangles of the spot the open menu is about; empty when the menu is the cell's.
    private var lifted: [CGRect] = []
    /// A tap or a hold does something, so the card rises under the finger; a cell with neither stays flat.
    var answers = true
    /// Holds the touch-down card up at rest (the harness's pressed-state shots).
    var pressed = false {
        didSet { if pressed { card.alpha = 1 } }
    }
    /// The card's and the platter's corner radius.
    var corner: CGFloat = Radius.card {
        didSet { card.layer.cornerRadius = corner }
    }
    private let card = UIView()
    /// True from the lift until the menu has closed, so the end of the touch leaves the card up under the lifted cell.
    private var isLifted = false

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
        mover.touches.cancelsTouchesInView = false
        mover.touches.delaysTouchesEnded = false
        mover.touches.delegate = self
        addGestureRecognizer(mover.touches)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("HoldCellView is made in code") }

    override func layoutSubviews() {
        super.layoutSubviews()
        host.view.frame = bounds
        card.frame = bounds
    }

    @objc private func touched(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began: if answers { UIView.animate(withDuration: 0.12) { self.card.alpha = 1 } }
        case .ended, .cancelled, .failed: if !isLifted { settle() }
        default: break
        }
    }

    private func settle() { if !pressed { UIView.animate(withDuration: 0.25) { self.card.alpha = 0 } } }

    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// The card does not rise under a finger that is on a slider (a group's brightness) or on a HoldCell inside this one, whose
    /// own card answers it.
    func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let current = view, current !== self {
            if current is UISlider || current is HoldCellView { return false }
            view = current.superview
        }
        return true
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        let hit = spots.first { $0.rect.insetBy(dx: -6, dy: -6).contains(location) }
        let own = hit.flatMap { spotMenu?($0.key) }?.filter { !$0.isEmpty } ?? []
        lifted = own.isEmpty ? [] : spots.filter { $0.key == hit?.key }.map(\.rect)
        let sections = own.isEmpty ? menu : own, title = own.isEmpty ? title ?? "" : ""
        guard !sections.isEmpty else { return nil }
        return UIContextMenuConfiguration(identifier: "hold" as NSString, previewProvider: nil) { _ in
            UIMenu(title: title, children: sections.map { section in
                UIMenu(options: .displayInline, children: section.map { $0.element() })
            })
        }
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, highlightPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        isLifted = true
        card.alpha = lifted.isEmpty ? 1 : 0
        return preview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration, dismissalPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
        preview()
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
        isLifted = false
        if let animator { animator.addCompletion { self.settle() } } else { card.alpha = 0 }
    }

    private func preview() -> UITargetedPreview {
        let parameters = UIPreviewParameters()
        let path = UIBezierPath()
        for rect in lifted { path.append(UIBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -2), cornerRadius: Radius.chip)) }
        parameters.visiblePath = lifted.isEmpty ? UIBezierPath(roundedRect: bounds, cornerRadius: corner) : path
        parameters.backgroundColor = .boneRaised
        return UITargetedPreview(view: self, parameters: parameters)
    }
}

/// HoldSpot is a place inside a HoldCell that has a menu of its own: a link in a message's text. What draws the place
/// says where it is, in the cell's coordinate space, through the preference `Key`; the cell asks its `spotMenu` for
/// the key's menu when a hold lands there.
struct HoldSpot: Equatable {
    /// The coordinate space of the cell's content, which `rect` is in.
    static let space = "hold-cell"

    /// What the spot is, as its menu's maker reads it (a link's address).
    let key: String
    let rect: CGRect

    /// The spots under a view, gathered for the HoldCell above them.
    struct Key: PreferenceKey {
        static let defaultValue: [HoldSpot] = []
        static func reduce(value: inout [HoldSpot], nextValue: () -> [HoldSpot]) { value += nextValue() }
    }
}

extension EnvironmentValues {
    /// Shows every HoldCell's touch-down card at rest, so a harness shot shows the pressed shape of each cell on a page.
    @Entry var holdCardShown = false
}

extension HoldItem {
    /// A Share line: the system share sheet for `items`, over whatever the window shows once the menu has closed.
    static func share(_ items: [Any]) -> HoldItem {
        HoldItem(title: "Share", symbol: "square.and.arrow.up") { present(sharing: items) }
    }

    /// Shows the system share sheet for `items` over whatever the window shows.
    static func present(sharing items: [Any]) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view
        top.present(sheet, animated: true)
    }
}
