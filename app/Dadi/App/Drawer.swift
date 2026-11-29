import SwiftUI

/// The drawer's sheet: the wordmark over the page's own drawer content, on a
/// frosted sheet that runs to every edge of the screen.
struct Drawer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("દાદી")
                    .font(.wordmark(34))
                    .inkCentered(.word, size: 34)
                    .foregroundStyle(.sageDeep)
                    .padding(.horizontal, Spacing.x5)
                    .padding(.top, Spacing.x3)
                    .padding(.bottom, Spacing.x3)
                content
            }
            .padding(.bottom, Spacing.x3)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            Rectangle()
                .fill(.thinMaterial)
                .overlay(Color.bone.opacity(0.35))
                .ignoresSafeArea()
        }
    }
}
