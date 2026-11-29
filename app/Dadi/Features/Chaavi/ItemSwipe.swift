import LocalAuthentication
import SwiftUI
import UIKit

/// A vault row's swipes: right copies its password, left asks to delete it.
/// The row follows the finger and shows what letting go will do.
struct ItemSwipe: ViewModifier {
    /// Whether the item has a password to copy.
    let copyable: Bool
    let copy: () -> Void
    let delete: () -> Void

    @State private var offset: CGFloat = 0

    /// How far a swipe travels before letting go acts.
    private let reach: CGFloat = 84

    func body(content: Content) -> some View {
        content
            .offset(x: offset)
            .background(alignment: offset > 0 ? .leading : .trailing) {
                if offset != 0 {
                    Label(offset > 0 ? "Copy password" : "Delete", systemImage: offset > 0 ? "key.fill" : "trash.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.bone)
                        .padding(.horizontal, Spacing.x4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: offset > 0 ? .leading : .trailing)
                        .background(offset > 0 ? Color.sageDeep : .danger, in: .rect(cornerRadius: 18, style: .continuous))
                        .opacity(min(1, abs(offset) / reach))
                        .scaleEffect(abs(offset) >= reach ? 1 : 0.97)
                        .animation(Motion.snap, value: abs(offset) >= reach)
                }
            }
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { drag in
                        guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                        offset = drag.translation.width > 0 && !copyable ? 0 : drag.translation.width
                    }
                    .onEnded { _ in
                        if offset >= reach { copy() }
                        if offset <= -reach { delete() }
                        withAnimation(Motion.snap) { offset = 0 }
                    }
            )
            .sensoryFeedback(.arrive, trigger: abs(offset) >= reach)
    }
}
