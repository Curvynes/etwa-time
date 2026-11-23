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
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var currentURL: URL
    @State private var reloadTrigger = UUID()

    init(destination: WebFallbackDestination) {
        self.destination = destination
        self._currentURL = State(initialValue: destination.url)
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

                ManagedWebView(
                    initialURL: destination.url,
                    reloadTrigger: reloadTrigger,
                    isLoading: $isLoading,
                    currentURL: $currentURL
                )
            }
            .navigationTitle(destination.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                        .font(BBCTypography.controlLabel)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        reloadTrigger = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reload page")

                    Link(destination: currentURL) {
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

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading, currentURL: $currentURL)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.lastReloadTrigger = reloadTrigger
        webView.load(URLRequest(url: initialURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastReloadTrigger != reloadTrigger {
            context.coordinator.lastReloadTrigger = reloadTrigger
            uiView.reload()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        @Binding var isLoading: Bool
        @Binding var currentURL: URL
        var lastReloadTrigger: UUID?

        init(isLoading: Binding<Bool>, currentURL: Binding<URL>) {
            _isLoading = isLoading
            _currentURL = currentURL
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            isLoading = true
            if let url = webView.url {
                currentURL = url
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading = false
            if let url = webView.url {
                currentURL = url
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            isLoading = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            isLoading = false
        }
    }
}
