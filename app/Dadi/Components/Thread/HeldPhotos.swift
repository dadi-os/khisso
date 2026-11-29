import SwiftUI

/// What was taken in several-photo mode as a strip of thumbnails, with Done to attach them.
struct HeldPhotos: View {
    let photos: [DraftFile]
    /// Attaches the photos and closes the viewfinder.
    let finish: () -> Void

    var body: some View {
    HStack(spacing: Spacing.x2) {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.x1) {
                ForEach(photos) { photo in
                    if let thumbnail = photo.thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(.rect(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        Button(action: finish) {
            Text("Done \(photos.count)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .padding(.horizontal, Spacing.x1)
        }
        .buttonStyle(.glassProminent)
        .tint(.sageDeep)
        .accessibilityLabel("Attach \(photos.count) photos")
    }
    .transition(.opacity.combined(with: .offset(y: 6)))
    }
}
