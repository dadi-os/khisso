import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

extension View {
    /// Presents the photo library and the document picker for a message's `files`, and the box in pick mode, whose links
    /// go ahead of `text`; reports a failed add through `problem`.
    /// The sources are presented from here, so the owner puts this above anything that goes away when the keyboard does.
    /// `camera` is prepared ahead. With `alerting`, a problem is shown as an alert, for a screen with no line of its own for it.
    func addPickers(files: Binding<[DraftFile]>, text: Binding<String>, problem: Binding<String?>, library: Binding<Bool>, documents: Binding<Bool>, box: Binding<Bool>, camera: CameraModel, alerting: Bool = false) -> some View {
        modifier(AddPickers(files: files, text: text, problem: problem, library: library, documents: documents, box: box, camera: camera, alerting: alerting))
    }
}

private struct AddPickers: ViewModifier {
    @Binding var files: [DraftFile]
    @Binding var text: String
    @Binding var problem: String?
    @Binding var library: Bool
    @Binding var documents: Bool
    @Binding var box: Bool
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
            .sheet(isPresented: $box) {
                FileViewer(link: BoxLink(path: BoxLink.home, folder: true)) { links in text = BoxLink.prepending(links, to: text) }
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
