import SwiftUI
import UIKit

/// What a swipe on the viewer's bar means: left or right moves along the workspace's tabs, down returns to the list. Reading
/// it is separate from drawing it so the choice of axis and distance is tested.
enum WebBarSwipe: Equatable {
    case next, previous, list

    /// The least distance, in points, a drag travels to count as a swipe.
    static let reach: CGFloat = 40

    /// The swipe a drag of `translation` makes; nil while it is too short, or an upward drag.
    static func read(_ translation: CGSize) -> WebBarSwipe? {
        let across = abs(translation.width), down = translation.height
        if abs(down) > across { return down >= reach ? .list : nil }
        guard across >= reach else { return nil }
        return translation.width < 0 ? .next : .previous
    }
}

/// A tab's page in the popover: the page above one bottom bar (the tabs button with the workspace's count, the address pill,
/// the menu), laid out inside the safe area so the bar never covers it and rising with the keyboard. A pointer that is not lit
/// shows its title and a Load page button, since a pointer loads only when tapped. An agent's tab is the live stream.
struct WebTabViewer: View {
    let store: WebStore
    let area: WebArea
    let tab: WebTab
    /// Moves to another tab of the strip without loading it.
    let show: (WebTab) -> Void
    /// Returns to the list of tabs.
    let list: () -> Void

    @State private var editing = false
    @State private var address = ""
    @State private var choosing: [ChaaviItem] = []
    @State private var fillProblem: String?
    @FocusState private var focused: Bool

    private var page: WebPageController? { store.pages[tab.id] }
    private var current: WebTab { store.current(tab) }

    var body: some View {
        content
            .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
            .padding(.horizontal, Spacing.x2)
            .padding(.top, Spacing.x6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: Spacing.x2) { chrome }
            .confirmationDialog("Fill with", isPresented: Binding { !choosing.isEmpty } set: { if !$0 { choosing = [] } }, titleVisibility: .visible) {
                ForEach(choosing) { item in
                    Button([item.name, item.login?.username].compactMap { $0 }.joined(separator: ", ")) { fill(item) }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if tab.place == .box {
            WebAgentTab(store: store, tabId: tab.id).id(tab.id)
        } else if let page {
            WebPageView(controller: page).id(tab.id).overlay { failure(page) }
        } else {
            VStack(spacing: Spacing.x3) {
                WebFavicon(name: tab.heading, size: 52) { await store.icon(of: tab) }
                Text(tab.heading).font(.headline).multilineTextAlignment(.center).lineLimit(2)
                if let host = tab.domain { Text(host).font(.subtext).foregroundStyle(Color.inkMuted) }
                Button { Task { _ = await store.light(tab) } } label: { Label("Load page", systemImage: "arrow.down.circle").fontWeight(.semibold).foregroundStyle(Color.ink) }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .accessibilityIdentifier("web-load")
            }
            .padding(Spacing.x6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func failure(_ page: WebPageController) -> some View {
        Group {
            if let words = page.failure {
                ContentUnavailableView {
                    Label("This page didn't load", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(words)
                } actions: {
                    Button("Reload") { page.reload() }.buttonStyle(.glass)
                }
                .background(.background)
            }
        }
    }

    // MARK: Bar

    private var chrome: some View {
        VStack(spacing: Spacing.x2) {
            fillPill
            WebTabStrip(store: store, area: area, current: tab.id, show: show)
            HStack(spacing: Spacing.x2) {
                Button(action: list) {
                    Label("\(store.tabs(in: area).count)", systemImage: "square.on.square").fontWeight(.semibold).foregroundStyle(Color.ink)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Tabs")
                .accessibilityIdentifier("web-tabs")
                pill
                if tab.place == .local { menu }
            }
            .simultaneousGesture(DragGesture(minimumDistance: WebBarSwipe.reach / 2).onEnded { swipe(WebBarSwipe.read($0.translation)) })
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
    }

    private func swipe(_ swipe: WebBarSwipe?) {
        guard let swipe else { return }
        switch swipe {
        case .list: list()
        case .next: if let next = store.tree?.neighbour(of: tab.id, step: 1, in: area) { show(next) }
        case .previous: if let previous = store.tree?.neighbour(of: tab.id, step: -1, in: area) { show(previous) }
        }
    }

    @ViewBuilder
    private var pill: some View {
        if editing {
            TextField("Search or enter address", text: $address)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .keyboardType(.webSearch)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .padding(.horizontal, Spacing.x4)
                .frame(minHeight: 36)
                .glassEffect(.regular, in: .capsule)
                .onAppear { focused = true }
                .onSubmit {
                    if let url = WebProfile.destination(for: address) {
                        page?.load(url)
                    }
                    editing = false
                }
        } else {
            Button {
                guard tab.place == .local else { return }
                address = page?.state.url?.absoluteString ?? tab.url ?? ""
                editing = true
            } label: {
                HStack(spacing: Spacing.x1) {
                    if (page?.state.url ?? tab.url.flatMap(URL.init(string:)))?.scheme == "https" { Image(systemName: "lock.fill").font(.caption2) }
                    Text(host).font(.subheadline.weight(.semibold)).lineLimit(1)
                }
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 36)
                .overlay(alignment: .bottom) {
                    if let page, page.state.loading { ProgressView(value: page.progress).progressViewStyle(.linear).padding(.horizontal, Spacing.x3) }
                }
            }
            .buttonStyle(.glass)
            .disabled(tab.place == .local && page == nil)
            .accessibilityLabel("Address")
            .accessibilityValue(host)
        }
    }

    private var host: String {
        tab.place == .box ? (tab.domain ?? tab.heading) : (page?.state.url?.host() ?? tab.domain ?? "New tab")
    }

    private var menu: some View {
        GlassMenu(title: "Page menu", symbol: "ellipsis") {
            if let page {
                Button(page.state.loading ? "Stop" : "Reload", systemImage: page.state.loading ? "xmark" : "arrow.clockwise") { page.state.loading ? page.stop() : page.reload() }
                Button("Back", systemImage: "chevron.backward") { page.goBack() }.disabled(!page.state.canGoBack)
                Button("Forward", systemImage: "chevron.forward") { page.goForward() }.disabled(!page.state.canGoForward)
                Divider()
            }
            if let url = page?.state.url ?? tab.url.flatMap(URL.init(string:)) {
                Button("Copy address", systemImage: "link") { UIPasteboard.general.string = url.absoluteString }
                ShareLink(item: url)
                Divider()
            }
            Button(current.pinned ? "Unpin" : "Pin", systemImage: current.pinned ? "pin.slash" : "pin") { Task { await store.setPinned(current, !current.pinned) } }
            let end = WebTabEnd(loaded: page != nil)
            Button(end.title, systemImage: end.symbol, role: end == .delete ? .destructive : nil) { finish(end) }
        }
    }

    /// Closes the loaded page (the tab stays as a pointer), or deletes the unloaded pointer and shows the next tab of the strip,
    /// else the one before, else the list.
    private func finish(_ end: WebTabEnd) {
        if end == .close {
            withAnimation(Motion.settle) { store.close(current) }
            return
        }
        let successor = store.tree?.successor(closing: tab.id, in: area)
        Task {
            guard await store.delete(current) else { return }
            if let successor { show(successor) } else { list() }
        }
    }

    // MARK: Fill

    /// The fill pill, shown only while a password, username or code field has focus: it asks Face ID, then fills from the
    /// vault's login for this site (a choice when several fit). It never submits.
    @ViewBuilder
    private var fillPill: some View {
        if let page, let field = page.field {
            VStack(spacing: Spacing.x1) {
                if let fillProblem { ProblemLabel(fillProblem) }
                Button { startFill(field) } label: {
                    Label(field.kind == .code ? "Fill code" : "Fill with dadi", systemImage: field.kind == .code ? "number" : "key.fill").fontWeight(.semibold).foregroundStyle(Color.ink)
                        .padding(.horizontal, Spacing.x3)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("web-fill")
            }
        }
    }

    private func startFill(_ field: WebField) {
        Task {
            do {
                let fits = try await store.logins(for: field)
                fillProblem = fits.isEmpty ? "Nothing saved for \(field.host)." : nil
                if fits.count == 1, let only = fits.first { fill(only) } else { choosing = fits }
            } catch {
                fillProblem = error.localizedDescription
            }
        }
    }

    private func fill(_ item: ChaaviItem) {
        guard let page, let field = page.field else { return }
        Task {
            do {
                try await page.fill(try await store.values(of: item, for: field))
                fillProblem = nil
            } catch {
                fillProblem = "Couldn't fill: \(error.localizedDescription)"
            }
        }
    }
}
