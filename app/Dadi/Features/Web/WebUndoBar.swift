import SwiftUI

/// The undo line after a delete: a small glass capsule at the foot of the popover saying which tab went, with an Undo button.
/// It stays for the store's six seconds and is then gone; it is the outcome said in place, not a toast.
struct WebUndoBar: View {
    let deletion: WebDeletion
    /// Brings the tab back.
    let undo: () -> Void

    var body: some View {
        HStack(spacing: Spacing.x3) {
            Text("Deleted \(deletion.title)").font(.subheadline).foregroundStyle(Color.ink).lineLimit(1)
            Spacer(minLength: Spacing.x2)
            Button("Undo", action: undo).font(.subheadline.weight(.semibold)).foregroundStyle(Color.sageDeep)
        }
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityIdentifier("web-undo")
    }
}
