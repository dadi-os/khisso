import SwiftUI

/// MessagePicture is a picture in a message or a document, in a place of one height while it loads, once it has and when
/// it cannot, so nothing around it moves when it arrives. A web picture is fetched by the system; a `file://` picture is a
/// file on the box, read through Nas. One that does not load says so in its place.
struct MessagePicture: View {
    let url: URL
    let alt: String

    @Environment(FilesStore.self) private var files: FilesStore?
    @State private var box = Box.loading

    private enum Box {
        case loading
        case loaded(UIImage)
        case failed
    }

    /// The height a picture's place keeps.
    static let height: CGFloat = 180

    var body: some View {
        ZStack {
            if FileLink(href: url.absoluteString) != nil {
                switch box {
                case .loading: waiting(failed: false)
                case .loaded(let image): shown(Image(uiImage: image))
                case .failed: waiting(failed: true)
                }
            } else {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { shown(image) } else { waiting(failed: phase.error != nil) }
                }
            }
        }
        .frame(height: Self.height)
        .accessibilityLabel(alt)
        .task(id: url) {
            if let link = FileLink(href: url.absoluteString) { box = await Self.read(link, files: files) }
        }
    }

    private func shown(_ image: Image) -> some View {
        image.resizable().scaledToFit().clipShape(.rect(cornerRadius: Radius.chip, style: .continuous))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func waiting(failed: Bool) -> some View {
        Label(failed ? (alt.isEmpty ? "Picture didn’t load" : "Picture didn’t load: \(alt)") : "", systemImage: failed ? "photo.badge.exclamationmark" : "photo")
            .font(.footnote).foregroundStyle(.inkMuted)
            .padding(.horizontal, Spacing.x3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.sage.opacity(0.08), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(.rule) }
    }

    /// The picture file at `link` on the box, decoded off the main thread; failed when it is not there or not a picture.
    private static func read(_ link: FileLink, files: FilesStore?) async -> Box {
        #if DEBUG && targetEnvironment(simulator)
        let began = ContinuousClock.now
        #endif
        guard let files, let local = try? await files.fetch(link.path) else { return .failed }
        let image = await Task.detached { UIImage(contentsOfFile: local.path()) }.value
        #if DEBUG && targetEnvironment(simulator)
        LandingLog.note("picture loaded=\(image != nil) took=\(began.duration(to: .now))")
        #endif
        try? FileManager.default.removeItem(at: local.deletingLastPathComponent())
        return image.map(Box.loaded) ?? .failed
    }
}
