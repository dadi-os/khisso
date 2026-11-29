import SwiftUI

/// Where a file for a message comes from.
enum AttachSource: Equatable {
    case library, camera, files
}

extension AttachSource {
    /// The sources a message can take photos and files from, in the order the menu lists them.
    static let options: [AttachSource] = [.camera, .library, .files]

    var title: String {
        switch self {
        case .camera: "Camera"
        case .library: "Photos"
        case .files: "Files"
        }
    }

    var symbol: String {
        switch self {
        case .camera: "camera"
        case .library: "photo.on.rectangle"
        case .files: "folder"
        }
    }
}

/// The plus's menu: the plus lifts in place and the sources hang from it (`liftMenu` with a tap). It is drawn in the page's own
/// hierarchy, not presented, so the field keeps the keyboard and the composer stays exactly where it is while it is open.
struct AttachMenu<Plus: View>: View {
    /// The plus's corner radius: half its size, as it is a circle.
    let corner: CGFloat
    /// Called with the source the person chose.
    let choose: (AttachSource) -> Void
    @ViewBuilder let label: Plus

    var body: some View {
        label
            .liftMenu(corner: corner, trigger: .tap) {
                ForEach(AttachSource.options, id: \.self) { source in
                    Button { choose(source) } label: { Label(source.title, systemImage: source.symbol) }
                }
            }
            .accessibilityLabel("Add a photo or file")
    }
}
