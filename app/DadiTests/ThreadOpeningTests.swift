import Foundation
import SwiftUI
import UIKit
import Testing
@testable import Khisso

@Suite struct ThreadOpeningTests {
    /// Answers `GET /threads` with one unread thread and refuses every write, as read-only live mode does.
    private final class ReadOnlyHath: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let refused = request.httpMethod != "GET"
            let body = refused
                ? #"{"error":{"type":"read_only_live_mode","message":"Read-only live mode."}}"#
                : #"{"threads":[{"agent_id":"a","agent_name":"A","last_message":"hi","last_at":"2026-11-28T10:00:00Z","from_user":false,"unread":1,"read_seq":null}]}"#
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: refused ? 403 : 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    @MainActor
    @Test func refusedReadMarkLeavesTheAgentsIntact() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReadOnlyHath.self]
        let hath = HathClient(session: URLSession(configuration: configuration))
        let store = ThreadsStore(hath: hath)
        await store.load()
        await store.markRead(agentId: "a", through: 5)
        #expect(store.error == nil)
        #expect(store.sideProblem?.contains("Couldn't mark a read") == true)
        #expect(store.threads.count == 1)
    }

    @Test func threadOpensAtItsNewestMessageWithoutAnInitialScrollPosition() throws {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: app.appending(path: "Dadi/Features/Thread/ThreadView.swift"), encoding: .utf8)
        #expect(!source.contains("ScrollPosition(edge:"), "a scroll position set to the bottom before first layout blanks a preloaded thread")
        #expect(source.contains(".defaultScrollAnchor(.bottom)"))
    }
}

/// A thread that rested at its end comes to rest there again after the end moves under it, also when the end is still
/// moving as the list stops: the keyboard falling after the finger lifts, a row still easing shut as its hold ends.
@MainActor
@Suite struct ThreadScrollerTests {
    /// A scroll view whose finger a test moves.
    private final class Driven: UIScrollView {
        var held = false
        override var isTracking: Bool { held }
    }

    /// A thread 2000 pt tall in an 800 pt screen, resting at its end above a bottom inset of `inset`, and what drives it.
    private func thread(inset: CGFloat) -> (Driven, ThreadScroller) {
        let view = Driven(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        view.contentInsetAdjustmentBehavior = .never
        view.contentSize = CGSize(width: 400, height: 2000)
        view.contentInset.bottom = inset
        view.contentOffset.y = 2000 - 800 + inset
        let scroller = ThreadScroller()
        scroller.drive(view)
        return (view, scroller)
    }

    private func geometry(_ view: UIScrollView) -> ScrollGeometry {
        ScrollGeometry(contentOffset: view.contentOffset, contentSize: view.contentSize, contentInsets: EdgeInsets(top: 0, leading: 0, bottom: view.contentInset.bottom, trailing: 0), containerSize: view.bounds.size)
    }

    /// Moves the bottom inset to `inset` and tells the scroller, as the scroll view's geometry does.
    private func inset(_ view: Driven, _ scroller: ThreadScroller, to inset: CGFloat) {
        let old = geometry(view)
        view.contentInset.bottom = inset
        scroller.keepEnd(from: old, to: geometry(view))
    }

    private func short(_ view: UIScrollView) -> CGFloat { view.contentSize.height + view.contentInset.bottom - view.bounds.height - view.contentOffset.y }

    @Test func aKeyboardDraggedAwayLeavesTheListAtItsEnd() async throws {
        let (view, scroller) = thread(inset: 500)
        view.held = true
        view.contentOffset.y -= 457
        inset(view, scroller, to: 255)
        view.held = false
        scroller.settled(animated: false)
        #expect(short(view) == 212, "out of reach while the keyboard is still falling: left where it is")
        inset(view, scroller, to: 223)
        inset(view, scroller, to: 83)
        #expect(short(view) == 40)
        try await Task.sleep(for: .seconds(ThreadScroller.stillFor + 0.2))
        #expect(short(view) == 0, "within reach once the keyboard is down: carried to the end")
    }

    @Test func aListScrolledFarStaysWhereItIs() async throws {
        let (view, scroller) = thread(inset: 500)
        view.held = true
        view.contentOffset.y -= 700
        inset(view, scroller, to: 255)
        view.held = false
        scroller.settled(animated: false)
        inset(view, scroller, to: 83)
        try await Task.sleep(for: .seconds(ThreadScroller.stillFor + 0.2))
        #expect(short(view) == 283)
    }

    @Test func aRowShutNearTheEndLeavesTheListAtItsEnd() async throws {
        let (view, scroller) = thread(inset: 139)
        scroller.hold(for: 0.05)
        let old = geometry(view)
        view.contentOffset.y -= 14
        scroller.keepEnd(from: old, to: geometry(view))
        #expect(short(view) == 14, "held while the row eases")
        try await Task.sleep(for: .seconds(0.05 + ThreadScroller.stillFor + 0.6))
        #expect(short(view) == 0)
    }
}
