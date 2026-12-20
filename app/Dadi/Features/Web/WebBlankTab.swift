import SwiftUI

/// The page a blank tab shows, drawn natively so it is there at once and never moves: "a blank tab", then quick links from data
/// already held, the workspace's pinned tabs and the ones opened most recently. A link opens in this same tab. A workspace with
/// nothing to link to says so gently and points at pinning, so the page is never dead. The address field is the island's, below.
struct WebBlankTab: View {
    let store: WebStore
    let content: WebBlankPage
    /// Opens a quick link's page in the blank tab.
    let open: (WebTab) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text("a blank tab").font(.title2.weight(.semibold)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Text(content.isEmpty ? "Pin the pages you come back to and they wait for you here." : "Type an address below, or pick up where you left off.")
                        .font(.subheadline).foregroundStyle(Color.inkMuted)
                }
                links("Pinned", content.pinned)
                links("Recent", content.recent)
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x8)
            .padding(.bottom, Spacing.x6)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
            .dadiAnimation(Motion.settle, value: content)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.never)
        .background { FieldBloom().environment(\.holdsStill, true).ignoresSafeArea() }
        .accessibilityIdentifier("web-blank")
    }

    @ViewBuilder
    private func links(_ title: String, _ tabs: [WebTab]) -> some View {
        if !tabs.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                SectionHeader(title: title)
                PopoverCard(flush: true) {
                    VStack(spacing: 0) {
                        ForEach(tabs) { tab in
                            Button { open(tab) } label: {
                                WebTabRow(tab: tab, lit: store.isLoaded(tab)) { await store.icon(of: tab) }.equatable()
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if tab.id != tabs.last?.id { Hairline().padding(.horizontal, Spacing.x4) }
                        }
                    }
                }
            }
            .transition(.opacity)
        }
    }
}
