import SwiftUI

/// What stands over a web page that did not load: the reason in words and a Reload button, clear of the foot's `footHeight`.
struct WebPageFailure: View {
    let page: WebPageController
    let footHeight: CGFloat

    var body: some View {
        if let words = page.failure {
            ContentUnavailableView {
                Label("This page didn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(words)
            } actions: {
                Button("Reload") { page.reload() }.buttonStyle(.glass)
            }
            .padding(.bottom, footHeight)
            .background(.background)
            .transition(.opacity)
        }
    }
}

/// The load, a thin line along the island's bottom edge, cut to its capsule; it fades in and out and moves smoothly.
struct WebLoadLine: View {
    let page: WebPageController?

    var body: some View {
        ZStack {
            if let page, page.state.loading {
                GeometryReader { box in
                    Rectangle().fill(Color.sageDeep).frame(width: box.size.width * page.progress, height: 2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .dadiAnimation(Motion.fast, value: page.progress)
                }
                .transition(.opacity)
            }
        }
        .clipShape(.capsule)
        .allowsHitTesting(false)
        .dadiAnimation(Motion.fast, value: page?.state.loading == true)
    }
}
