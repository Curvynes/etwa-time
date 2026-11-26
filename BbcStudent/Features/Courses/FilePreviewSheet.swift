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
    var doneTitle: String = "Done"
    var unavailableTitle: String = "File Unavailable"
    var unavailableMessage: String = "The downloaded file could not be opened."
    @Environment(\.dismiss) private var dismiss

    private var fileExists: Bool {
        FileManager.default.fileExists(atPath: file.url.path)
    }

    var body: some View {
        NavigationStack {
            Group {
                if fileExists {
                    QuickLookRepresentable(url: file.url)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    VStack {
                        EmptyStateView(
                            iconName: "doc.questionmark",
                            title: unavailableTitle,
                            message: unavailableMessage
                        )
                        .padding(BBCTheme.Spacing.md)
                        Spacer()
                    }
                    .background(BBCTheme.Colors.canvas)
                }
            }
            .navigationTitle(file.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(doneTitle) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
                if fileExists {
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

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            uiViewController.reloadData()
        }
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
            FileManager.default.fileExists(atPath: url.path) ? 1 : 0
        }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
