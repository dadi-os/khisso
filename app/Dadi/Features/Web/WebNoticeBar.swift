import SwiftUI

/// The calm line at the foot of the popover after something happened: a small glass card saying it in place, over the
/// soft edge the list ends in so no row reads behind it (a
/// pinned tab updated, changes kept while the box is out of reach, a change that gave up), with Retry when it gave up. Taking
/// something back is a shake, not a button here.
/// It is the outcome said where it happened, not a toast; it is gone by itself, except while changes are still waiting.
struct WebNoticeBar: View {
    let notice: WebNotice
    /// Does what its button says.
    let act: () -> Void

    var body: some View {
        HStack(spacing: Spacing.x3) {
            Text(notice.message).font(.subheadline).foregroundStyle(Color.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x2)
            if let title = notice.actionTitle {
                Button(title, action: act).font(.subheadline.weight(.semibold)).foregroundStyle(Color.sageDeep)
            }
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.vertical, Spacing.x3)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .padding(.horizontal, Spacing.x4)
        .padding(.top, Spacing.x2)
        .padding(.bottom, Spacing.x2)
        .transition(.drift(edge: .bottom))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("web-notice")
    }
}
