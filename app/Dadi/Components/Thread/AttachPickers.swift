import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Presents the photo library and the document picker for a message's `files` and reports a failed add through `problem`.
    /// The sources are presented from here, so the owner puts this above anything that goes away when the keyboard does.
    /// `camera` is prepared ahead. With `alerting`, a problem is shown as an alert, for a screen with no line of its own for it.
    func attachPickers(files: Binding<[DraftFile]>, problem: Binding<String?>, library: Binding<Bool>, documents: Binding<Bool>, camera: CameraModel, alerting: Bool = false) -> some View {
        modifier(AttachPickers(files: files, problem: problem, library: library, documents: documents, camera: camera, alerting: alerting))
    }
}

private struct AttachPickers: ViewModifier {
    @Binding var files: [DraftFile]
    @Binding var problem: String?
    @Binding var library: Bool
    @Binding var documents: Bool
    let camera: CameraModel
    /// True when a refused photo or file is reported in an alert rather than inline.
    let alerting: Bool

    @State private var picked: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $library, selection: $picked, maxSelectionCount: max(1, DraftFile.limit - files.count), matching: .images)
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                Task { await add(items) }
            }
            .fileImporter(isPresented: $documents, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): addDocuments(urls)
                case .failure(let error): problem = error.localizedDescription
                }
            }
            .task { await camera.prepare() }
            .alert("Not added", isPresented: Binding { alerting && problem != nil } set: { if !$0 { problem = nil } }) {
                Button("OK") {}
            } message: {
                Text(problem ?? "")
            }
    }

    private func add(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                files.append(try await DraftFile.picked(item))
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func addDocuments(_ urls: [URL]) {
        for url in urls.prefix(max(0, DraftFile.limit - files.count)) {
            do {
                files.append(try DraftFile.document(at: url))
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}
