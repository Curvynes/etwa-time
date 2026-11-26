import CryptoKit
import Foundation

enum TAMWebSection: String, Sendable {
    case home
    case stundenplan
    case grades
}

struct TAMSyncPayload: Sendable, Equatable {
    let events: [ICSEvent]
    let grades: [ExtranetGrade]
    let discoveredICSURL: String?
    let schoolSlug: String?

    init(
        events: [ICSEvent] = [],
        grades: [ExtranetGrade] = [],
        discoveredICSURL: String? = nil,
        schoolSlug: String? = nil
    ) {
        self.events = events
        self.grades = grades
        self.discoveredICSURL = discoveredICSURL
        self.schoolSlug = schoolSlug
    }
}

/// Manages TAM Sek II school portal URLs (`https://intranet.tam.ch/<slug>/`), personal `.ics` timetable feeds,
/// authenticated `WKWebView` post-login timetable/grade extraction, and portal access.
final class TAMIntranetService: Sendable {
    static let supportsPublicGradesAPI = false

    private static let zurichTimeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
    private static let cancellationKeywords: [String] = [
        "ausfall",
        "entfällt",
        "entfaellt",
        "fällt aus",
        "faellt aus",
        "abgesagt",
        "storniert",
        "cancelled",
        "canceled"
    ]

    private let icsFeedService: ICSFeedService

    init(icsFeedService: ICSFeedService) {
        self.icsFeedService = icsFeedService
    }

    static func normalizeSlug(_ rawSlug: String) -> String {
        TAMSchoolCatalog.normalizedSlug(rawSlug)
    }

    static func school(forSlug slug: String) -> TAMSchool {
        TAMSchoolCatalog.school(forSlug: slug)
    }

    static func portalURL(schoolSlug: String, section: TAMWebSection = .home) -> URL? {
        let normalized = normalizeSlug(schoolSlug)
        switch section {
        case .home, .stundenplan, .grades:
            return URL(string: "https://intranet.tam.ch/\(normalized)/")
        }
    }

    /// Returns the expected personal `.ics` subscription pattern for a TAM school slug.
    static func exampleICSFeedURLString(schoolSlug: String) -> String {
        let normalized = normalizeSlug(schoolSlug)
        return "https://intranet.tam.ch/\(normalized)/rest/ics/.../calendar.ics"
    }

    /// Returns localized guidance explaining TAM's `.ics` timetable feed and authenticated web grades access.
    static func apiCapabilitySummary(language: AppLanguage) -> String {
        L10n(language).tamApiInfoNote
    }

    func webDestination(
        schoolSlug: String,
        section: TAMWebSection = .home,
        language: AppLanguage = .german
    ) -> WebFallbackDestination? {
        let school = Self.school(forSlug: schoolSlug)
        guard let url = Self.portalURL(schoolSlug: school.slug, section: section) else {
            return nil
        }

        let code = school.slug.uppercased()
        let title: String
        switch section {
        case .home:
            title = "TAM Intranet (\(code))"
        case .stundenplan:
            title = language == .german ? "TAM Stundenplan (\(code))" : "TAM Timetable (\(code))"
        case .grades:
            title = language == .german ? "TAM Noten (\(code))" : "TAM Grades (\(code))"
        }

        return WebFallbackDestination(
            title: title,
            sourceLabel: "TAM Intranet",
            url: url
        )
    }

    func fetchStundenplan(icsURL: String) async throws -> [ICSEvent] {
        let trimmed = icsURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return try await icsFeedService.fetchEvents(from: trimmed)
    }

    // MARK: - Authenticated Post-Login Parsing Helpers

    static func parseAjaxTimetableResponse(_ data: Data, schoolSlug: String) -> [ICSEvent] {
        guard !data.isEmpty,
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        let slug = normalizeSlug(schoolSlug)
        let extractedRows = extractTimetableRowDictionaries(from: jsonObject)
        var events: [ICSEvent] = []
        var seenIDs = Set<String>()

        for (row, fallbackDateKey) in extractedRows {
            guard let event = buildTimetableEvent(from: row, fallbackDateKey: fallbackDateKey, schoolSlug: slug) else {
                continue
            }
            if seenIDs.insert(event.id).inserted {
                events.append(event)
            }
        }

        return events.sorted { $0.startDate < $1.startDate }
    }

    static func parseExtractedGradesJSON(_ data: Data, schoolSlug: String) -> [ExtranetGrade] {
        guard !data.isEmpty,
              let jsonObject = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        let slug = normalizeSlug(schoolSlug)
        let institution = "\(slug == "bmz" ? "BMS" : "Berufsschule") · \(slug.uppercased())"
        let rows = extractGradeRowDictionaries(from: jsonObject)

        var grades: [ExtranetGrade] = []
        var seenIDs = Set<String>()

        for row in rows {
            guard let rawSubject = firstNonEmptyString(in: row, keys: ["subject", "fach", "moduleName", "module", "course", "courseName"]),
                  let gradeValue = parseSwissGrade(row["grade"] ?? row["note"] ?? row["value"] ?? row["mark"] ?? row["score"]) else {
                continue
            }

            let subject = canonicalSubject(rawSubject)
            guard !["noten", "notenübersicht", "übersicht", "durchschnitt", "total"].contains(subject.lowercased()) else { continue }
            let title = firstNonEmptyString(in: row, keys: ["title", "comment", "description", "exam", "name", "pruefung", "thema"])
            let rawDate = firstNonEmptyString(in: row, keys: ["date", "createdAt", "datum", "examDate"])
            let parsedDate = parseTAMDateOnlyOrDateTime(rawDate)
            let semester = firstNonEmptyString(in: row, keys: ["semester", "term"])

            let (weightValue, weightDisplay) = parseWeight(
                row["weight"] ?? row["weighting"] ?? row["factor"] ?? row["weightDisplay"] ?? row["gewicht"]
            )

            let stableID: String
            if let explicitID = firstNonEmptyString(in: row, keys: ["id", "gradeId", "uid"]) {
                stableID = explicitID.hasPrefix("tam-") ? explicitID : "tam-\(slug)-\(explicitID)"
            } else {
                let signature = "\(slug)|\(subject)|\(title ?? "")|\(String(format: "%.3f", gradeValue))|\(rawDate ?? "")"
                stableID = "tam-\(slug)-\(shortHash(signature))"
            }

            let contentKey = "\(subject.lowercased())|\(title?.lowercased() ?? "")|\(gradeValue)|\(parsedDate?.timeIntervalSince1970 ?? 0)|\(semester ?? "")|\(weightValue ?? -1)"
            guard seenIDs.insert(contentKey).inserted else { continue }

            grades.append(
                ExtranetGrade(
                    id: stableID,
                    personID: "tam-\(slug)",
                    moduleID: subject,
                    gradeBookID: "tam-\(slug)",
                    grade: gradeValue,
                    weight: weightValue,
                    weightDisplay: weightDisplay,
                    semester: semester,
                    comment: title,
                    createdAt: parsedDate,
                    moduleName: subject,
                    institutionName: institution
                )
            )
        }

        return grades
    }

    static func canonicalSubject(_ raw: String) -> String {
        let clean = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            .replacingOccurrences(of: #"\s*\([A-Z]{2,}\d+[a-zA-Z]?\)\s*$"#, with: "", options: .regularExpression)
        if clean.localizedCaseInsensitiveContains("Französisch") { return "Französisch" }
        if clean.localizedCaseInsensitiveContains("Naturwissenschaften (Chemie)") { return "Chemie" }
        let key = clean.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_CH"))
        let aliases: [String: String] = ["de": "Deutsch", "d": "Deutsch", "deutsch": "Deutsch",
            "en": "Englisch", "e": "Englisch", "englisch": "Englisch", "english": "Englisch",
            "fr": "Französisch", "f": "Französisch", "franzosisch": "Französisch",
            "ma": "Mathematik", "m": "Mathematik", "math": "Mathematik", "mathematik": "Mathematik",
            "ph": "Physik", "physik": "Physik", "ch": "Chemie", "chemie": "Chemie",
            "wr": "Wirtschaft und Recht", "wirtschaft und recht": "Wirtschaft und Recht",
            "gp": "Geschichte und Politik", "geschichte und politik": "Geschichte und Politik"]
        return aliases[key] ?? clean
    }

    static func scopedEvents(_ events: [ICSEvent], slug: String, vocational: Bool) -> [ICSEvent] {
        let prefix = "tam-\(vocational ? "vocational" : "bms")-\(slug)-"
        return events.map { item in
            ICSEvent(id: prefix + item.id, title: item.title, location: item.location, notes: item.notes,
                     startDate: item.startDate, endDate: item.endDate, isAllDay: item.isAllDay, isCancelled: item.isCancelled)
        }
    }

    // MARK: - Private Parsing Utilities

    private static func extractTimetableRowDictionaries(from jsonObject: Any) -> [(row: [String: Any], fallbackDateKey: String?)] {
        if let array = jsonObject as? [[String: Any]] {
            return array.map { ($0, nil) }
        }
        guard let dict = jsonObject as? [String: Any] else { return [] }

        for wrapperKey in ["data", "events", "lessons", "timetable", "items", "entries", "rows", "result", "schedule"] {
            if let nestedArray = dict[wrapperKey] as? [[String: Any]] {
                return nestedArray.map { ($0, nil) }
            }
            if let nestedMap = dict[wrapperKey] as? [String: Any] {
                let fromMap = extractDateKeyedMap(nestedMap)
                if !fromMap.isEmpty { return fromMap }
            }
        }

        return extractDateKeyedMap(dict)
    }

    private static func extractDateKeyedMap(_ dict: [String: Any]) -> [(row: [String: Any], fallbackDateKey: String?)] {
        var collected: [(row: [String: Any], fallbackDateKey: String?)] = []
        for (key, value) in dict {
            if let rows = value as? [[String: Any]] {
                for row in rows {
                    collected.append((row, key))
                }
            }
        }
        return collected
    }

    private static func extractGradeRowDictionaries(from jsonObject: Any) -> [[String: Any]] {
        if let array = jsonObject as? [[String: Any]] {
            return array
        }
        guard let dict = jsonObject as? [String: Any] else { return [] }
        for wrapperKey in ["grades", "rows", "data", "items", "results"] {
            if let nested = dict[wrapperKey] as? [[String: Any]] {
                return nested
            }
        }
        return []
    }

    private static func buildTimetableEvent(
        from row: [String: Any],
        fallbackDateKey: String?,
        schoolSlug: String
    ) -> ICSEvent? {
        guard let title = resolveTimetableTitle(from: row) else { return nil }

        let isAllDay = boolValue(row["isAllDay"] ?? row["allDay"]) ?? false
        let rawDate = firstNonEmptyString(in: row, keys: ["date", "day", "datum"]) ?? fallbackDateKey

        let startRaw = row["startDate"] ?? row["start"] ?? row["startTime"] ?? row["from"] ?? row["begin"] ?? row["dateStart"] ?? row["dtstart"] ?? row["startTimestamp"] ?? row["timeFrom"]
        let endRaw = row["endDate"] ?? row["end"] ?? row["endTime"] ?? row["to"] ?? row["until"] ?? row["dateEnd"] ?? row["dtend"] ?? row["endTimestamp"] ?? row["timeTo"]

        var startDate = parseTAMDateTimeValue(startRaw, fallbackDateString: rawDate)
        if startDate == nil, let rawDate {
            startDate = parseTAMDateOnlyOrDateTime(rawDate)
        }
        guard let resolvedStart = startDate else { return nil }

        var resolvedEnd = parseTAMDateTimeValue(endRaw, fallbackDateString: rawDate)
        if resolvedEnd == nil || (resolvedEnd ?? resolvedStart) <= resolvedStart {
            if isAllDay {
                var zurichCalendar = Calendar(identifier: .gregorian)
                zurichCalendar.timeZone = zurichTimeZone
                resolvedEnd = zurichCalendar.date(byAdding: .day, value: 1, to: resolvedStart)
                    ?? resolvedStart.addingTimeInterval(86_400)
            } else {
                resolvedEnd = resolvedStart.addingTimeInterval(45 * 60)
            }
        }

        let location = resolveLocation(from: row)
        let teacher = resolveTeacher(from: row)
        let extraNote = firstNonEmptyString(in: row, keys: ["notes", "note", "comment", "remark", "description", "hinweis"])
        let combinedNotes = [teacher, extraNote]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        let cancelled = detectTimetableCancellation(
            in: row,
            title: title,
            notes: combinedNotes.isEmpty ? nil : combinedNotes
        )

        let stableID: String
        if let explicitID = firstNonEmptyString(in: row, keys: ["id", "eventId", "lessonId", "timetableId", "uid"]) {
            stableID = "tam-\(schoolSlug)-\(explicitID)-\(Int(resolvedStart.timeIntervalSince1970))"
        } else {
            let signature = "\(schoolSlug)|\(Int(resolvedStart.timeIntervalSince1970))|\(title)"
            stableID = "tam-\(schoolSlug)-\(shortHash(signature))"
        }

        return ICSEvent(
            id: stableID,
            title: title,
            location: location,
            notes: combinedNotes.isEmpty ? nil : combinedNotes,
            startDate: resolvedStart,
            endDate: resolvedEnd ?? resolvedStart.addingTimeInterval(45 * 60),
            isAllDay: isAllDay,
            isCancelled: cancelled
        )
    }

    private static func resolveTimetableTitle(from row: [String: Any]) -> String? {
        if let direct = firstNonEmptyString(
            in: row,
            keys: ["title", "subject", "lessonName", "courseName", "course", "moduleName", "module", "name", "summary", "label", "fach", "text"]
        ) {
            return direct
        }
        for key in ["subject", "course", "module"] {
            if let nested = row[key] as? [String: Any],
               let nestedTitle = firstNonEmptyString(in: nested, keys: ["name", "title", "label", "shortName", "code"]) {
                return nestedTitle
            }
        }
        return nil
    }

    private static func resolveLocation(from row: [String: Any]) -> String? {
        if let direct = firstNonEmptyString(
            in: row,
            keys: ["room", "location", "zimmer", "ort", "place", "classroom", "roomName"]
        ) {
            return direct
        }
        if let nested = row["room"] as? [String: Any] ?? row["location"] as? [String: Any] {
            return firstNonEmptyString(in: nested, keys: ["name", "code", "title", "label"])
        }
        return nil
    }

    private static func resolveTeacher(from row: [String: Any]) -> String? {
        if let direct = firstNonEmptyString(
            in: row,
            keys: ["teacher", "instructor", "lehrperson", "lecturer", "dozent"]
        ) {
            return direct
        }
        if let array = row["teachers"] as? [Any] ?? row["teacher"] as? [Any] {
            let names = array.compactMap { item -> String? in
                if let str = item as? String {
                    let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
                if let dict = item as? [String: Any] {
                    return firstNonEmptyString(in: dict, keys: ["name", "fullName", "shortName", "code"])
                }
                return nil
            }
            return names.isEmpty ? nil : names.joined(separator: ", ")
        }
        return nil
    }

    private static func detectTimetableCancellation(
        in row: [String: Any],
        title: String,
        notes: String?
    ) -> Bool {
        for flagKey in ["isCancelled", "cancelled", "canceled", "isCanceled", "ausfall", "entfaellt", "entfällt", "deleted", "isDeleted", "absenz"] {
            if boolValue(row[flagKey]) == true {
                return true
            }
        }

        var textParts: [String] = [title, notes ?? ""]
        for statusKey in ["status", "state", "lessonStatus", "eventType", "type", "category", "className", "cssClass", "css"] {
            if let text = stringValue(row[statusKey]) {
                textParts.append(text)
            } else if let list = row[statusKey] as? [String] {
                textParts.append(list.joined(separator: " "))
            }
        }
        for arrayKey in ["classNames", "classes"] {
            if let list = row[arrayKey] as? [String] {
                textParts.append(list.joined(separator: " "))
            } else if let text = stringValue(row[arrayKey]) {
                textParts.append(text)
            }
        }

        let haystack = textParts.joined(separator: " ").lowercased()
        if haystack.contains("strike") || haystack.contains("cancel") {
            return true
        }
        return cancellationKeywords.contains { haystack.contains($0) }
    }

    private static func parseTAMDateTimeValue(_ raw: Any?, fallbackDateString: String?) -> Date? {
        if let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            let val = number.doubleValue
            guard val.isFinite else { return nil }
            let seconds = val > 10_000_000_000 ? (val / 1000.0) : val
            return Date(timeIntervalSince1970: seconds)
        }

        guard let text = stringValue(raw) else { return nil }
        if let direct = parseTAMDateOnlyOrDateTime(text) {
            return direct
        }

        // Handle separate time-only value like "08:15" or "08:15:00" combined with `fallbackDateString`.
        guard let fallbackDateString,
              let baseDate = parseTAMDateOnlyOrDateTime(fallbackDateString),
              let timeComps = parseTimeOfDay(text) else {
            return nil
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zurichTimeZone
        var dateComps = calendar.dateComponents([.year, .month, .day], from: baseDate)
        dateComps.hour = timeComps.hour
        dateComps.minute = timeComps.minute
        dateComps.second = timeComps.second
        return calendar.date(from: dateComps)
    }

    private static func parseTAMDateOnlyOrDateTime(_ raw: String?) -> Date? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        if let flexible = FlexibleDateParser.parse(trimmed) {
            return flexible
        }

        let formats = [
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd'T'HH:mm",
            "dd.MM.yyyy HH:mm:ss",
            "dd.MM.yyyy HH:mm",
            "dd.MM.yyyy",
            "d.M.yyyy HH:mm",
            "d.M.yyyy",
            "dd.MM.yy"
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zurichTimeZone

        for format in formats {
            formatter.dateFormat = format
            if let parsed = formatter.date(from: trimmed) {
                return parsed
            }
        }
        return nil
    }

    private static func parseTimeOfDay(_ raw: String) -> (hour: Int, minute: Int, second: Int)? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " Uhr", with: "", options: .caseInsensitive)
        let parts = cleaned.split(separator: ":").compactMap { Int($0.prefix(2)) }
        guard parts.count >= 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else {
            return nil
        }
        let sec = parts.count >= 3 && (0...59).contains(parts[2]) ? parts[2] : 0
        return (parts[0], parts[1], sec)
    }

    private static func parseSwissGrade(_ raw: Any?) -> Double? {
        if let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            let val = number.doubleValue
            return val.isFinite && (1.0...6.0).contains(val) ? val : nil
        }
        guard let text = stringValue(raw) else { return nil }
        let normalized = text
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: CharacterSet(charactersIn: " *†"))
        if let val = Double(normalized), val.isFinite, (1.0...6.0).contains(val) {
            return val
        }
        return nil
    }

    private static func parseWeight(_ raw: Any?) -> (value: Double?, display: String?) {
        if let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            let val = number.doubleValue
            guard val.isFinite, val > 0 else { return (nil, nil) }
            return (val, GradeWeight.format(val))
        }
        guard let text = stringValue(raw) else { return (nil, nil) }
        if text.hasSuffix("%") {
            let numericPart = text.dropLast().trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
            if let pct = Double(numericPart), pct.isFinite, pct > 0 {
                let factor = pct / 100.0
                return (factor, GradeWeight.format(factor))
            }
        }
        if let parsed = GradeWeight.parse(text) {
            return (parsed, GradeWeight.format(parsed, rawDisplay: text))
        }
        return (nil, nil)
    }

    private static func firstNonEmptyString(in dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let str = stringValue(dict[key]) {
                return str
            }
        }
        return nil
    }

    private static func stringValue(_ raw: Any?) -> String? {
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let num = raw as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() {
            return num.stringValue
        }
        return nil
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let num = raw as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
            return num.boolValue
        }
        if let boolVal = raw as? Bool {
            return boolVal
        }
        if let intVal = raw as? Int {
            return intVal != 0
        }
        if let str = raw as? String {
            switch str.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1", "yes", "ja": return true
            case "false", "0", "no", "nein": return false
            default: return nil
            }
        }
        return nil
    }

    private static func shortHash(_ input: String) -> String {
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
