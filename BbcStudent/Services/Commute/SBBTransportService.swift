import Foundation

/// Client for the public Swiss public transport API (`https://transport.opendata.ch/v1/`).
final class SBBTransportService: Sendable {
    private let httpClient: HTTPClient

    init(httpClient: HTTPClient) {
        self.httpClient = httpClient
    }

    func searchStations(query: String) async throws -> [SBBStation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var components = URLComponents(string: "https://transport.opendata.ch/v1/locations")
        components?.queryItems = [
            URLQueryItem(name: "query", value: trimmed),
            URLQueryItem(name: "type", value: "station")
        ]
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(from: url)
        do {
            let decoded = try JSONDecoder().decode(SBBLocationsResponse.self, from: data)
            return decoded.stations
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }

    func fetchConnections(
        from: String,
        to: String,
        time: String? = nil,
        isArrivalTime: Bool = true,
        limit: Int = 5,
        now: Date = Date()
    ) async throws -> [SBBConnection] {
        let fromTrimmed = from.trimmingCharacters(in: .whitespacesAndNewlines)
        let toTrimmed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromTrimmed.isEmpty, !toTrimmed.isEmpty else { return [] }

        let cleanTime = time?.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetDate = Self.targetZurichDateString(forTargetHHmm: cleanTime, now: now)

        var queryItems = [
            URLQueryItem(name: "from", value: fromTrimmed),
            URLQueryItem(name: "to", value: toTrimmed),
            URLQueryItem(name: "date", value: targetDate),
            URLQueryItem(name: "limit", value: "\(max(1, min(6, limit)))")
        ]

        if let cleanTime, !cleanTime.isEmpty {
            queryItems.append(URLQueryItem(name: "time", value: cleanTime))
            queryItems.append(URLQueryItem(name: "isArrivalTime", value: isArrivalTime ? "1" : "0"))
        }

        var components = URLComponents(string: "https://transport.opendata.ch/v1/connections")
        components?.queryItems = queryItems
        guard let url = components?.url else { throw HTTPError.invalidURL }

        let data = try await httpClient.getData(from: url)
        do {
            let decoded = try JSONDecoder().decode(SBBConnectionsResponse.self, from: data)
            if let cleanTime, !cleanTime.isEmpty {
                if isArrivalTime {
                    return Self.filterArrivingBy(connections: decoded.connections, targetHHmm: cleanTime)
                }
                return Self.filterDepartingFrom(connections: decoded.connections, targetHHmm: cleanTime)
            }
            return decoded.connections
        } catch {
            throw HTTPError.decodingFailed(error.localizedDescription)
        }
    }

    func fetchConnections(
        from: String,
        to: String,
        arrivalTime: String?,
        limit: Int = 5,
        now: Date = Date()
    ) async throws -> [SBBConnection] {
        try await fetchConnections(
            from: from,
            to: to,
            time: arrivalTime,
            isArrivalTime: true,
            limit: limit,
            now: now
        )
    }

    /// Computes the Zurich target `YYYY-MM-DD` date string for SBB queries.
    /// Rolls forward to the next day when a configured target time has already passed today by more than `graceMinutes` (default 15).
    static func targetZurichDateString(
        forTargetHHmm targetHHmm: String?,
        now: Date = Date(),
        timeZone: TimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current,
        graceMinutes: Int = 15
    ) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var targetDay = calendar.startOfDay(for: now)
        if let targetHHmm, let targetMins = minutesSinceMidnight(fromHHmm: targetHHmm) {
            let comps = calendar.dateComponents([.hour, .minute], from: now)
            let nowMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            if nowMins - targetMins > graceMinutes {
                targetDay = calendar.date(byAdding: .day, value: 1, to: targetDay) ?? targetDay
            }
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: targetDay)
    }

    /// Filters connections arriving on or before `targetHHmm` in `timeZone`,
    /// ranked so the latest on-time arrival closest to `targetHHmm` appears first.
    static func filterArrivingBy(
        connections: [SBBConnection],
        targetHHmm: String,
        timeZone: TimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
    ) -> [SBBConnection] {
        filterConnections(
            connections,
            targetHHmm: targetHHmm,
            timeZone: timeZone,
            dateForConnection: { $0.to.arrivalDate },
            predicate: { arrMins, targetMins in arrMins <= targetMins },
            sortOrder: { lhsMins, rhsMins in lhsMins > rhsMins }
        )
    }

    /// Filters connections departing on or after `targetHHmm` in `timeZone`,
    /// ranked so the earliest departure appears first.
    static func filterDepartingFrom(
        connections: [SBBConnection],
        targetHHmm: String,
        timeZone: TimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
    ) -> [SBBConnection] {
        filterConnections(
            connections,
            targetHHmm: targetHHmm,
            timeZone: timeZone,
            dateForConnection: { $0.from.departureDate },
            predicate: { depMins, targetMins in depMins >= targetMins },
            sortOrder: { lhsMins, rhsMins in lhsMins < rhsMins }
        )
    }

    private static func filterConnections(
        _ connections: [SBBConnection],
        targetHHmm: String,
        timeZone: TimeZone,
        dateForConnection: (SBBConnection) -> Date?,
        predicate: (Int, Int) -> Bool,
        sortOrder: (Int, Int) -> Bool
    ) -> [SBBConnection] {
        guard let targetMins = minutesSinceMidnight(fromHHmm: targetHHmm) else {
            return connections
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let eligible: [(index: Int, mins: Int, connection: SBBConnection)] = connections
            .enumerated()
            .compactMap { index, connection in
                guard let date = dateForConnection(connection) else { return nil }
                let components = calendar.dateComponents([.hour, .minute], from: date)
                guard let hour = components.hour, let minute = components.minute else { return nil }
                let mins = hour * 60 + minute
                guard predicate(mins, targetMins) else { return nil }
                return (index: index, mins: mins, connection: connection)
            }

        return eligible
            .sorted { lhs, rhs in
                if lhs.mins != rhs.mins {
                    return sortOrder(lhs.mins, rhs.mins)
                }
                return lhs.index < rhs.index
            }
            .map(\.connection)
    }

    private static func minutesSinceMidnight(fromHHmm value: String) -> Int? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0..<24).contains(hour),
              (0..<60).contains(minute) else {
            return nil
        }
        return hour * 60 + minute
    }
}
