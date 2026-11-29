import SwiftUI

/// The photos and files waiting to be sent, as a row of tiles each with a button to take it back out: an image's own
/// thumbnail, any other file's icon and name. A tile shows its upload as it goes, and a failed one its reason below.
struct FileStrip: View {
    @Binding var files: [DraftFile]

    private var failures: [DraftFile] { files.filter(failed) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.x2) {
                    ForEach(files) { file in
                        tile(file)
                            .overlay(alignment: .topTrailing) { remove(file) }
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .padding(.top, Spacing.x2)
                .padding(.bottom, failures.isEmpty ? Spacing.x3 : 2)
                .padding(.horizontal, Spacing.x1)
            }
            .scrollIndicators(.hidden)
            ForEach(failures) { file in
                Label("\(file.name): \(message(file))", systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.danger)
                    .padding(.horizontal, Spacing.x1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ file: DraftFile) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
        return ZStack {
            if let thumbnail = file.thumbnail {
                Image(uiImage: thumbnail).resizable().scaledToFill()
            } else {
                VStack(spacing: Spacing.x1) {
                    Image(systemName: "doc").font(.body).foregroundStyle(.sageDeep)
                    Text(file.name).font(.caption2).foregroundStyle(.ink).lineLimit(2).truncationMode(.middle)
                }
                .padding(Spacing.x1)
                .background(.boneRaised)
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(shape)
        .overlay { shape.strokeBorder(failed(file) ? Color.danger : .clear, lineWidth: 2) }
        .overlay { status(file) }
        .accessibilityLabel(file.name)
    }

    private func failed(_ file: DraftFile) -> Bool {
        if case .failed = file.upload { true } else { false }
    }

    private func message(_ file: DraftFile) -> String {
        if case .failed(let message) = file.upload { message } else { "" }
    }

    @ViewBuilder
    private func status(_ file: DraftFile) -> some View {
        switch file.upload {
        case .uploading:
            ProgressView().controlSize(.small).tint(.bone).padding(Spacing.x2).background(.ink.opacity(0.55), in: .circle)
        case .uploaded:
            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.bone).padding(Spacing.x1).background(.sageDeep, in: .circle)
        case .pending, .failed:
            EmptyView()
        }
    }

    private func remove(_ file: DraftFile) -> some View {
        Button {
            file.discard()
            files.removeAll { $0.id == file.id }
        } label: {
            Image(systemName: "xmark")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.bone)
                .frame(width: 20, height: 20)
                .background(.ink.opacity(0.75), in: .circle)
                .frame(width: 32, height: 32)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .offset(x: 8, y: -8)
        .accessibilityLabel("Remove \(file.name)")
    }
}
