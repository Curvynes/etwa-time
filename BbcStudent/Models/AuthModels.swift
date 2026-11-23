import Foundation

/// Connection status for an independent BBCAG platform integration.
enum PlatformConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected(accountLabel: String)
    case sessionExpired
    case error(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var accountLabel: String? {
        if case .connected(let label) = self { return label }
        return nil
    }
}

/// Decoded JWT payload claims from the Extranet OAuth 2.0 access token.
struct ExtranetJWTClaims: Equatable, Sendable {
    let subject: String?
    let extranetPersonID: String?
    let email: String?
    let name: String?
    let expiresAt: Date?

    static func parse(from jwt: String) -> ExtranetJWTClaims? {
        let segments = jwt.split(separator: ".")
        guard segments.count >= 2 else { return nil }

        var base64 = String(segments[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }

        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let subject = json["sub"] as? String
        let personID: String?
        if let str = json["extra_person"] as? String {
            personID = str
        } else if let num = json["extra_person"] as? Int {
            personID = String(num)
        } else {
            personID = nil
        }

        let expDate: Date?
        if let exp = json["exp"] as? TimeInterval {
            expDate = Date(timeIntervalSince1970: exp)
        } else {
            expDate = nil
        }

        return ExtranetJWTClaims(
            subject: subject,
            extranetPersonID: personID,
            email: json["email"] as? String,
            name: json["name"] as? String ?? json["preferred_username"] as? String,
            expiresAt: expDate
        )
    }
}

/// OAuth 2.0 token bundle persisted in the iOS Keychain for BBCAG Extranet.
struct ExtranetToken: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let idToken: String?
    let tokenType: String
    let scope: String?
    let expiresAt: Date

    var claims: ExtranetJWTClaims? {
        ExtranetJWTClaims.parse(from: accessToken)
    }

    var personID: String? {
        claims?.extranetPersonID
    }

    func isExpiringSoon(within leeway: TimeInterval = 60, now: Date = Date()) -> Bool {
        now.addingTimeInterval(leeway) >= expiresAt
    }
}

/// Moodle Web Services session persisted in the iOS Keychain.
struct MoodleSession: Codable, Equatable, Sendable {
    let token: String
    let privateToken: String?
    let userID: Int?
    let username: String?
    let fullName: String?
    let siteName: String?

    var displayLabel: String {
        if let fullName, !fullName.isEmpty { return fullName }
        if let username, !username.isEmpty { return username }
        return "Moodle Account"
    }
}
