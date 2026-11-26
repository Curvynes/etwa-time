import Foundation

enum HTTPError: LocalizedError, Equatable {
    case invalidURL
    case networkUnavailable
    case timedOut
    case unauthorized
    case forbidden
    case httpStatus(Int, String?)
    case decodingFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The requested URL is invalid."
        case .networkUnavailable:
            return "No internet connection. Showing locally cached data where available."
        case .timedOut:
            return "The server took too long to respond."
        case .unauthorized:
            return "Your session has expired. Please sign in again."
        case .forbidden:
            return "You do not have permission to access this resource."
        case .httpStatus(let code, let detail):
            if let detail, !detail.isEmpty {
                return "Server error (\(code)): \(detail)"
            }
            return "Server returned HTTP status \(code)."
        case .decodingFailed(let detail):
            return "Unexpected response format: \(detail)"
        case .cancelled:
            return "Request was cancelled."
        }
    }
}

/// Shared URLSession networking primitive with consistent error mapping.
final class HTTPClient: Sendable {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 60
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw HTTPError.httpStatus(0, "Non-HTTP response received.")
            }

            switch httpResponse.statusCode {
            case 200..<300:
                return (data, httpResponse)
            case 401:
                throw HTTPError.unauthorized
            case 403:
                throw HTTPError.forbidden
            default:
                let snippet = String(data: data.prefix(280), encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                throw HTTPError.httpStatus(httpResponse.statusCode, snippet)
            }
        } catch let error as HTTPError {
            throw error
        } catch is CancellationError {
            throw HTTPError.cancelled
        } catch let urlError as URLError {
            throw mapURLError(urlError)
        } catch {
            throw HTTPError.httpStatus(0, error.localizedDescription)
        }
    }

    func getData(from url: URL, headers: [String: String] = [:]) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let (data, _) = try await perform(request)
        return data
    }

    func postForm(to url: URL, parameters: [(String, String)], headers: [String: String] = [:]) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        let bodyString = parameters
            .map { key, value in
                "\(formEncode(key))=\(formEncode(value))"
            }
            .joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)

        let (data, _) = try await perform(request)
        return data
    }

    func downloadFile(from url: URL, destinationURL: URL) async throws -> URL {
        do {
            let (tempURL, response) = try await session.download(from: url)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw HTTPError.httpStatus(0, "Non-HTTP download response.")
            }
            guard (200..<300).contains(httpResponse.statusCode) else {
                if httpResponse.statusCode == 401 { throw HTTPError.unauthorized }
                if httpResponse.statusCode == 403 { throw HTTPError.forbidden }
                throw HTTPError.httpStatus(httpResponse.statusCode, nil)
            }

            let fileManager = FileManager.default
            try fileManager.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: tempURL, to: destinationURL)
            return destinationURL
        } catch let error as HTTPError {
            throw error
        } catch is CancellationError {
            throw HTTPError.cancelled
        } catch let urlError as URLError {
            throw mapURLError(urlError)
        } catch {
            throw HTTPError.httpStatus(0, error.localizedDescription)
        }
    }

    private func mapURLError(_ urlError: URLError) -> HTTPError {
        switch urlError.code {
        case .cancelled:
            return .cancelled
        case .timedOut:
            return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return .networkUnavailable
        default:
            return .httpStatus(urlError.errorCode, urlError.localizedDescription)
        }
    }

    private func formEncode(_ string: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }
}

/// Decodes JSON identifiers that an API may return as either String or Int.
struct FlexibleID: Codable, Hashable, Sendable, CustomStringConvertible {
    let rawValue: String

    var description: String { rawValue }

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let stringValue = try? container.decode(String.self) {
            self.rawValue = stringValue
        } else if let intValue = try? container.decode(Int.self) {
            self.rawValue = String(intValue)
        } else {
            throw DecodingError.typeMismatch(
                String.self,
                DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Expected String or Int ID.")
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Parses ISO 8601 timestamps (with or without fractional seconds/timezone) and `yyyy-MM-dd` date strings.
enum FlexibleDateParser {
    private static let zurichTimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current

    static func parse(_ string: String?) -> Date? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }

        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFractional.date(from: trimmed) {
            return date
        }

        let isoStandard = ISO8601DateFormatter()
        isoStandard.formatOptions = [.withInternetDateTime]
        if let date = isoStandard.date(from: trimmed) {
            return date
        }

        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
            "yyyy-MM-dd'T'HH:mm:ssZ",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd"
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zurichTimeZone

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        return nil
    }
}
