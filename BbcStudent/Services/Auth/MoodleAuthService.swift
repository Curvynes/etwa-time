import Foundation
import UIKit
import WebKit

enum MoodleAuthError: LocalizedError, Equatable {
    case invalidLaunchURL
    case invalidCallbackURL
    case signatureMismatch
    case missingToken
    case userCancelled
    case invalidCredentials(String)

    var errorDescription: String? {
        switch self {
        case .invalidLaunchURL:
            return "Could not construct Moodle SSO launch URL."
        case .invalidCallbackURL:
            return "Moodle returned an unexpected authentication callback."
        case .signatureMismatch:
            return "Moodle SSO signature verification failed."
        case .missingToken:
            return "Moodle did not return a Web Services token."
        case .userCancelled:
            return "Moodle sign-in was cancelled."
        case .invalidCredentials(let message):
            return message
        }
    }
}

private struct MoodleTokenResponseDTO: Decodable {
    let token: String?
    let privateToken: String?
    let error: String?
    let errorCode: String?

    enum CodingKeys: String, CodingKey {
        case token
        case privateToken = "privatetoken"
        case error
        case errorCode = "errorcode"
    }
}

/// Manages BBCAG Moodle authentication via Moodle Mobile SSO (Office 365 OIDC)
/// and local Moodle token exchange (`/login/token.php`).
final class MoodleAuthService: @unchecked Sendable {
    static let baseURL = "https://moodle.bbcag.ch"
    static let urlScheme = "bbcstudent"
    private static let keychainKey = "moodle.ws.session"

    private let httpClient: HTTPClient
    private let keychain: KeychainStoring
    @MainActor private var activeBrowser: MoodleSSOBrowser?

    init(httpClient: HTTPClient, keychain: KeychainStoring) {
        self.httpClient = httpClient
        self.keychain = keychain
    }

    func currentSession() -> MoodleSession? {
        try? keychain.loadCodable(MoodleSession.self, for: Self.keychainKey)
    }

    func saveSession(_ session: MoodleSession) {
        try? keychain.saveCodable(session, for: Self.keychainKey)
    }

    func logout() {
        try? keychain.deleteValue(for: Self.keychainKey)
    }

    /// Initiates Moodle's Mobile SSO flow in a browser with an explicit return-to-app step.
    /// Supports BBCAG's Office 365 OIDC provider (`typeoflogin = 3`) and MFA natively.
    @MainActor
    func signInWithSSO() async throws -> MoodleSession {
        let passport = PKCEPair.randomPassport()
        guard var components = URLComponents(string: "\(Self.baseURL)/admin/tool/mobile/launch.php") else {
            throw MoodleAuthError.invalidLaunchURL
        }
        components.queryItems = [
            URLQueryItem(name: "service", value: "moodle_mobile_app"),
            URLQueryItem(name: "passport", value: passport),
            URLQueryItem(name: "urlscheme", value: Self.urlScheme)
        ]
        guard let launchURL = components.url else {
            throw MoodleAuthError.invalidLaunchURL
        }

        activeBrowser?.finish(.failure(MoodleAuthError.userCancelled))
        let callbackURL: URL = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
            let browser = MoodleSSOBrowser(launchURL: launchURL, callbackScheme: Self.urlScheme) { [weak self] result in
                self?.activeBrowser = nil
                continuation.resume(with: result)
            }
            guard var presenter = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else {
                continuation.resume(throwing: MoodleAuthError.invalidLaunchURL)
                return
            }
            while let presented = presenter.presentedViewController { presenter = presented }
            self.activeBrowser = browser
            presenter.present(UINavigationController(rootViewController: browser), animated: true)
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.activeBrowser?.finish(.failure(MoodleAuthError.userCancelled)) }
        }

        let parsed = try Self.parseSSOCallback(
            url: callbackURL,
            expectedPassport: passport,
            siteURL: Self.baseURL
        )
        let session = MoodleSession(
            token: parsed.token,
            privateToken: parsed.privateToken,
            userID: nil,
            username: nil,
            fullName: nil,
            siteName: "Bbc Moodle"
        )
        saveSession(session)
        return session
    }

    /// Fallback local credential login (`showloginform = 1`). Passwords are never saved; only the returned `wstoken` is kept in Keychain.
    func signInWithCredentials(username: String, password: String) async throws -> MoodleSession {
        guard let url = URL(string: "\(Self.baseURL)/login/token.php") else {
            throw MoodleAuthError.invalidLaunchURL
        }

        let data = try await httpClient.postForm(
            to: url,
            parameters: [
                ("username", username.trimmingCharacters(in: .whitespacesAndNewlines)),
                ("password", password),
                ("service", "moodle_mobile_app")
            ]
        )

        let dto = try JSONDecoder().decode(MoodleTokenResponseDTO.self, from: data)
        if let error = dto.error, !error.isEmpty {
            throw MoodleAuthError.invalidCredentials(error)
        }
        guard let token = dto.token, !token.isEmpty else {
            throw MoodleAuthError.missingToken
        }

        let session = MoodleSession(
            token: token,
            privateToken: dto.privateToken,
            userID: nil,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            fullName: nil,
            siteName: "Bbc Moodle"
        )
        saveSession(session)
        return session
    }

    /// Pure, unit-testable parser for Moodle's `urlscheme://token=<base64(md5(site+passport):::wstoken:::privatetoken)>` callback.
    static func parseSSOCallback(
        url: URL,
        expectedPassport: String,
        siteURL: String = MoodleAuthService.baseURL
    ) throws -> (token: String, privateToken: String?) {
        let rawEncoded: String?
        let absolute = url.absoluteString

        if let range = absolute.range(of: "token=") {
            rawEncoded = String(absolute[range.upperBound...])
                .components(separatedBy: "&")
                .first?
                .components(separatedBy: "#")
                .first?
                .removingPercentEncoding
        } else if url.host == "token", !url.path.isEmpty {
            rawEncoded = url.path
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                .removingPercentEncoding
        } else {
            rawEncoded = nil
        }

        guard let encoded = rawEncoded, !encoded.isEmpty else {
            throw MoodleAuthError.invalidCallbackURL
        }

        var base64 = encoded
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }

        guard let decodedData = Data(base64Encoded: base64),
              let decodedString = String(data: decodedData, encoding: .utf8) else {
            throw MoodleAuthError.invalidCallbackURL
        }

        let parts = decodedString.components(separatedBy: ":::")
        guard parts.count >= 2 else {
            throw MoodleAuthError.invalidCallbackURL
        }

        let receivedSignature = parts[0].lowercased()
        let normalizedSite = siteURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let expectedA = PKCEPair.md5Hex(normalizedSite + expectedPassport)
        let expectedB = PKCEPair.md5Hex(normalizedSite + "/" + expectedPassport)

        guard receivedSignature == expectedA || receivedSignature == expectedB else {
            throw MoodleAuthError.signatureMismatch
        }

        let token = parts[1]
        guard !token.isEmpty else {
            throw MoodleAuthError.missingToken
        }

        let privateToken = parts.count >= 3 && !parts[2].isEmpty ? parts[2] : nil
        return (token, privateToken)
    }
}

/// Keeps the mobile launch URL in the same cookie session as Office 365 login.
/// Some auth plugins land on /my/ instead of honouring Moodle's wantsurl.
@MainActor
private final class MoodleSSOBrowser: UIViewController, WKNavigationDelegate, WKUIDelegate, UIAdaptivePresentationControllerDelegate {
    let launchURL: URL
    let callbackScheme: String
    private var completion: ((Result<URL, Error>) -> Void)?
    private var resumedAfterLogin = false
    private var webView: WKWebView!

    init(launchURL: URL, callbackScheme: String, completion: @escaping (Result<URL, Error>) -> Void) {
        self.launchURL = launchURL
        self.callbackScheme = callbackScheme
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        view = webView
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Moodle"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelLogin))
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "Continue", style: .plain, target: self, action: #selector(resumeLogin))
        isModalInPresentation = true
        navigationController?.isModalInPresentation = true
        webView.load(URLRequest(url: launchURL))
    }
    @objc private func cancelLogin() { finish(.failure(MoodleAuthError.userCancelled)) }
    @objc private func resumeLogin() { webView.load(URLRequest(url: launchURL)) }
    func finish(_ result: Result<URL, Error>) {
        guard let completion else { return }
        self.completion = nil
        navigationController?.dismiss(animated: true) { completion(result) }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if url.scheme?.lowercased() == callbackScheme || url.scheme?.lowercased() == "moodlemobile" {
            decisionHandler(.cancel)
            finish(.success(url))
            return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let url = webView.url, url.host == launchURL.host else { return }
        if !resumedAfterLogin && (url.path == "/my/" || url.path == "/my" || url.path == "/") {
            resumedAfterLogin = true
            resumeLogin()
        }
        // iOS Moodle presents a launch link rather than an HTTP redirect.
        if url.path.hasSuffix("/admin/tool/mobile/launch.php") {
            webView.evaluateJavaScript("document.querySelector('#launchapp')?.href ?? null") { [weak self] value, _ in
                guard let self, let text = value as? String, let callback = URL(string: text),
                      [self.callbackScheme, "moodlemobile"].contains(callback.scheme?.lowercased() ?? "") else { return }
                self.finish(.success(callback))
            }
        }
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        webView.load(navigationAction.request)
        return nil
    }
}
