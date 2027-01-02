import Foundation
import Observation
import WebKit

/// What a page reports about itself as Nas records it for a pointer.
struct WebPageState: Sendable, Equatable {
    var url: URL?
    var title: String
    /// Whether the page has a page behind it.
    var canGoBack: Bool
    /// Whether the page has a page ahead of it.
    var canGoForward: Bool
    /// Whether a load is in flight.
    var loading: Bool
}

/// One page in a WebKit view, in its space's data store: its address, title, progress and failure as the screen draws them,
/// and the moves (load, reload, stop, back, forward). `onChange` hears each change to the state Nas records.
@MainActor
@Observable
final class WebPageController: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    /// The page's view.
    @ObservationIgnored let view: WKWebView

    private(set) var state: WebPageState
    /// How far the page has loaded, 0 to 1.
    private(set) var progress = 0.0
    /// The field Chaavi can fill that has focus; nil while none does.
    private(set) var field: WebField?
    /// Why the page did not load, in words; nil while it loads or has loaded.
    private(set) var failure: String?
    /// Hears the state after each change.
    @ObservationIgnored var onChange: ((WebPageState) -> Void)?
    /// Whether the page has actually committed in this web view: false until the first commit, and again once the web content
    /// process ends or the page is unloaded. The only truth behind a tab reading as loaded.
    private(set) var committed = false
    /// Hears that iOS ended the web content process, which leaves the view blank.
    @ObservationIgnored var onTerminate: (() -> Void)?
    /// Hears a link that asks for a new window (target=_blank, or window.open from a tap); the page does not open it itself.
    @ObservationIgnored var onNewWindow: ((URL) -> Void)?

    /// The workspace whose data store the page lives in.
    @ObservationIgnored let space: String
    /// The address `start()` loads: where the tab was left.
    @ObservationIgnored let startURL: URL
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    /// A page in the data store of workspace `space`, which keeps its cookies and local data on this phone; `start()` loads it at `start`.
    init(space: String, start: URL) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: WebProfile.identifier(for: space))
        self.space = space
        startURL = start
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let scripts = configuration.userContentController
        scripts.addUserScript(WKUserScript(source: WebFill.focusScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        state = WebPageState(url: start, title: "", canGoBack: false, canGoForward: false, loading: true)
        super.init()
        scripts.add(WeakScriptHandler(self), name: "dadiField")
        view.navigationDelegate = self
        view.uiDelegate = self
        observations = [
            view.observe(\.url) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.url = view.url } } },
            view.observe(\.title) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.title = view.title ?? "" } } },
            view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoBack = view.canGoBack } } },
            view.observe(\.canGoForward) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoForward = view.canGoForward } } },
            view.observe(\.isLoading) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.loading = view.isLoading } } },
            view.observe(\.estimatedProgress) { [weak self] view, _ in MainActor.assumeIsolated { self?.progress = view.estimatedProgress } },
        ]
    }

    /// Loads the page.
    func start() {
        load(startURL)
    }

    /// Puts `values` into the page's focused field (a login's pair into the password field and the username field before it).
    /// Nothing is submitted.
    func fill(_ values: WebFillValues) async throws {
        let arguments: [String: Any] = ["kind": values.kind.rawValue, "username": values.username ?? NSNull(), "password": values.password ?? NSNull(), "code": values.code ?? NSNull()]
        _ = try await view.callAsyncJavaScript(WebFill.fillBody, arguments: arguments, in: nil, contentWorld: .page)
    }

    /// A page reported which field has focus.
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let kind = ((message.body as? [String: Any])?["kind"] as? String).flatMap(WebField.Kind.init(rawValue:))
        field = kind.flatMap { kind in message.frameInfo.securityOrigin.host.isEmpty ? nil : WebField(kind: kind, host: message.frameInfo.securityOrigin.host.lowercased()) }
    }

    private func update(_ change: (inout WebPageState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        state = next
        onChange?(next)
    }

    /// A link asked for a new window: a page may open one only from a tap (the view refuses scripted windows without one), and it
    /// opens as a new tab of the workspace, so the view itself is never made.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") { onNewWindow?(url) }
        return nil
    }

    /// Stops the page and lets go of its hooks, before the page is dropped.
    func unload() {
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
        observations.removeAll()
        view.configuration.userContentController.removeAllScriptMessageHandlers()
        view.configuration.userContentController.removeAllUserScripts()
        onNewWindow = nil
        onChange = nil
        onTerminate = nil
        committed = false
    }

    /// iOS ended the web content process: the view is blank, so the page is no longer loaded.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        committed = false
        onTerminate?()
    }

    /// Loads `url`.
    func load(_ url: URL) {
        failure = nil
        view.load(URLRequest(url: url))
    }

    /// Loads the page again.
    func reload() {
        failure = nil
        view.reload()
    }

    /// Stops the load in flight.
    func stop() { view.stopLoading() }

    /// Goes back one page.
    func goBack() { view.goBack() }

    /// Goes forward one page.
    func goForward() { view.goForward() }

    /// The words for a load that failed: an address on dadi needs the device VPN, which only that build has.
    nonisolated static func failureWords(_ error: Error, host: String?) -> String? {
        let code = (error as NSError).code
        if (error as NSError).domain == NSURLErrorDomain && code == NSURLErrorCancelled { return nil }
        if host?.hasSuffix(".dadi") == true { return "This address needs the dadi VPN, which this build does not have." }
        return error.localizedDescription
    }

    /// A load that began failed: the page says why.
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failure = Self.failureWords(error, host: webView.url?.host())
    }

    /// A load failed before the page arrived (no connection, no such host): the page says why.
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let failed = (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL
        failure = Self.failureWords(error, host: failed?.host() ?? webView.url?.host())
    }

    /// The page began to arrive, so an earlier failure no longer stands.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        failure = nil
        committed = true
    }
}

/// Holds a script handler weakly, as WebKit retains the one it is given.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?

    init(_ target: any WKScriptMessageHandler) { self.target = target }

    /// Passes the message on to the page controller, if it is still there.
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
