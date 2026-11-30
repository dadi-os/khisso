import SwiftUI

/// VaultGate shows whether Face ID is holding Chaavi open and puts the lock one tap away: locked, it reads "Locked" and a
/// tap asks Face ID now; open, it counts the minutes left and a tap locks again. It changes nothing about when a secret asks:
/// every reveal or copy still needs the vault open. The minutes tick on a calm TimelineView, not an animation.
struct VaultGate: View {
    let vault: VaultLock
    /// Asks Face ID; the page shows why when it is refused.
    let unlock: () -> Void

    @State private var changes = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let left = vault.expires.map { max(0, $0.timeIntervalSince(context.date)) }
            Button {
                changes += 1
                if left == nil { unlock() } else { vault.lock() }
            } label: {
                if let left {
                    Label("\(Int((left / 60).rounded(.up))) min", systemImage: "lock.open.fill")
                        .foregroundStyle(Color.sageDeep)
                } else {
                    Label("Locked", systemImage: "lock.fill")
                }
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.glass)
            .accessibilityLabel(left == nil ? "Chaavi is locked" : "Chaavi is unlocked")
            .accessibilityValue(left.map { "\(Int(($0 / 60).rounded(.up))) minutes left" } ?? "")
            .accessibilityHint(left == nil ? "Asks Face ID now" : "Locks Chaavi now")
        }
        .sensoryFeedback(.press, trigger: changes)
        .animation(Motion.snap, value: vault.isOpen)
    }
}
