import SwiftUI

/// The warning lights beside a page's title, there only while something is wrong, and beside them the brief word an
/// action leaves ("Copied"). A tap on a light shows what is wrong, in a popover that swipes down.
struct HealthLights: View {
    /// False where the page's own title says the brief word instead, as a thread's does.
    var notes = true
    private let health = Health.shared
    @State private var open = false

    var body: some View {
        HStack(spacing: Spacing.x2) {
            if !health.lit.isEmpty {
                Button { open = true } label: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.danger)
                }
                .accessibilityLabel(health.lit.map(\.label).joined(separator: ", "))
                .transition(.opacity)
            }
            if notes, let note = health.note {
                Text(note).font(.footnote).foregroundStyle(.inkMuted).fixedSize().transition(.opacity)
            }
        }
        .dadiAnimation(Motion.fast, value: health.lit)
        .dadiAnimation(Motion.fast, value: health.note)
        .sheet(isPresented: $open) { HealthSheet() }
        .onChange(of: health.lit.isEmpty) { _, out in if out { open = false } }
    }
}

/// What each lit warning means.
struct HealthSheet: View {
    private let health = Health.shared

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.x4) {
                ForEach(health.lit) { warning in
                    PopoverHeader(symbol: warning.symbol, title: warning.label, description: warning.detail)
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .popoverPresentation()
    }
}
