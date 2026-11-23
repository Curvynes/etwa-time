import Foundation

/// Authenticated REST client for `https://api.extranet.bbcag.ch` with automatic Bearer injection and single-retry 401 refresh.
final class ExtranetAPIClient: Sendable {
    private let httpClient: HTTPClient
    private let authService: ExtranetAuthService
    private let decoder: JSONDecoder

    init(httpClient: HTTPClient, authService: ExtranetAuthService) {
        self.httpClient = httpClient
        self.authService = authService
        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
        self.decoder = jsonDecoder
    }

    func get<T: Decodable>(_ type: T.Type, path: String, queryItems: [URLQueryItem] = []) async throws -> T {
        let baseURL = await authService.currentConfig().apiBaseUrl
        guard var components = URLComponents(string: baseURL + path) else {
            throw HTTPError.invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw HTTPError.invalidURL
        }

        let token = try await authService.validAccessToken()
        do {
            let data = try await httpClient.getData(
                from: url,
                headers: ["Authorization": "Bearer \(token)"]
            )
            return try decode(type, from: data)
        } catch HTTPError.unauthorized {
            let refreshed = try await authService.refreshAccessToken()
            let retryData = try await httpClient.getData(
                from: url,
                headers: ["Authorization": "Bearer \(refreshed.accessToken)"]
            )
            return try decode(type, from: retryData)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }
}
