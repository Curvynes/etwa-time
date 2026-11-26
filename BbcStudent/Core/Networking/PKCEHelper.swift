import CryptoKit
import Foundation
import Security

/// PKCE (RFC 7636) code verifier/challenge pair and cryptographic helpers for OAuth 2.0 and Moodle SSO.
struct PKCEPair: Sendable, Equatable {
    let codeVerifier: String
    let codeChallenge: String
    let method: String = "S256"

    static func generate() throws -> PKCEPair {
        let verifierBytes = try randomBytes(count: 32)
        let verifier = base64URLEncode(verifierBytes)
        let challenge = sha256Base64URL(verifier)
        return PKCEPair(codeVerifier: verifier, codeChallenge: challenge)
    }

    static func sha256Base64URL(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return base64URLEncode(Data(digest))
    }

    static func randomState(byteCount: Int = 24) -> String {
        guard byteCount > 0 else {
            return UUID().uuidString.replacingOccurrences(of: "-", with: "")
        }
        if let bytes = try? randomBytes(count: byteCount) {
            return base64URLEncode(bytes)
        }
        return UUID().uuidString.replacingOccurrences(of: "-", with: "")
    }

    static func randomPassport() -> String {
        String(Int.random(in: 100_000_000...999_999_999))
    }

    /// Computes lowercase hexadecimal MD5 digest required by Moodle's official `tool_mobile/launch.php` signature check.
    static func md5Hex(_ input: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func randomBytes(count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return Data(bytes)
    }
}
