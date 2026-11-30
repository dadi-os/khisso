import SwiftUI

/// QuietEmblem is the Now grid when nothing is live: the Dadi mark on one large glass tile, breathing slowly (still under Reduce
/// Motion), and two words that say so. It is a designed state, not an absence.
struct QuietEmblem: View {
    @State private var breathe = false

    var body: some View {
        VStack(spacing: Spacing.x4) {
            DadiMark(size: 54, active: false)
                .frame(width: 108, height: 108)
                .glassEffect(.regular.tint(Color.sage.opacity(0.14)), in: .rect(cornerRadius: 31, style: .continuous))
                .scaleEffect(breathe ? 1.03 : 1)
                .ambient(Motion.breath, $breathe)
            Text("All quiet").font(.title3.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.x6)
        .accessibilityElement(children: .combine)
    }
}
