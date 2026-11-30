import SwiftUI

/// Where a file for a message comes from: the camera, the photo library and the phone's files upload to the Inbox and
/// are sent as links; the box links a file already there.
enum AddSource: Equatable {
    case library, camera, files, box
}

extension AddSource {
    /// The sources a message can take photos and files from, in the order the menu lists them.
    static let options: [AddSource] = [.camera, .library, .files, .box]

    var title: String {
        switch self {
        case .camera: "Camera"
        case .library: "Photos"
        case .files: "Files"
        case .box: "Link from box"
        }
    }

    var symbol: String {
        switch self {
        case .camera: "camera"
        case .library: "photo.on.rectangle"
        case .files: "folder"
        case .box: "link"
        }
    }
}

/// The plus's menu: the system menu of sources hanging from the plus. Plain style with a circular hit shape, so the glass circle
/// it sits in (and its interactive press) is the only visual; the menu's default pressed highlight drew a second shape inside it. A menu does not take first responder, so the field
/// keeps the keyboard and the composer stays where it is while it is open.
struct AddMenu<Plus: View>: View {
    /// Called with the source the person chose.
    let choose: (AddSource) -> Void
    @ViewBuilder let label: Plus

    var body: some View {
        Menu {
            ForEach(AddSource.options, id: \.self) { source in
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
