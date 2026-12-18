import Foundation
import Observation
import WebKit

/// What a page reports about itself as Nas records it for a pointer.
struct WebPageState: Sendable, Equatable {
    var url: URL?
    var title: String
    var canGoBack: Bool
    var canGoForward: Bool
    var loading: Bool
}

/// One page in a WebKit view, in its space's data store: its address, title, progress and failure as the screen draws them,
/// and the moves (load, reload, stop, back, forward). `onChange` hears each change to the state Nas records.
@MainActor
@Observable
final class WebPageController: NSObject, WKNavigationDelegate {
    /// The page's view.
    @ObservationIgnored let view: WKWebView

    private(set) var state: WebPageState
    /// How far the page has loaded, 0 to 1.
    private(set) var progress = 0.0
    /// Why the page did not load, in words; nil while it loads or has loaded.
    private(set) var failure: String?
    /// Hears the state after each change.
    @ObservationIgnored var onChange: ((WebPageState) -> Void)?

    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    /// A page in the data store of workspace `space`, loading `start`.
    init(space: String, start: URL) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: WebProfile.identifier(for: space))
        view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        state = WebPageState(url: start, title: "", canGoBack: false, canGoForward: false, loading: true)
        super.init()
        view.navigationDelegate = self
        observations = [
            view.observe(\.url) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.url = view.url } } },
            view.observe(\.title) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.title = view.title ?? "" } } },
            view.observe(\.canGoBack) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoBack = view.canGoBack } } },
            view.observe(\.canGoForward) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.canGoForward = view.canGoForward } } },
            view.observe(\.isLoading) { [weak self] view, _ in MainActor.assumeIsolated { self?.update { $0.loading = view.isLoading } } },
            view.observe(\.estimatedProgress) { [weak self] view, _ in MainActor.assumeIsolated { self?.progress = view.estimatedProgress } },
        ]
        load(start)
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

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failure = Self.failureWords(error, host: webView.url?.host())
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let failed = (error as NSError).userInfo[NSURLErrorFailingURLErrorKey] as? URL
        failure = Self.failureWords(error, host: failed?.host() ?? webView.url?.host())
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        failure = nil
    }
}
