import AuthenticationServices
import Foundation
import UIKit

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

/// Manages BBCAG Moodle authentication via Moodle Mobile SSO (`ASWebAuthenticationSession` + Office 365 OIDC)
/// and local Moodle token exchange (`/login/token.php`).
final class MoodleAuthService: @unchecked Sendable {
    static let baseURL = "https://moodle.bbcag.ch"
    static let urlScheme = "bbcstudent"
    private static let keychainKey = "moodle.ws.session"

    private let httpClient: HTTPClient
    private let keychain: KeychainStoring
    @MainActor private var activeAuthSession: ASWebAuthenticationSession?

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

    /// Initiates Moodle's official Mobile SSO launch flow using `ASWebAuthenticationSession`.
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

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: launchURL,
                callbackURLScheme: Self.urlScheme
            ) { [weak self] url, error in
                Task { @MainActor in
                    self?.activeAuthSession = nil
                }
                if let asError = error as? ASWebAuthenticationSessionError,
                   asError.code == .canceledLogin {
                    continuation.resume(throwing: MoodleAuthError.userCancelled)
                    return
                }
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: MoodleAuthError.invalidCallbackURL)
                    return
                }
                continuation.resume(returning: url)
            }
            session.presentationContextProvider = PresentationAnchorProvider.shared
            session.prefersEphemeralWebBrowserSession = false
            self.activeAuthSession = session
            session.start()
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
        siteURL: String = Self.baseURL
    ) throws -> (token: String, privateToken: String?) {
        let rawEncoded: String?
        let absolute = url.absoluteString

        if let range = absolute.range(of: "token=") {
            rawEncoded = String(absolute[range.upperBound...])
                .components(separatedBy: "&")
                .first?
                .removingPercentEncoding
        } else if url.host == "token", !url.path.isEmpty {
            rawEncoded = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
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

@MainActor
private final class PresentationAnchorProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PresentationAnchorProvider()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let keyWindow = scene.windows.first(where: { $0.isKeyWindow }) {
                return keyWindow
            }
        }
        if let firstWindow = scenes.first?.windows.first {
            return firstWindow
        }
        return ASPresentationAnchor()
    }
}
