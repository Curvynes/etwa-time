import Foundation

private struct MoodleErrorEnvelope: Decodable {
    let exception: String?
    let errorCode: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case exception
        case errorCode = "errorcode"
        case message
    }
}

/// Low-level Moodle Web Services REST client (`/webservice/rest/server.php`).
/// Explicitly inspects Moodle's HTTP-200 JSON error envelopes before decoding target DTOs.
final class MoodleAPIClient: Sendable {
    private let httpClient: HTTPClient
    private let authService: MoodleAuthService
    private let restEndpoint: URL? = URL(string: "\(MoodleAuthService.baseURL)/webservice/rest/server.php")

    init(httpClient: HTTPClient, authService: MoodleAuthService) {
        self.httpClient = httpClient
        self.authService = authService
    }

    func call<T: Decodable>(
        _ type: T.Type,
        function: String,
        arguments: [(String, String)] = []
    ) async throws -> T {
        guard let restEndpoint else {
            throw HTTPError.invalidURL
        }
        guard let session = authService.currentSession(), !session.token.isEmpty else {
            throw HTTPError.unauthorized
        }

        var params: [(String, String)] = [
            ("wstoken", session.token),
            ("wsfunction", function),
            ("moodlewsrestformat", "json")
        ]
        params.append(contentsOf: arguments)

        let data = try await httpClient.postForm(to: restEndpoint, parameters: params)
        try validateNoMoodleException(in: data)

        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw HTTPError.decodingFailed("Moodle \(function): \(error.localizedDescription)")
        }
    }

    func authenticatedFileURL(from rawURLString: String) -> URL? {
        guard let session = authService.currentSession(),
              !session.token.isEmpty,
              var components = URLComponents(string: rawURLString) else {
            return nil
        }

        var items = components.queryItems ?? []
        items.removeAll { $0.name == "token" }
        items.append(URLQueryItem(name: "token", value: session.token))
        components.queryItems = items
        return components.url
    }

    func downloadFile(from rawURLString: String, suggestedFilename: String) async throws -> URL {
        guard let downloadURL = authenticatedFileURL(from: rawURLString) else {
            throw HTTPError.invalidURL
        }

        let rawSanitized = suggestedFilename.replacingOccurrences(
            of: "[^a-zA-Z0-9._-]",
            with: "_",
            options: .regularExpression
        )
        let sanitizedName = (rawSanitized.isEmpty || rawSanitized == "." || rawSanitized == "..")
            ? "resource"
            : rawSanitized
        let cacheDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dest = cacheDir
            .appendingPathComponent("MoodleFiles", isDirectory: true)
            .appendingPathComponent(sanitizedName)

        return try await httpClient.downloadFile(from: downloadURL, destinationURL: dest)
    }

    private func validateNoMoodleException(in data: Data) throws {
        // Moodle always returns an object with `exception` or `errorcode` when a WS call fails, even on HTTP 200.
        guard let envelope = try? JSONDecoder().decode(MoodleErrorEnvelope.self, from: data),
              envelope.exception != nil || envelope.errorCode != nil else {
            return
        }

        let code = (envelope.errorCode ?? "").lowercased()
        let message = envelope.message ?? envelope.exception ?? "Moodle Web Service error."

        switch code {
        case "invalidtoken", "expiredtoken", "invalidlogin", "usernotconfirmed":
            throw HTTPError.unauthorized
        case "accessexception", "nopermission":
            throw HTTPError.forbidden
        default:
            throw HTTPError.httpStatus(400, message)
        }
    }
}
