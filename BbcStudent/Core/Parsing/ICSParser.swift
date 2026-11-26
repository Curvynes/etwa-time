import Foundation

/// Parsed representation of an RFC 5545 `VEVENT` extracted from an `.ics` school timetable feed.
struct ICSEvent: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let title: String
    let location: String?
    let notes: String?
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let isCancelled: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case location
        case notes
        case startDate
        case endDate
        case isAllDay
        case isCancelled
    }

    init(
        id: String,
        title: String,
        location: String?,
        notes: String?,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        isCancelled: Bool = false
    ) {
        self.id = id
        self.title = title
        self.location = location
        self.notes = notes
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.isCancelled = isCancelled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.location = try container.decodeIfPresent(String.self, forKey: .location)
        self.notes = try container.decodeIfPresent(String.self, forKey: .notes)
        self.startDate = try container.decode(Date.self, forKey: .startDate)
        self.endDate = try container.decode(Date.self, forKey: .endDate)
        self.isAllDay = try container.decode(Bool.self, forKey: .isAllDay)
        self.isCancelled = (try? container.decodeIfPresent(Bool.self, forKey: .isCancelled)) ?? false
    }
}

/// Pure-Swift RFC 5545 iCalendar (`.ics`) parser supporting line unfolding, timezones, all-day events, and weekly recurrence rules.
enum ICSParser {
    private static let zurichTimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current

    static func parseEvents(
        from content: String,
        windowStart: Date = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date(),
        windowEnd: Date = Calendar.current.date(byAdding: .day, value: 90, to: Date()) ?? Date()
    ) -> [ICSEvent] {
        let lines = unfoldLines(content)
        var events: [ICSEvent] = []
        var inEvent = false
        var properties: [(name: String, params: [String: String], value: String)] = []

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "BEGIN:VEVENT" {
                inEvent = true
                properties = []
                continue
            }
            if trimmed == "END:VEVENT" {
                if inEvent {
                    events.append(contentsOf: buildEvents(from: properties, windowStart: windowStart, windowEnd: windowEnd))
                }
                inEvent = false
                properties = []
                continue
            }
            if inEvent, let parsed = parseContentLine(trimmed) {
                properties.append(parsed)
            }
        }

        return events.sorted { $0.startDate < $1.startDate }
    }

    private static func unfoldLines(_ content: String) -> [String] {
        let withoutBOM = content.hasPrefix("\u{FEFF}") ? String(content.dropFirst()) : content
        let normalized = withoutBOM
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var unfolded: [String] = []
        for rawLine in normalized.components(separatedBy: "\n") {
            if rawLine.hasPrefix(" ") || rawLine.hasPrefix("\t") {
                if !unfolded.isEmpty {
                    unfolded[unfolded.count - 1] += String(rawLine.dropFirst())
                }
            } else {
                unfolded.append(rawLine)
            }
        }
        return unfolded
    }

    private static func parseContentLine(_ line: String) -> (name: String, params: [String: String], value: String)? {
        guard let colonIndex = line.firstIndex(of: ":") else { return nil }
        let header = String(line[..<colonIndex])
        let value = String(line[line.index(after: colonIndex)...])
        let parts = header.components(separatedBy: ";")
        guard let name = parts.first?.uppercased(), !name.isEmpty else { return nil }

        var params: [String: String] = [:]
        for part in parts.dropFirst() {
            let kv = part.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 {
                params[kv[0].uppercased()] = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return (name, params, value)
    }

    private static func buildEvents(
        from props: [(name: String, params: [String: String], value: String)],
        windowStart: Date,
        windowEnd: Date
    ) -> [ICSEvent] {
        var uid = UUID().uuidString
        var summary = ""
        var location: String?
        var description: String?
        var status: String?
        var dtStartProp: (params: [String: String], value: String)?
        var dtEndProp: (params: [String: String], value: String)?
        var rrule: String?
        var exdates: Set<Date> = []

        for prop in props {
            switch prop.name {
            case "UID":
                let trimmedUID = prop.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedUID.isEmpty {
                    uid = trimmedUID
                }
            case "SUMMARY":
                summary = unescapeICSText(prop.value)
            case "LOCATION":
                let cleaned = unescapeICSText(prop.value)
                location = cleaned.isEmpty ? nil : cleaned
            case "DESCRIPTION":
                let cleaned = unescapeICSText(prop.value)
                description = cleaned.isEmpty ? nil : cleaned
            case "STATUS":
                status = prop.value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            case "DTSTART":
                dtStartProp = (prop.params, prop.value)
            case "DTEND":
                dtEndProp = (prop.params, prop.value)
            case "RRULE":
                rrule = prop.value
            case "EXDATE":
                for token in prop.value.split(separator: ",") {
                    if let parsed = parseICSDate(String(token), params: prop.params) {
                        exdates.insert(parsed.date)
                    }
                }
            default:
                break
            }
        }

        guard let dtStartProp,
              let parsedStart = parseICSDate(dtStartProp.value, params: dtStartProp.params),
              !summary.isEmpty else {
            return []
        }

        let startDate = parsedStart.date
        let isAllDay = parsedStart.isAllDay
        let isCancelled = detectCancelled(status: status, summary: summary, description: description)
        let endDate: Date
        if let dtEndProp, let parsedEnd = parseICSDate(dtEndProp.value, params: dtEndProp.params) {
            endDate = max(parsedEnd.date, startDate)
        } else if isAllDay {
            var zurichCalendar = Calendar(identifier: .gregorian)
            zurichCalendar.timeZone = zurichTimeZone
            endDate = zurichCalendar.date(byAdding: .day, value: 1, to: startDate) ?? startDate
        } else {
            endDate = startDate.addingTimeInterval(3600)
        }

        let duration = endDate.timeIntervalSince(startDate)

        guard let rrule else {
            if endDate < windowStart || startDate > windowEnd {
                return []
            }
            return [
                ICSEvent(
                    id: uid,
                    title: summary,
                    location: location,
                    notes: description,
                    startDate: startDate,
                    endDate: endDate,
                    isAllDay: isAllDay,
                    isCancelled: isCancelled
                )
            ]
        }

        let occurrences = expandWeeklyRule(
            rrule,
            dtStart: startDate,
            windowStart: windowStart,
            windowEnd: windowEnd
        )

        return occurrences.enumerated().compactMap { _, occurrenceStart in
            if exdates.contains(occurrenceStart) {
                return nil
            }
            let occurrenceEnd = occurrenceStart.addingTimeInterval(duration)
            let stamp = Int(occurrenceStart.timeIntervalSince1970)
            return ICSEvent(
                id: "\(uid)_\(stamp)",
                title: summary,
                location: location,
                notes: description,
                startDate: occurrenceStart,
                endDate: occurrenceEnd,
                isAllDay: isAllDay,
                isCancelled: isCancelled
            )
        }
    }

    private static let cancellationKeywords: [String] = [
        "ausfall",
        "entfällt",
        "fällt aus",
        "abgesagt",
        "cancelled"
    ]

    private static func detectCancelled(status: String?, summary: String, description: String?) -> Bool {
        if let status, status == "CANCELLED" || status == "CANCELED" {
            return true
        }
        let combined = "\(summary) \(description ?? "")".lowercased()
        return cancellationKeywords.contains { combined.contains($0) }
    }

    private static func parseICSDate(_ raw: String, params: [String: String]) -> (date: Date, isAllDay: Bool)? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let isDateOnly = params["VALUE"]?.uppercased() == "DATE" || (value.count == 8 && !value.contains("T"))

        let tz: TimeZone
        if value.hasSuffix("Z") {
            tz = TimeZone(secondsFromGMT: 0) ?? .gmt
        } else if let tzid = params["TZID"] {
            if tzid.uppercased() == "UTC" || tzid.uppercased() == "COORDINATED UNIVERSAL TIME" {
                tz = TimeZone(secondsFromGMT: 0) ?? .gmt
            } else {
                tz = TimeZone(identifier: tzid) ?? zurichTimeZone
            }
        } else {
            tz = zurichTimeZone
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = tz

        if isDateOnly {
            formatter.dateFormat = "yyyyMMdd"
            guard let date = formatter.date(from: String(value.prefix(8))) else { return nil }
            return (date, true)
        }

        let stripped = value.hasSuffix("Z") ? String(value.dropLast()) : value
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        if let date = formatter.date(from: stripped) {
            return (date, false)
        }
        return nil
    }

    private static func expandWeeklyRule(
        _ rrule: String,
        dtStart: Date,
        windowStart: Date,
        windowEnd: Date
    ) -> [Date] {
        var ruleParts: [String: String] = [:]
        for item in rrule.split(separator: ";") {
            let kv = item.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 {
                ruleParts[kv[0].uppercased()] = kv[1].uppercased()
            }
        }

        guard ruleParts["FREQ"] == "WEEKLY" else {
            return (dtStart >= windowStart && dtStart <= windowEnd) ? [dtStart] : []
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTimeZone
        calendar.firstWeekday = 2

        let interval = max(1, Int(ruleParts["INTERVAL"] ?? "1") ?? 1)
        let maxCount = Int(ruleParts["COUNT"] ?? "") ?? 500
        let untilDate: Date? = ruleParts["UNTIL"].flatMap { parseICSDate($0, params: [:])?.date }

        let byDayMap: [String: Int] = [
            "SU": 1, "MO": 2, "TU": 3, "WE": 4, "TH": 5, "FR": 6, "SA": 7
        ]
        let targetWeekdays: [Int]
        if let byDay = ruleParts["BYDAY"] {
            let mapped = byDay.split(separator: ",").compactMap { byDayMap[String($0.suffix(2))] }
            targetWeekdays = mapped.isEmpty ? [calendar.component(.weekday, from: dtStart)] : mapped
        } else {
            targetWeekdays = [calendar.component(.weekday, from: dtStart)]
        }

        let timeComponents = calendar.dateComponents([.hour, .minute, .second], from: dtStart)
        guard let startWeekStart = calendar.dateInterval(of: .weekOfYear, for: dtStart)?.start else {
            return []
        }

        var results: [Date] = []
        var totalGenerated = 0
        var weekOffset = 0
        let hardEnd = min(untilDate ?? windowEnd, windowEnd)

        while true {
            guard let weekBase = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: startWeekStart) else {
                break
            }
            if weekBase > hardEnd {
                break
            }

            for dayOffset in 0..<7 {
                guard let day = calendar.date(byAdding: .day, value: dayOffset, to: weekBase) else { continue }
                let weekday = calendar.component(.weekday, from: day)
                guard targetWeekdays.contains(weekday) else { continue }

                var comps = calendar.dateComponents([.year, .month, .day], from: day)
                comps.hour = timeComponents.hour
                comps.minute = timeComponents.minute
                comps.second = timeComponents.second
                guard let candidate = calendar.date(from: comps) else { continue }

                if candidate < dtStart { continue }
                if let untilDate, candidate > untilDate { return results }
                if totalGenerated >= maxCount { return results }

                totalGenerated += 1
                if candidate >= windowStart && candidate <= windowEnd {
                    results.append(candidate)
                }
            }

            weekOffset += interval
            if weekOffset > 260 { break }
        }

        return results
    }

    private static func unescapeICSText(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
