import SwiftUI

/// A pointer open in WebKit, in its space's data store. First the space's saved sign-ins are read from Nas (Face ID the first
/// time), then the page loads with them in place; the screen is `WebScreen`. Opening tells Nas the pointer was lit; each change
/// of the page is recorded once it has been still for a second; the space's sign-ins are saved when the screen goes, when the app
/// leaves the foreground and every three minutes.
struct WebBrowser: View {
    let store: WebStore
    let tab: WebTab
    /// The space's id, which names the data store.
    let space: String

    /// The page; nil while the saved sign-ins are read, which is before anything loads.
    @State private var page: WebPageController?
    /// What was last saved to Nas, so a page that changed nothing saves nothing.
    @State private var saved: WebSignIn?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if let page {
                WebScreen(store: store, tab: tab, page: page)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task {
            let signIn = await store.signIn(for: space)
            let made = WebPageController(space: space, start: tab.url.flatMap(URL.init(string:)) ?? URL(string: "about:blank")!, signIn: signIn)
            made.onChange = { store.report(tab, $0) }
            page = made
            saved = signIn
            await made.start()
            await store.opened(tab)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(180))
                await save(made)
            }
        }
        .onDisappear {
            if let page { Task { await save(page) } }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            if let page { Task { await save(page) } }
            store.lockSignIn()
        }
    }

    /// Saves this space's sign-ins when they changed since they were last saved.
    private func save(_ page: WebPageController) async {
        let now = await page.signInState()
        guard now != saved else { return }
        await store.save(now, for: space)
        saved = now
    }
}

/// The browser screen around one page. The bar holds the whole chrome: the address pill (host and a lock; a tap opens the address
/// sheet, and a thin line under it shows the load) and the menu (reload or stop, back, forward, copy, share, pin, favorite,
/// remove, and a line when sign-in sync has a problem). The system back button returns to the list; the edge swipe belongs to the page.
private struct WebScreen: View {
    let store: WebStore
    let tab: WebTab
    let page: WebPageController

    @State private var typing = false
    @State private var address = ""
    /// The logins that fit the focused field, while Ankur chooses one.
    @State private var choosing: [ChaaviItem] = []
    @State private var fillProblem: String?
    @Environment(\.dismiss) private var dismiss

    /// The tab as the tree holds it now, so its pin and favorite follow the menu.
    private var current: WebTab { store.tree?.tabs.first { $0.id == tab.id } ?? tab }

    var body: some View {
        WebPageView(controller: page)
            .ignoresSafeArea(.container, edges: .bottom)
            .overlay { failure }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .principal) { pill }
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .sheet(isPresented: $typing) { addressSheet.presentationDetents([.height(160)]) }
            .safeAreaInset(edge: .bottom) { fillBar }
            .confirmationDialog("Fill with", isPresented: Binding { !choosing.isEmpty } set: { if !$0 { choosing = [] } }, titleVisibility: .visible) {
                ForEach(choosing) { item in
                    Button([item.name, item.login?.username].compactMap { $0 }.joined(separator: ", ")) { fill(item) }
                }
            }
    }

    /// The fill pill, shown only while a password, username or code field has focus: it asks Face ID, then fills from the
    /// vault's login for this site (a choice when several fit). It never submits.
    @ViewBuilder
    private var fillBar: some View {
        if let field = page.field {
            VStack(spacing: Spacing.x1) {
                if let fillProblem { ProblemLabel(fillProblem) }
                Button { startFill(field) } label: {
                    Label(field.kind == .code ? "Fill code" : "Fill with dadi", systemImage: field.kind == .code ? "number" : "key.fill").fontWeight(.semibold)
                        .padding(.horizontal, Spacing.x3)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("web-fill")
            }
            .padding(.bottom, Spacing.x2)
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
        guard let field = page.field else { return }
        Task {
            do {
                try await page.fill(try await store.values(of: item, for: field))
                fillProblem = nil
            } catch {
                fillProblem = "Couldn't fill: \(error.localizedDescription)"
            }
        }
    }

    @ViewBuilder
    private var failure: some View {
        if let words = page.failure {
            ContentUnavailableView {
                Label("This page didn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(words)
            } actions: {
                Button("Reload") { page.reload() }.buttonStyle(.borderedProminent)
            }
            .background(.background)
        }
    }

    private var pill: some View {
        Button {
            address = page.state.url?.absoluteString ?? ""
            typing = true
        } label: {
            HStack(spacing: Spacing.x1) {
                if page.state.url?.scheme == "https" { Image(systemName: "lock.fill").font(.caption2) }
                Text(page.state.url?.host() ?? "New tab").font(.subheadline.weight(.semibold)).lineLimit(1)
            }
            .padding(.horizontal, Spacing.x4)
            .frame(minHeight: 36)
            .overlay(alignment: .bottom) {
                if page.state.loading { ProgressView(value: page.progress).progressViewStyle(.linear).padding(.horizontal, Spacing.x3) }
            }
        }
        .buttonStyle(.glass)
        .accessibilityLabel("Address")
        .accessibilityValue(page.state.url?.host() ?? "")
    }

    private var menu: some View {
        GlassMenu(title: "Page menu", symbol: "ellipsis") {
            if let status = store.syncStatus { Button(status, systemImage: "person.badge.key") {}.disabled(true) }
            Button(page.state.loading ? "Stop" : "Reload", systemImage: page.state.loading ? "xmark" : "arrow.clockwise") { page.state.loading ? page.stop() : page.reload() }
            Button("Back", systemImage: "chevron.backward") { page.goBack() }.disabled(!page.state.canGoBack)
            Button("Forward", systemImage: "chevron.forward") { page.goForward() }.disabled(!page.state.canGoForward)
            Divider()
            if let url = page.state.url {
                Button("Copy address", systemImage: "link") { UIPasteboard.general.string = url.absoluteString }
                ShareLink(item: url)
            }
            Divider()
            Button(current.pinned ? "Unpin" : "Pin", systemImage: current.pinned ? "pin.slash" : "pin") { Task { await store.setPinned(current, !current.pinned) } }
            Button(current.favorite ? "Unfavorite" : "Favorite", systemImage: current.favorite ? "star.slash" : "star") { Task { await store.setFavorite(current, !current.favorite) } }
            Button("Remove tab", systemImage: "trash", role: .destructive) {
                Task { await store.remove(current); dismiss() }
            }
        }
    }

    /// The address sheet: a field that goes on Return; a swipe down closes it.
    private var addressSheet: some View {
        TextField("Search or enter address", text: $address)
            .textInputAutocapitalization(.never)
            .keyboardType(.webSearch)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .padding(Spacing.x3)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.control, style: .continuous))
            .padding(Spacing.x5)
            .onSubmit {
                if let url = WebProfile.destination(for: address) { page.load(url) }
                typing = false
            }
    }
}
