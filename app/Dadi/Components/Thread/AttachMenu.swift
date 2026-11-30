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

/// The plus's menu: the system menu of sources hanging from the plus. Plain style with a circular hit shape, so the glass circle
/// it sits in (and its interactive press) is the only visual; the menu's default pressed highlight drew a second shape inside it. A menu does not take first responder, so the field
/// keeps the keyboard and the composer stays where it is while it is open.
struct AttachMenu<Plus: View>: View {
    /// Called with the source the person chose.
    let choose: (AttachSource) -> Void
    @ViewBuilder let label: Plus

    var body: some View {
        Menu {
            ForEach(AttachSource.options, id: \.self) { source in
                Button { choose(source) } label: { Label(source.title, systemImage: source.symbol) }
            }
        } label: {
            label.contentShape(.circle)
        }
        .buttonStyle(.plain)
        .contentShape(.circle)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .accessibilityLabel("Add")
    }
}
