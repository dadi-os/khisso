import SwiftUI

/// A titled panel on the raised surface, filling the room it is given: a dashboard card or a column of a landscape page.
struct Pane<Content: View, Accessory: View>: View {
    let title: String?
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    /// - Parameters:
    ///   - title: the panel's heading; none leaves the content bare.
    ///   - accessory: what sits at the heading's trailing end, such as a count.
    init(title: String? = nil, @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content) {
        self.title = title
        self.accessory = accessory()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            if let title {
                HStack {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.inkMuted)
                    Spacer(minLength: Spacing.x2)
                    accessory
                }
            }
            content
        }
        .padding(Spacing.x3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }
}

extension Pane where Accessory == EmptyView {
    /// A panel with only a heading.
    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}
