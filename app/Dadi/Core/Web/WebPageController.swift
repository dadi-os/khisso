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
final class WebPageController: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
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

    /// The localStorage the pages reported when they were hidden or left, by origin.
    @ObservationIgnored private(set) var storage: [String: [String: String]] = [:]
    @ObservationIgnored private let startURL: URL
    @ObservationIgnored private let signIn: WebSignIn?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    /// A page in the data store of workspace `space`, which `start()` loads at `start` once `signIn` (the space's saved sign-ins,
    /// when there are any) is in place.
    init(space: String, start: URL, signIn: WebSignIn? = nil) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: WebProfile.identifier(for: space))
        startURL = start
        self.signIn = signIn
        let scripts = configuration.userContentController
        if let restore = signIn?.restoreScript { scripts.addUserScript(WKUserScript(source: restore, injectionTime: .atDocumentStart, forMainFrameOnly: true)) }
        scripts.addUserScript(WKUserScript(source: WebFill.focusScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        scripts.addUserScript(WKUserScript(source: WebSignIn.captureScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        state = WebPageState(url: start, title: "", canGoBack: false, canGoForward: false, loading: true)
        super.init()
        scripts.add(WeakScriptHandler(self), name: "dadiStorage")
        scripts.add(WeakScriptHandler(self), name: "dadiField")
        view.navigationDelegate = self
        observations = [
            view.observe(\.url) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.url = view.url } } },
            view.observe(\.title) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.title = view.title ?? "" } } },
            view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoBack = view.canGoBack } } },
            view.observe(\.canGoForward) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoForward = view.canGoForward } } },
            view.observe(\.isLoading) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.loading = view.isLoading } } },
            view.observe(\.estimatedProgress) { [weak self] view, _ in MainActor.assumeIsolated { self?.progress = view.estimatedProgress } },
        ]
    }

    /// Puts the saved cookies the data store lacks in, then loads the page; the store's own cookies are never overwritten.
    func start() async {
        if let signIn, !signIn.cookies.isEmpty {
            let cookies = view.configuration.websiteDataStore.httpCookieStore
            let held = Set(await cookies.allCookies().map { "\($0.domain)\t\($0.path)\t\($0.name)" })
            for saved in signIn.cookies where !held.contains("\(saved.domain)\t\(saved.path)\t\(saved.name)") {
                if let cookie = saved.httpCookie { await cookies.setCookie(cookie) }
            }
        }
        load(startURL)
    }

    /// Puts `values` into the page's focused field (a login's pair into the password field and the username field before it).
    /// Nothing is submitted.
    func fill(_ values: WebFillValues) async throws {
        let arguments: [String: Any] = ["kind": values.kind.rawValue, "username": values.username ?? NSNull(), "password": values.password ?? NSNull(), "code": values.code ?? NSNull()]
        _ = try await view.callAsyncJavaScript(WebFill.fillBody, arguments: arguments, in: nil, contentWorld: .page)
    }

    /// What this space holds now: its cookies and the localStorage the pages reported.
    func signInState() async -> WebSignIn {
        let cookies = await view.configuration.websiteDataStore.httpCookieStore.allCookies()
        return WebSignIn(cookies: cookies.map(WebSavedCookie.init), localStorage: storage)
    }

    /// A page reported its localStorage (one origin past the cap is left out) or which field has focus.
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "dadiField" {
            let kind = ((message.body as? [String: Any])?["kind"] as? String).flatMap(WebField.Kind.init(rawValue:))
            field = kind.flatMap { kind in message.frameInfo.securityOrigin.host.isEmpty ? nil : WebField(kind: kind, host: message.frameInfo.securityOrigin.host.lowercased()) }
            return
        }
        guard let body = message.body as? [String: Any], let origin = body["origin"] as? String, let items = body["items"] as? [String: String] else { return }
        let size = items.reduce(0) { $0 + $1.key.utf8.count + $1.value.utf8.count }
        if size <= WebSignIn.originCap { storage[origin] = items }
    }

    private func update(_ change: (inout WebPageState) -> Void) {
        var next = state
        change(&next)
        guard next != state else { return }
        state = next
        onChange?(next)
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
