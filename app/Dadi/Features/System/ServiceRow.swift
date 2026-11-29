import SwiftUI

/// One module's health as a list row: a dot in its colour, its name, and Healthy or Down.
struct ServiceRow: View {
    let service: NasStatus.Service

    var body: some View {
        LabeledContent {
            Text(service.healthy ? "Healthy" : "Down")
                .foregroundStyle(service.healthy ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.danger))
        } label: {
            Label {
                Text(service.name.capitalized)
            } icon: {
                Image(systemName: "circle.fill")
                    .imageScale(.small)
                    .foregroundStyle(service.healthy ? Color.sage : .danger)
            }
        }
    }
}
