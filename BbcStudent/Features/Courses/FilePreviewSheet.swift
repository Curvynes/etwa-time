import QuickLook
import SwiftUI

struct PreviewableFile: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
}

/// Native iOS QuickLook preview for downloaded Moodle PDFs, slides, documents, and images.
struct FilePreviewSheet: View {
    let file: PreviewableFile
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            QuickLookRepresentable(url: file.url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(file.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                            .font(BBCTypography.controlLabel)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: file.url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share file")
                    }
                }
        }
    }
}

private struct QuickLookRepresentable: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            1
        }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
