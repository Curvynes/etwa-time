import SwiftUI
import WebKit

struct WebFallbackDestination: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let sourceLabel: String
    let url: URL
}

/// Clearly labeled web fallback sheet using the app's persistent WebKit cookie store
/// for areas without direct REST APIs (such as the Extranet full GradeBook matrix or Moodle interactive quizzes).
struct AuthenticatedWebViewSheet: View {
    let destination: WebFallbackDestination
    var doneTitle: String = "Done"
    var retryTitle: String = "Retry"
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var currentURL: URL
    @State private var reloadTrigger = UUID()
    @State private var loadError: String?

    init(
        destination: WebFallbackDestination,
        doneTitle: String = "Done",
        retryTitle: String = "Retry"
    ) {
        self.destination = destination
        self.doneTitle = doneTitle
        self.retryTitle = retryTitle
        self._currentURL = State(initialValue: destination.url)
    }

    private var externalSafariURL: URL {
        let scheme = currentURL.scheme?.lowercased()
        return (scheme == "https" || scheme == "http") ? currentURL : destination.url
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: BBCTheme.Spacing.xs) {
                    SourceBadge(label: destination.sourceLabel, color: BBCTheme.Colors.inkSecondary)
                    Text(currentURL.host ?? destination.url.host ?? "")
                        .font(BBCTypography.caption)
                        .foregroundStyle(BBCTheme.Colors.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .padding(.horizontal, BBCTheme.Spacing.md)
                .padding(.vertical, BBCTheme.Spacing.xs)
                .background(BBCTheme.Colors.surfaceSubtle)

                HairlineDivider()

                if let loadError {
                    StatusBanner(
                        severity: .error,
                        message: loadError,
                        actionTitle: retryTitle,
                        action: {
                            self.loadError = nil
                            reloadTrigger = UUID()
                        }
                    )
                    .padding(.horizontal, BBCTheme.Spacing.md)
                    .padding(.vertical, BBCTheme.Spacing.xs)
                }

                ManagedWebView(
                    initialURL: destination.url,
                    reloadTrigger: reloadTrigger,
                    isLoading: $isLoading,
                    currentURL: $currentURL,
                    loadError: $loadError
                )
            }
            .navigationTitle(destination.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(doneTitle) { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        loadError = nil
                        reloadTrigger = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload page")

                    Link(destination: externalSafariURL) {
                        Image(systemName: "safari")
                    }
                    .accessibilityLabel("Open in Safari")
                }
            }
        }
    }
}

private struct ManagedWebView: UIViewRepresentable {
    let initialURL: URL
    let reloadTrigger: UUID
    @Binding var isLoading: Bool
    @Binding var currentURL: URL
    @Binding var loadError: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading, currentURL: $currentURL, loadError: $loadError)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.lastReloadTrigger = reloadTrigger
        webView.load(URLRequest(url: initialURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            if uiView.url == nil {
                uiView.load(URLRequest(url: initialURL))
            } else {
                uiView.reload()
            }
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.isDismantled = true
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var isLoading: Bool
        @Binding var currentURL: URL
        @Binding var loadError: String?
        var lastReloadTrigger: UUID?
        var isDismantled = false

        init(isLoading: Binding<Bool>, currentURL: Binding<URL>, loadError: Binding<String?>) {
            _isLoading = isLoading
            _currentURL = currentURL
            _loadError = loadError
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            let navURL = webView.url
            Task { @MainActor [weak self] in
                guard let self, !self.isDismantled else { return }
                self.isLoading = true
                self.loadError = nil
                if let url = navURL, self.isSupportedScheme(url) {
                    self.currentURL = url
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let navURL = webView.url
            Task { @MainActor [weak self] in
                guard let self, !self.isDismantled else { return }
                self.isLoading = false
                self.loadError = nil
                if let url = navURL, self.isSupportedScheme(url) {
                    self.currentURL = url
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }

        private func handleError(_ error: Error) {
            let nsError = error as NSError
            let ignored = (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
                || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102)
            Task { @MainActor [weak self] in
                guard let self, !self.isDismantled else { return }
                self.isLoading = false
                if !ignored {
                    self.loadError = error.localizedDescription
                }
            }
        }

        private func isSupportedScheme(_ url: URL) -> Bool {
            let scheme = url.scheme?.lowercased()
            return scheme == "https" || scheme == "http"
        }
    }
}
