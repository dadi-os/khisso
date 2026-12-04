import SwiftUI
import Testing
import UIKit
@testable import Khisso

/// The card a hold lifts is the shape the row has at rest: a HoldCell fills its list row or its card's full width, never a
/// smaller card inside it. Laid out in a window and measured, for the two ways rows are drawn (a list row, as Chaavi, Files
/// and the plan sheet draw them, and a flush PopoverCard, as System's devices and errors do).
@MainActor @Suite struct HoldShapeTests {
    private static let width: CGFloat = 390

    /// Lays `view` out in a phone-wide window and returns its root view, settled.
    private func laidOut(_ view: some View) -> UIView {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: Self.width, height: 844))
        let host = UIHostingController(rootView: view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        for _ in 0..<3 {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: .now.addingTimeInterval(0.05))
        }
        return host.view
    }

    private func holds(in view: UIView) -> [HoldCellView] {
        (view as? HoldCellView).map { [$0] } ?? view.subviews.flatMap(holds)
    }

    private func row(_ text: String) -> some View {
        Text(text).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x3).padding(.horizontal, Spacing.x4)
    }

    @Test func aListRowsHoldIsTheWholeRow() throws {
        let root = laidOut(
            List {
                Section {
                    ForEach(["Bank", "Mail", "Router"], id: \.self) { name in
                        HoldCell(action: {}, corner: Radius.control, menu: [[HoldItem(title: "Copy") {}]]) { row(name) }
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.defaultMinListRowHeight, 0)
        )
        let cells = holds(in: root)
        #expect(cells.count == 3)
        for cell in cells {
            let rowView = try #require(sequence(first: cell as UIView, next: \.superview).first { $0 is UICollectionViewCell } as? UICollectionViewCell)
            let frame = cell.convert(cell.bounds, to: rowView.contentView)
            #expect(abs(frame.minX) < 0.5 && abs(frame.width - rowView.contentView.bounds.width) < 0.5, "the held card is \(frame), the row \(rowView.contentView.bounds)")
            #expect(abs(frame.height - rowView.contentView.bounds.height) < 0.5)
        }
    }

    @Test func aFlushCardsHoldIsTheCardsFullWidthWithItsCorners() throws {
        let card: CGFloat = 358
        let root = laidOut(
            PopoverCard(flush: true) {
                HoldCell(corner: Radius.control, menu: [[HoldItem(title: "Copy name") {}]]) { row("Desk Mac") }
            }
            .frame(width: card)
        )
        let cell = try #require(holds(in: root).first)
        #expect(abs(cell.bounds.width - card) < 0.5)
        #expect(cell.corner == Radius.control)
    }

    /// The check above would catch the old shape: a padded card makes the held card 32 pt narrower than the card.
    @Test func aPaddedCardsHoldIsNarrowerSoTheCheckBites() throws {
        let card: CGFloat = 358
        let root = laidOut(
            PopoverCard {
                HoldCell(menu: [[HoldItem(title: "Copy name") {}]]) { Text("Desk Mac").frame(maxWidth: .infinity, alignment: .leading) }
            }
            .frame(width: card)
        )
        let cell = try #require(holds(in: root).first)
        #expect(abs(cell.bounds.width - (card - 2 * Spacing.x4)) < 0.5)
    }

    @Test func thePressedStateHoldsTheCardUp() throws {
        let root = laidOut(
            HoldCell(menu: [[HoldItem(title: "Copy") {}]]) { row("Held") }.environment(\.holdCardShown, true)
        )
        let cell = try #require(holds(in: root).first)
        #expect(cell.pressed)
    }
}

/// An empty section is not drawn at all; one with rows draws its header and rows.
@MainActor @Suite struct ListedSectionTests {
    private struct Row: Identifiable { let id: Int }

    private func height(_ items: [Row]) -> CGFloat {
        let host = UIHostingController(rootView: ListedSection(title: "Errors", items: items, summary: "\(items.count)") { rows in
            ForEach(rows) { Text("Row \($0.id)") }
        })
        return host.sizeThatFits(in: CGSize(width: 390, height: 1000)).height
    }

    @Test func anEmptySectionDrawsNothing() {
        #expect(height([]) == 0)
    }

    @Test func aSectionWithRowsDrawsThem() {
        #expect(height([Row(id: 1), Row(id: 2)]) > 40)
    }
}

/// Every outcome goes to the one notice stream, folded by key, and the Agents page says the failures inline.
@MainActor @Suite struct NoticeTests {
    @Test func aRepeatFoldsIntoOneAndTheNewestComesFirst() {
        let notices = Notices()
        notices.post(Notice(key: "a", title: "First"))
        notices.post(Notice(key: "b", title: "Second"))
        notices.post(Notice(key: "a", title: "Again", failure: true))
        #expect(notices.recent.map(\.title) == ["Again", "Second"])
    }

    @Test func onlyTheNewestAreKept() {
        let notices = Notices()
        for index in 0..<(Notices.kept + 5) { notices.post(Notice(key: "\(index)", title: "\(index)")) }
        #expect(notices.recent.count == Notices.kept)
        #expect(notices.recent.first?.key == "\(Notices.kept + 4)")
    }

    @Test func aStopThatFailedOrLeftHelpersRunningIsAFailureLine() throws {
        let failed = try #require(HomeProblems.stop(StopNotice(agentId: "a", result: nil, error: "Hath is down"), name: "finance"))
        #expect(failed.failure && failed.title == "Could not stop finance" && failed.detail == "Hath is down")
        #expect(HomeProblems.stop(StopNotice(agentId: "a", result: nil, error: nil), name: "finance") == nil)
    }
}
