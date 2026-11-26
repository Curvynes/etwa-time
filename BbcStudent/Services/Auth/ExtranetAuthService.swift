import Foundation
import SwiftUI
import WebKit

/// Verified BBCAG Extranet runtime configuration (`https://extranet.bbcag.ch/assets/config/config.json`).
struct ExtranetConfig: Codable, Equatable, Sendable {
    let authProvider: String
    let apiBaseUrl: String
    let clientId: String
    let legacyFrontendUrl: String
    let accountFrontendUrl: String
    let host: String

    static let `default` = ExtranetConfig(
        authProvider: "https://api.extranet.bbcag.ch",
        apiBaseUrl: "https://api.extranet.bbcag.ch",
        clientId: "7R6bulmurfMbXsYQUdOKa1Hg9Z3I5QNq",
        legacyFrontendUrl: "https://legacy.extranet.bbcag.ch",
        accountFrontendUrl: "https://account.bbcag.ch",
        host: "https://extranet.bbcag.ch"
    )

    var authorizeEndpoint: URL? { URL(string: authProvider + "/oauth/auth") }
    var tokenEndpoint: URL? { URL(string: authProvider + "/oauth/token") }
    var logoutEndpoint: URL? { URL(string: authProvider + "/oauth/logout") }
}

struct ExtranetAuthorizationRequest: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    let pkce: PKCEPair
    let state: String
    let redirectURI: String
}

enum ExtranetAuthError: LocalizedError, Equatable {
    case invalidConfiguration
    case missingAuthorizationCode
    case stateMismatch
    case missingRefreshToken
    case authorizationRejected(String)
    case tokenExchangeFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Extranet OAuth configuration is invalid."
        case .missingAuthorizationCode:
            return "Extranet login did not return an authorization code."
        case .stateMismatch:
            return "Extranet OAuth state verification failed. Please try signing in again."
        case .missingRefreshToken:
            return "Your Extranet session expired and cannot be refreshed automatically. Please sign in again."
        case .authorizationRejected(let message):
            return "Extranet sign-in error: \(message)"
        case .tokenExchangeFailed(let message):
            return "Extranet token exchange failed: \(message)"
        }
    }
}

private struct OAuthTokenResponseDTO: Decodable {
    let accessToken: String
    let refreshToken: String?
    let idToken: String?
    let tokenType: String?
    let expiresIn: TimeInterval?
    let scope: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case idToken = "id_token"
        case tokenType = "token_type"
        case expiresIn = "expires_in"
        case scope
    }
}

private struct OAuthErrorDTO: Decodable {
    let error: String?
    let errorDescription: String?

    enum CodingKeys: String, CodingKey {
        case error
        case errorDescription = "error_description"
    }
}

/// Manages BBCAG Extranet OAuth 2.0 Authorization Code + PKCE (S256) authentication and serialized token refresh.
actor ExtranetAuthService {
    private static let keychainKey = "extranet.oauth.token"

    private let httpClient: HTTPClient
    private let keychain: KeychainStoring
    private var config: ExtranetConfig = .default
    private var cachedToken: ExtranetToken?
    private var activeRefreshTask: Task<ExtranetToken, Error>?

    init(httpClient: HTTPClient, keychain: KeychainStoring) {
        self.httpClient = httpClient
        self.keychain = keychain
        self.cachedToken = try? keychain.loadCodable(ExtranetToken.self, for: Self.keychainKey)
    }

    func currentConfig() -> ExtranetConfig {
        config
    }

    func refreshRuntimeConfigIfPossible() async {
        guard let url = URL(string: "https://extranet.bbcag.ch/assets/config/config.json") else { return }
        guard let data = try? await httpClient.getData(from: url),
              let loaded = try? JSONDecoder().decode(ExtranetConfig.self, from: data),
              loaded.authorizeEndpoint?.scheme?.lowercased() == "https",
              loaded.tokenEndpoint?.scheme?.lowercased() == "https",
              URL(string: loaded.apiBaseUrl)?.scheme?.lowercased() == "https",
              !loaded.clientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !loaded.host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        self.config = loaded
    }

    func currentToken() -> ExtranetToken? {
        if cachedToken == nil {
            cachedToken = try? keychain.loadCodable(ExtranetToken.self, for: Self.keychainKey)
        }
        return cachedToken
    }

    func buildAuthorizationRequest() throws -> ExtranetAuthorizationRequest {
        let pkce = try PKCEPair.generate()
        let state = PKCEPair.randomState()
        guard let endpoint = config.authorizeEndpoint,
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw ExtranetAuthError.invalidConfiguration
        }

        // Verified against api.extranet.bbcag.ch: only the official host redirect URI is whitelisted.
        let redirectURI = config.host
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: config.clientId),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: "openid profile"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: pkce.method)
        ]

        guard let url = components.url else {
            throw ExtranetAuthError.invalidConfiguration
        }
        return ExtranetAuthorizationRequest(url: url, pkce: pkce, state: state, redirectURI: redirectURI)
    }

    func exchangeAuthorizationCode(
        _ code: String,
        receivedState: String?,
        request: ExtranetAuthorizationRequest
    ) async throws -> ExtranetToken {
        guard receivedState == request.state else {
            throw ExtranetAuthError.stateMismatch
        }
        guard let tokenURL = config.tokenEndpoint else {
            throw ExtranetAuthError.invalidConfiguration
        }

        let params: [(String, String)] = [
            ("grant_type", "authorization_code"),
            ("client_id", config.clientId),
            ("code", code),
            ("redirect_uri", request.redirectURI),
            ("code_verifier", request.pkce.codeVerifier)
        ]

        let token = try await requestToken(from: tokenURL, parameters: params, previousRefreshToken: nil)
        try Task.checkCancellation()
        persistToken(token)
        return token
    }

    func validAccessToken() async throws -> String {
        guard let token = currentToken() else {
            throw HTTPError.unauthorized
        }
        if !token.isExpiringSoon() {
            return token.accessToken
        }
        let refreshed = try await refreshAccessToken()
        return refreshed.accessToken
    }

    func refreshAccessTokenIfNeeded(failingToken: String) async throws -> ExtranetToken {
        if let existing = currentToken(),
           existing.accessToken != failingToken,
           !existing.isExpiringSoon() {
            return existing
        }
        return try await refreshAccessToken()
    }

    func refreshAccessToken() async throws -> ExtranetToken {
        if let activeRefreshTask {
            return try await activeRefreshTask.value
        }

        let task = Task<ExtranetToken, Error> {
            defer { self.activeRefreshTask = nil }
            guard let existing = self.currentToken(),
                  let refreshToken = existing.refreshToken, !refreshToken.isEmpty else {
                throw ExtranetAuthError.missingRefreshToken
            }
            guard let tokenURL = self.config.tokenEndpoint else {
                throw ExtranetAuthError.invalidConfiguration
            }

            let params: [(String, String)] = [
                ("grant_type", "refresh_token"),
                ("client_id", self.config.clientId),
                ("refresh_token", refreshToken)
            ]

            let updated = try await self.requestToken(
                from: tokenURL,
                parameters: params,
                previousRefreshToken: refreshToken
            )
            // Do not persist if logout() cancelled the refresh while the network call was in flight.
            try Task.checkCancellation()
            guard self.currentToken() != nil else {
                throw HTTPError.unauthorized
            }
            self.persistToken(updated)
            return updated
        }

        self.activeRefreshTask = task
        return try await task.value
    }

    func logout() async {
        activeRefreshTask?.cancel()
        activeRefreshTask = nil
        cachedToken = nil
        try? keychain.deleteValue(for: Self.keychainKey)
        await clearExtranetWebCookies()
    }

    private func requestToken(
        from url: URL,
        parameters: [(String, String)],
        previousRefreshToken: String?
    ) async throws -> ExtranetToken {
        let data: Data
        do {
            data = try await httpClient.postForm(to: url, parameters: parameters)
        } catch HTTPError.httpStatus(let code, let snippet) where code == 400 || code == 401 {
            if let snippetData = snippet?.data(using: .utf8),
               let oauthErr = try? JSONDecoder().decode(OAuthErrorDTO.self, from: snippetData) {
                if oauthErr.error == "invalid_grant" {
                    throw HTTPError.unauthorized
                }
                throw ExtranetAuthError.tokenExchangeFailed(oauthErr.errorDescription ?? oauthErr.error ?? "HTTP \(code)")
            }
            if code == 401 {
                throw HTTPError.unauthorized
            }
            throw ExtranetAuthError.tokenExchangeFailed(snippet ?? "HTTP \(code)")
        }

        let dto = try JSONDecoder().decode(OAuthTokenResponseDTO.self, from: data)
        let jwtExp = ExtranetJWTClaims.parse(from: dto.accessToken)?.expiresAt
        let expiresAt = jwtExp ?? Date().addingTimeInterval(dto.expiresIn ?? 300)

        return ExtranetToken(
            accessToken: dto.accessToken,
            refreshToken: dto.refreshToken ?? previousRefreshToken,
            idToken: dto.idToken,
            tokenType: dto.tokenType ?? "Bearer",
            scope: dto.scope,
            expiresAt: expiresAt
        )
    }

    private func persistToken(_ token: ExtranetToken) {
        cachedToken = token
        try? keychain.saveCodable(token, for: Self.keychainKey)
    }

    @MainActor
    private func clearExtranetWebCookies() async {
        let store = WKWebsiteDataStore.default()
        let cookies = await store.httpCookieStore.allCookies()
        for cookie in cookies where cookie.domain.lowercased().contains("bbcag.ch") {
            await store.httpCookieStore.deleteCookie(cookie)
        }
        let records = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
        let bbcRecords = records.filter { $0.displayName.lowercased().contains("bbcag.ch") }
        if !bbcRecords.isEmpty {
            await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: bbcRecords)
        }
    }
}

/// Interactive WKWebView wrapper for BBCAG Extranet OAuth 2.0 + PKCE login.
/// Loads the official `account.bbcag.ch` flow untouched (preserving MFA/passkeys) and captures only the final `?code=` redirect.
struct ExtranetOAuthWebView: UIViewRepresentable {
    let request: ExtranetAuthorizationRequest
    let onCallback: @MainActor (Result<(code: String, state: String?), Error>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(expectedHost: URL(string: request.redirectURI)?.host ?? "extranet.bbcag.ch", onCallback: onCallback)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.load(URLRequest(url: request.url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.stopLoading()
        uiView.navigationDelegate = nil
        uiView.uiDelegate = nil
        uiView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let expectedHost: String
        private let onCallback: @MainActor (Result<(code: String, state: String?), Error>) -> Void
        private var didComplete = false

        init(expectedHost: String, onCallback: @MainActor @escaping (Result<(code: String, state: String?), Error>) -> Void) {
            self.expectedHost = expectedHost
            self.onCallback = onCallback
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard !didComplete else {
                decisionHandler(.cancel)
                return
            }
            guard let url = navigationAction.request.url,
                  url.host?.lowercased() == expectedHost.lowercased(),
                  let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let items = components.queryItems else {
                decisionHandler(.allow)
                return
            }

            if let error = items.first(where: { $0.name == "error" })?.value {
                didComplete = true
                let description = items.first(where: { $0.name == "error_description" })?.value ?? error
                decisionHandler(.cancel)
                Task { @MainActor in
                    onCallback(.failure(ExtranetAuthError.authorizationRejected(description)))
                }
                return
            }

            if let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty {
                didComplete = true
                let state = items.first(where: { $0.name == "state" })?.value
                decisionHandler(.cancel)
                Task { @MainActor in
                    onCallback(.success((code, state)))
                }
                return
            }

            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleLoadError(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleLoadError(error)
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                webView.load(URLRequest(url: url))
            }
            return nil
        }

        private func handleLoadError(_ error: Error) {
            let nsError = error as NSError
            if didComplete || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
                || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102) {
                return
            }
            didComplete = true
            Task { @MainActor in
                onCallback(.failure(error))
            }
        }
    }
}
