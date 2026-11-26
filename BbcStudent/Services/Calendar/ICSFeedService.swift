import Foundation

enum ICSFeedError: LocalizedError, Equatable {
    case invalidHTTPSURL
    case emptyFeed

    var errorDescription: String? {
        switch self {
        case .invalidHTTPSURL:
            return "Please enter a valid HTTPS timetable feed URL (.ics)."
        case .emptyFeed:
            return "The timetable feed returned no readable calendar data."
        }
    }
}

/// Fetches and parses an optional student-configured `.ics` timetable feed (e.g. from school/Gibb/Outlook).
final class ICSFeedService: Sendable {
    private let httpClient: HTTPClient

    init(httpClient: HTTPClient) {
        self.httpClient = httpClient
    }

    func fetchEvents(from rawURLString: String) async throws -> [ICSEvent] {
        let trimmed = rawURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            throw ICSFeedError.invalidHTTPSURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("text/calendar, text/plain, */*", forHTTPHeaderField: "Accept")
        let (data, _) = try await httpClient.perform(request)

        let rawContent = [String.Encoding.utf8, .utf16, .isoLatin1, .windowsCP1252]
            .lazy.compactMap { String(data: data, encoding: $0) }
            .first { $0.contains("BEGIN:VCALENDAR") }

        guard let rawContent else {
            throw ICSFeedError.emptyFeed
        }

        let content = rawContent.hasPrefix("\u{FEFF}") ? String(rawContent.dropFirst()) : rawContent
        guard content.contains("BEGIN:VCALENDAR") else {
            throw ICSFeedError.emptyFeed
        }

        return ICSParser.parseEvents(from: content)
    }
}
