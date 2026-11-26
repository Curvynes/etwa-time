import Foundation

extension CodingUserInfoKey {
    static let extranetWeightTicks = CodingUserInfoKey(rawValue: "extranetWeightTicks")!
}

// MARK: - Person & School Day

struct ExtranetSchoolDay: Codable, Equatable, Sendable {
    let id: String?
    let technicalName: String?
    let name: String?

    enum CodingKeys: String, CodingKey {
        case id, pid, technicalName, name, label
    }

    init(id: String? = nil, technicalName: String? = nil, name: String? = nil) {
        self.id = id
        self.technicalName = technicalName
        self.name = name
    }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            self.id = nil
            self.technicalName = text
            self.name = text
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(FlexibleID.self, forKey: .pid))?.rawValue
            ?? (try? container.decodeIfPresent(FlexibleID.self, forKey: .id))?.rawValue
        self.technicalName = try? container.decodeIfPresent(String.self, forKey: .technicalName)
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name))
            ?? (try? container.decodeIfPresent(String.self, forKey: .label))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(technicalName, forKey: .technicalName)
        try container.encodeIfPresent(name, forKey: .name)
    }

    /// Maps verified BBCAG Extranet technical school day codes (`MON_TUE`, `THU_FRI`, `BBC`) to Gregorian weekday indices (`1 = Sun ... 7 = Sat`).
    var weekdays: [Int] {
        switch (technicalName ?? name ?? "").uppercased() {
        case "MON_TUE":
            return [2, 3] // Monday, Tuesday
        case "THU_FRI":
            return [5, 6] // Thursday, Friday
        default:
            return []
        }
    }

    var displayLabel: String {
        switch (technicalName ?? name ?? "").uppercased() {
        case "MON_TUE": return "Berufsschule (Mon / Tue)"
        case "THU_FRI": return "Berufsschule (Thu / Fri)"
        case "BBC": return "Bbc Basislehrjahr"
        default: return name ?? technicalName ?? "School Day"
        }
    }
}

struct ExtranetPersonProfile: Codable, Equatable, Sendable {
    let id: String
    let forename: String
    let surname: String
    let type: String?
    let bbcLocation: String?
    let apprenticeshipYear: Int?
    let schoolDay: ExtranetSchoolDay?
    let gradebookURL: String?

    var fullName: String {
        "\(forename) \(surname)".trimmingCharacters(in: .whitespaces)
    }

    enum CodingKeys: String, CodingKey {
        case id, pid, forename, surname, type, bbcLocation, apprenticeshipYear, schoolDay, relatedResources
    }

    private enum RelatedResourcesKeys: String, CodingKey {
        case gradebookUrl
    }

    init(
        id: String,
        forename: String,
        surname: String,
        type: String? = nil,
        bbcLocation: String? = nil,
        apprenticeshipYear: Int? = nil,
        schoolDay: ExtranetSchoolDay? = nil,
        gradebookURL: String? = nil
    ) {
        self.id = id
        self.forename = forename
        self.surname = surname
        self.type = type
        self.bbcLocation = bbcLocation
        self.apprenticeshipYear = apprenticeshipYear
        self.schoolDay = schoolDay
        self.gradebookURL = gradebookURL
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? container.decode(FlexibleID.self, forKey: .pid).rawValue
        self.forename = (try? container.decodeIfPresent(String.self, forKey: .forename)) ?? ""
        self.surname = (try? container.decodeIfPresent(String.self, forKey: .surname)) ?? ""
        self.type = try? container.decodeIfPresent(String.self, forKey: .type)
        self.bbcLocation = try? container.decodeIfPresent(String.self, forKey: .bbcLocation)
        self.apprenticeshipYear = try? container.decodeIfPresent(Int.self, forKey: .apprenticeshipYear)
        self.schoolDay = try? container.decodeIfPresent(ExtranetSchoolDay.self, forKey: .schoolDay)

        if container.contains(.relatedResources),
           let rr = try? container.nestedContainer(keyedBy: RelatedResourcesKeys.self, forKey: .relatedResources) {
            self.gradebookURL = try? rr.decodeIfPresent(String.self, forKey: .gradebookUrl)
        } else {
            self.gradebookURL = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(forename, forKey: .forename)
        try container.encode(surname, forKey: .surname)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(bbcLocation, forKey: .bbcLocation)
        try container.encodeIfPresent(apprenticeshipYear, forKey: .apprenticeshipYear)
        try container.encodeIfPresent(schoolDay, forKey: .schoolDay)
        if let gradebookURL {
            var rr = container.nestedContainer(keyedBy: RelatedResourcesKeys.self, forKey: .relatedResources)
            try rr.encode(gradebookURL, forKey: .gradebookUrl)
        }
    }
}

// MARK: - GradeBook

struct ExtranetModule: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let code: String?
    let description: String?

    enum CodingKeys: String, CodingKey {
        case id, pid, name, code, number, description
    }

    init(id: String, name: String, code: String? = nil, description: String? = nil) {
        self.id = id
        self.name = name
        self.code = code
        self.description = description
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? container.decode(FlexibleID.self, forKey: .pid).rawValue
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Module"
        self.code = (try? container.decodeIfPresent(String.self, forKey: .code))
            ?? (try? container.decodeIfPresent(String.self, forKey: .number))
        self.description = try? container.decodeIfPresent(String.self, forKey: .description)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(code, forKey: .code)
        try container.encodeIfPresent(description, forKey: .description)
    }
}

struct ExtranetGradeBook: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let personID: String?
    let name: String?
    let semester: Int?
    let average: Double?

    enum CodingKeys: String, CodingKey {
        case id, pid, personId, name, semester, average
    }

    init(id: String, personID: String? = nil, name: String? = nil, semester: Int? = nil, average: Double? = nil) {
        self.id = id
        self.personID = personID
        self.name = name
        self.semester = semester
        self.average = average
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? container.decode(FlexibleID.self, forKey: .pid).rawValue
        self.personID = (try? container.decodeIfPresent(FlexibleID.self, forKey: .personId))?.rawValue
        self.name = try? container.decodeIfPresent(String.self, forKey: .name)
        self.semester = try? container.decodeIfPresent(Int.self, forKey: .semester)
        self.average = try? container.decodeIfPresent(Double.self, forKey: .average)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(personID, forKey: .personId)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(semester, forKey: .semester)
        try container.encodeIfPresent(average, forKey: .average)
    }
}

struct ExtranetGrade: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let personID: String
    let moduleID: String
    let gradeBookID: String?
    let grade: Double
    var weight: Double?
    var weightDisplay: String?
    var semester: String?
    let comment: String?
    let createdAt: Date?
    var moduleName: String?
    var institutionName: String?

    var isPassing: Bool {
        grade >= 4.0
    }

    enum CodingKeys: String, CodingKey {
        case id, pid, personId, moduleId, gradeBookId, grade, weight, weighting, factor, weightDisplay, semester, comment, description, createdAt, date, moduleName, institutionName
        case weightEncodingVersion
    }

    init(
        id: String,
        personID: String,
        moduleID: String,
        gradeBookID: String? = nil,
        grade: Double,
        weight: Double? = nil,
        weightDisplay: String? = nil,
        semester: String? = nil,
        comment: String? = nil,
        createdAt: Date? = nil,
        moduleName: String? = nil,
        institutionName: String? = nil
    ) {
        self.id = id
        self.personID = personID
        self.moduleID = moduleID
        self.gradeBookID = gradeBookID
        self.grade = grade
        self.weight = weight
        self.weightDisplay = weightDisplay
        self.semester = semester
        self.comment = comment
        self.createdAt = createdAt
        self.moduleName = moduleName
        self.institutionName = institutionName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? container.decode(FlexibleID.self, forKey: .pid).rawValue
        self.personID = (try? container.decodeIfPresent(FlexibleID.self, forKey: .personId))?.rawValue ?? ""
        self.moduleID = (try? container.decodeIfPresent(FlexibleID.self, forKey: .moduleId))?.rawValue ?? ""
        self.gradeBookID = (try? container.decodeIfPresent(FlexibleID.self, forKey: .gradeBookId))?.rawValue
        self.grade = try container.decode(Double.self, forKey: .grade)

        var parsedWeight: Double?
        var parsedWeightDisplay: String? = try? container.decodeIfPresent(String.self, forKey: .weightDisplay)

        for key in [CodingKeys.weight, .weighting, .factor] {
            if let num = try? container.decodeIfPresent(Double.self, forKey: key), num > 0 {
                // Extranet stores weight in sixtieths: 60 = 1.0, 30 = 0.5.
                let usesTicks = key == .weight && decoder.userInfo[.extranetWeightTicks] as? Bool == true
                    && !container.contains(.weightEncodingVersion)
                parsedWeight = usesTicks ? num / 60 : num
                break
            }
            if let str = try? container.decodeIfPresent(String.self, forKey: key),
               let parsed = GradeWeight.parse(str) {
                let usesTicks = key == .weight && decoder.userInfo[.extranetWeightTicks] as? Bool == true
                    && !container.contains(.weightEncodingVersion)
                parsedWeight = usesTicks ? parsed / 60 : parsed
                if parsedWeightDisplay == nil && !usesTicks {
                    parsedWeightDisplay = str.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                break
            }
        }
        self.weight = parsedWeight ?? parsedWeightDisplay.flatMap(GradeWeight.parse)
        self.weightDisplay = parsedWeightDisplay

        if let text = try? container.decode(String.self, forKey: .semester) {
            self.semester = Self.semesterLabel(text)
        } else if let number = try? container.decode(Int.self, forKey: .semester) {
            self.semester = Self.semesterLabel(String(number))
        } else if let nested = try? container.decode([String: String].self, forKey: .semester) {
            self.semester = Self.semesterLabel(nested["name"] ?? nested["label"] ?? nested["number"])
        } else {
            self.semester = nil
        }

        self.comment = (try? container.decodeIfPresent(String.self, forKey: .comment))
            ?? (try? container.decodeIfPresent(String.self, forKey: .description))

        let dateString = (try? container.decodeIfPresent(String.self, forKey: .createdAt))
            ?? (try? container.decodeIfPresent(String.self, forKey: .date))
        self.createdAt = FlexibleDateParser.parse(dateString)
        self.moduleName = try? container.decodeIfPresent(String.self, forKey: .moduleName)
        self.institutionName = try? container.decodeIfPresent(String.self, forKey: .institutionName)
    }

    static func semesterLabel(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = text.replacingOccurrences(of: "Semester", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        guard let number = Int(digits), (1...12).contains(number) else { return nil }
        return "Semester \(number)"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(personID, forKey: .personId)
        try container.encode(moduleID, forKey: .moduleId)
        try container.encodeIfPresent(gradeBookID, forKey: .gradeBookId)
        try container.encode(grade, forKey: .grade)
        try container.encode(1, forKey: .weightEncodingVersion)
        try container.encodeIfPresent(weight, forKey: .weight)
        try container.encodeIfPresent(weightDisplay, forKey: .weightDisplay)
        try container.encodeIfPresent(semester, forKey: .semester)
        try container.encodeIfPresent(comment, forKey: .comment)
        if let createdAt {
            try container.encode(ISO8601DateFormatter().string(from: createdAt), forKey: .createdAt)
        }
        try container.encodeIfPresent(moduleName, forKey: .moduleName)
        try container.encodeIfPresent(institutionName, forKey: .institutionName)
    }
}

// MARK: - Timesheet & Working Hours

struct TimesheetInterval: Codable, Equatable, Sendable {
    let from: String?
    let to: String?
    let manualFrom: Bool?
    let manualTo: Bool?
    let type: String?
    let amount: Double?

    init(from: String? = nil, to: String? = nil, manualFrom: Bool? = nil, manualTo: Bool? = nil,
         type: String? = nil, amount: Double? = nil) {
        self.from = from
        self.to = to
        self.manualFrom = manualFrom
        self.manualTo = manualTo
        self.type = type
        self.amount = amount
    }
}

struct TimesheetRecord: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let date: Date?
    let interval: TimesheetInterval
    let category: String?
    let durationSeconds: Int?

    var isOpenInterval: Bool {
        let hasFrom = !(interval.from ?? "").isEmpty
        let hasTo = !(interval.to ?? "").isEmpty
        return hasFrom && !hasTo
    }

    /// Computes recorded duration in minutes using `interval.from`/`to` (or open punch against `now`), falling back to `durationSeconds`.
    func durationMinutes(referenceNow: Date = Date(), dailyTargetMinutes: Int = WorkingHoursSummary.defaultDailyTargetMinutes) -> Int? {
        if let fromMins = Self.minutesOfDay(from: interval.from) {
            if let toMins = Self.minutesOfDay(from: interval.to) {
                return max(0, toMins - fromMins)
            }
            // Open interval: only estimate elapsed time if the record belongs to today.
            if let date, Calendar.current.isDate(date, inSameDayAs: referenceNow) {
                let comps = Calendar.current.dateComponents([.hour, .minute], from: referenceNow)
                let nowMins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
                return max(0, nowMins - fromMins)
            }
        }
        if let durationSeconds {
            return max(0, durationSeconds / 60)
        }
        if let amount = interval.amount, amount.isFinite, amount >= 0 {
            let minutes: Double
            switch interval.type?.lowercased() {
            case "days": minutes = amount * Double(dailyTargetMinutes)
            case "hours": minutes = amount * 60
            case "minutes": minutes = amount
            default: return nil
            }
            guard minutes < Double(Int.max) else { return nil }
            return Int(minutes.rounded())
        }
        return nil
    }

    static func minutesOfDay(from timeString: String?) -> Int? {
        guard let raw = timeString?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        // Handle HH:mm or HH:mm:ss or ISO timestamp
        if raw.contains("T"), let parsed = FlexibleDateParser.parse(raw) {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: parsed)
            return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        }
        let segments = raw.split(separator: ":")
        guard segments.count >= 2 else { return nil }
        let hourToken = segments[0].prefix(while: \.isNumber)
        let minuteToken = segments[1].prefix(while: \.isNumber)
        guard !hourToken.isEmpty, !minuteToken.isEmpty,
              let hours = Int(hourToken),
              let minutes = Int(minuteToken) else {
            return nil
        }
        if hours == 24 && minutes == 0 {
            return 24 * 60
        }
        guard (0..<24).contains(hours), (0..<60).contains(minutes) else {
            return nil
        }
        return hours * 60 + minutes
    }

    enum CodingKeys: String, CodingKey {
        case id, pid, date, affectingDate, createdAt, interval, from, to, manualFrom, manualTo, category, duration, durationInSeconds
    }

    init(
        id: String,
        date: Date? = nil,
        interval: TimesheetInterval,
        category: String? = nil,
        durationSeconds: Int? = nil
    ) {
        self.id = id
        self.date = date
        self.interval = interval
        self.category = category
        self.durationSeconds = durationSeconds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? (try? container.decode(FlexibleID.self, forKey: .pid).rawValue)
            ?? UUID().uuidString

        let dateStr = (try? container.decodeIfPresent(String.self, forKey: .date))
            ?? (try? container.decodeIfPresent(String.self, forKey: .affectingDate))
            ?? (try? container.decodeIfPresent(String.self, forKey: .createdAt))
        self.date = FlexibleDateParser.parse(dateStr)

        if let nested = try? container.decodeIfPresent(TimesheetInterval.self, forKey: .interval) {
            self.interval = nested
        } else {
            let fromStr = try? container.decodeIfPresent(String.self, forKey: .from)
            let toStr = try? container.decodeIfPresent(String.self, forKey: .to)
            let manualFrom = try? container.decodeIfPresent(Bool.self, forKey: .manualFrom)
            let manualTo = try? container.decodeIfPresent(Bool.self, forKey: .manualTo)
            self.interval = TimesheetInterval(from: fromStr, to: toStr, manualFrom: manualFrom, manualTo: manualTo)
        }

        self.category = try? container.decodeIfPresent(String.self, forKey: .category)
        self.durationSeconds = (try? container.decodeIfPresent(Int.self, forKey: .durationInSeconds))
            ?? (try? container.decodeIfPresent(Int.self, forKey: .duration))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        if let date {
            try container.encode(ISO8601DateFormatter().string(from: date), forKey: .date)
        }
        try container.encode(interval, forKey: .interval)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(durationSeconds, forKey: .durationInSeconds)
    }
}

struct TimesheetAccount: Codable, Equatable, Sendable {
    enum AccountType: String, Codable, Sendable {
        case worktime
        case vacation
        case compensation
        case unknown
    }

    let id: String?
    let type: AccountType
    /// Verified from BBCAG Extranet frontend: `computed` is returned in SECONDS.
    let computedSeconds: Double
    let correctionsCount: Int

    enum CodingKeys: String, CodingKey {
        case id, pid, type, computed, corrections
    }

    private struct CorrectionPlaceholder: Codable {}

    init(id: String? = nil, type: AccountType, computedSeconds: Double, correctionsCount: Int = 0) {
        self.id = id
        self.type = type
        self.computedSeconds = computedSeconds
        self.correctionsCount = correctionsCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(FlexibleID.self, forKey: .pid))?.rawValue
            ?? (try? container.decodeIfPresent(FlexibleID.self, forKey: .id))?.rawValue
        let rawType = (try? container.decodeIfPresent(String.self, forKey: .type)) ?? ""
        self.type = AccountType(rawValue: rawType.lowercased()) ?? .unknown
        self.computedSeconds = (try? container.decodeIfPresent(Double.self, forKey: .computed)) ?? 0
        if let list = try? container.decodeIfPresent([CorrectionPlaceholder].self, forKey: .corrections) {
            self.correctionsCount = list.count
        } else {
            self.correctionsCount = 0
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .pid)
        try container.encode(type.rawValue, forKey: .type)
        try container.encode(computedSeconds, forKey: .computed)
    }
}

struct MonthlyCompletion: Codable, Identifiable, Equatable, Sendable {
    enum State: String, Codable, Sendable {
        case open
        case completed
        case rejected
        case released
        case unknown

        var displayLabel: String {
            switch self {
            case .open: return "Open"
            case .completed: return "Submitted"
            case .rejected: return "Rejected"
            case .released: return "Released"
            case .unknown: return "Status"
            }
        }
    }

    let id: String
    let affectingDate: Date?
    let rawAffectingDate: String?
    let state: State
    let completedAt: Date?
    let releasedAt: Date?
    let frontendURL: String?
    let reportURL: String?
    let accounts: [TimesheetAccount]

    var workTimeAccount: TimesheetAccount? {
        accounts.first { $0.type == .worktime }
    }

    var vacationAccount: TimesheetAccount? {
        accounts.first { $0.type == .vacation }
    }

    var compensationAccount: TimesheetAccount? {
        accounts.first { $0.type == .compensation }
    }

    enum CodingKeys: String, CodingKey {
        case id, pid, affectingDate, state, status, completedAt, releasedAt, frontendUrl, reportUrl, accounts
    }

    init(
        id: String,
        affectingDate: Date?,
        rawAffectingDate: String? = nil,
        state: State,
        completedAt: Date? = nil,
        releasedAt: Date? = nil,
        frontendURL: String? = nil,
        reportURL: String? = nil,
        accounts: [TimesheetAccount] = []
    ) {
        self.id = id
        self.affectingDate = affectingDate
        self.rawAffectingDate = rawAffectingDate
        self.state = state
        self.completedAt = completedAt
        self.releasedAt = releasedAt
        self.frontendURL = frontendURL
        self.reportURL = reportURL
        self.accounts = accounts
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? (try? container.decode(FlexibleID.self, forKey: .pid).rawValue)
            ?? UUID().uuidString

        let affStr = try? container.decodeIfPresent(String.self, forKey: .affectingDate)
        self.rawAffectingDate = affStr
        self.affectingDate = FlexibleDateParser.parse(affStr)

        let rawState = ((try? container.decodeIfPresent(String.self, forKey: .state))
            ?? (try? container.decodeIfPresent(String.self, forKey: .status))
            ?? "").lowercased()
        self.state = State(rawValue: rawState) ?? .unknown

        self.completedAt = FlexibleDateParser.parse(try? container.decodeIfPresent(String.self, forKey: .completedAt))
        self.releasedAt = FlexibleDateParser.parse(try? container.decodeIfPresent(String.self, forKey: .releasedAt))
        self.frontendURL = try? container.decodeIfPresent(String.self, forKey: .frontendUrl)
        self.reportURL = try? container.decodeIfPresent(String.self, forKey: .reportUrl)
        self.accounts = (try? container.decodeIfPresent([TimesheetAccount].self, forKey: .accounts)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(rawAffectingDate, forKey: .affectingDate)
        try container.encode(state.rawValue, forKey: .state)
        if let completedAt {
            try container.encode(ISO8601DateFormatter().string(from: completedAt), forKey: .completedAt)
        }
        if let releasedAt {
            try container.encode(ISO8601DateFormatter().string(from: releasedAt), forKey: .releasedAt)
        }
        try container.encodeIfPresent(frontendURL, forKey: .frontendUrl)
        try container.encodeIfPresent(reportURL, forKey: .reportUrl)
        try container.encode(accounts, forKey: .accounts)
    }
}

struct CalculationBase: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let validFrom: Date?
    let validUntil: Date?
    let workModelName: String?
    let calendarName: String?
    let workTimePercentage: Double?
    let timebaseInMinutes: Int?
    let numberOfVacationDaysPerYear: Double?
    let startOfYearMonth: Int?

    var dailyTargetMinutes: Int? {
        timebaseInMinutes
    }

    /// Extranet calculates weekly hours as `timebaseInMinutes * 5`.
    var weeklyTargetMinutes: Int? {
        timebaseInMinutes.map { $0 * 5 }
    }

    func isActive(on date: Date = Date()) -> Bool {
        if let validFrom, date < validFrom { return false }
        if let validUntil, date > validUntil { return false }
        return true
    }

    enum CodingKeys: String, CodingKey {
        case id, pid, validFrom, validUntil, workModelName, calendarName, workTimePercentage, timebaseInMinutes, numberOfVacationDaysPerYear, startOfYearMonth
    }

    init(
        id: String,
        validFrom: Date? = nil,
        validUntil: Date? = nil,
        workModelName: String? = nil,
        calendarName: String? = nil,
        workTimePercentage: Double? = nil,
        timebaseInMinutes: Int? = nil,
        numberOfVacationDaysPerYear: Double? = nil,
        startOfYearMonth: Int? = nil
    ) {
        self.id = id
        self.validFrom = validFrom
        self.validUntil = validUntil
        self.workModelName = workModelName
        self.calendarName = calendarName
        self.workTimePercentage = workTimePercentage
        self.timebaseInMinutes = timebaseInMinutes
        self.numberOfVacationDaysPerYear = numberOfVacationDaysPerYear
        self.startOfYearMonth = startOfYearMonth
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? (try? container.decode(FlexibleID.self, forKey: .pid).rawValue)
            ?? UUID().uuidString
        self.validFrom = FlexibleDateParser.parse(try? container.decodeIfPresent(String.self, forKey: .validFrom))
        self.validUntil = FlexibleDateParser.parse(try? container.decodeIfPresent(String.self, forKey: .validUntil))
        self.workModelName = try? container.decodeIfPresent(String.self, forKey: .workModelName)
        self.calendarName = try? container.decodeIfPresent(String.self, forKey: .calendarName)
        self.workTimePercentage = try? container.decodeIfPresent(Double.self, forKey: .workTimePercentage)
        self.timebaseInMinutes = try? container.decodeIfPresent(Int.self, forKey: .timebaseInMinutes)
        self.numberOfVacationDaysPerYear = try? container.decodeIfPresent(Double.self, forKey: .numberOfVacationDaysPerYear)
        self.startOfYearMonth = try? container.decodeIfPresent(Int.self, forKey: .startOfYearMonth)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        if let validFrom {
            try container.encode(ISO8601DateFormatter().string(from: validFrom), forKey: .validFrom)
        }
        if let validUntil {
            try container.encode(ISO8601DateFormatter().string(from: validUntil), forKey: .validUntil)
        }
        try container.encodeIfPresent(workModelName, forKey: .workModelName)
        try container.encodeIfPresent(calendarName, forKey: .calendarName)
        try container.encodeIfPresent(workTimePercentage, forKey: .workTimePercentage)
        try container.encodeIfPresent(timebaseInMinutes, forKey: .timebaseInMinutes)
        try container.encodeIfPresent(numberOfVacationDaysPerYear, forKey: .numberOfVacationDaysPerYear)
        try container.encodeIfPresent(startOfYearMonth, forKey: .startOfYearMonth)
    }
}

struct ExtranetTimesheetInfo: Codable, Equatable, Sendable {
    let id: String
    let personID: String?

    enum CodingKeys: String, CodingKey {
        case id, pid, personId
    }

    init(id: String, personID: String? = nil) {
        self.id = id
        self.personID = personID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? container.decode(FlexibleID.self, forKey: .pid).rawValue
        self.personID = (try? container.decodeIfPresent(FlexibleID.self, forKey: .personId))?.rawValue
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(personID, forKey: .personId)
    }
}

// MARK: - Notifications

struct ExtranetNotification: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let message: String
    let createdAt: Date?
    let seen: Bool
    let type: String?
    let level: String?
    let url: String?

    enum CodingKeys: String, CodingKey {
        case id, pid, title, message, createdAt, seen, type, level, url
    }

    init(
        id: String,
        title: String,
        message: String,
        createdAt: Date? = nil,
        seen: Bool = false,
        type: String? = nil,
        level: String? = nil,
        url: String? = nil
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.createdAt = createdAt
        self.seen = seen
        self.type = type
        self.level = level
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(FlexibleID.self, forKey: .id).rawValue)
            ?? (try? container.decode(FlexibleID.self, forKey: .pid).rawValue)
            ?? UUID().uuidString
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? "Notification"
        self.message = (try? container.decodeIfPresent(String.self, forKey: .message)) ?? ""
        self.createdAt = FlexibleDateParser.parse(try? container.decodeIfPresent(String.self, forKey: .createdAt))
        self.seen = (try? container.decodeIfPresent(Bool.self, forKey: .seen)) ?? false
        self.type = try? container.decodeIfPresent(String.self, forKey: .type)
        self.level = try? container.decodeIfPresent(String.self, forKey: .level)
        self.url = try? container.decodeIfPresent(String.self, forKey: .url)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(message, forKey: .message)
        if let createdAt {
            try container.encode(ISO8601DateFormatter().string(from: createdAt), forKey: .createdAt)
        }
        try container.encode(seen, forKey: .seen)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(level, forKey: .level)
        try container.encodeIfPresent(url, forKey: .url)
    }
}

// MARK: - Snapshot

struct ExtranetDashboardSnapshot: Codable, Equatable, Sendable {
    let profile: ExtranetPersonProfile?
    let grades: [ExtranetGrade]
    let gradeBooks: [ExtranetGradeBook]
    let todayRecords: [TimesheetRecord]
    let periodRecords: [TimesheetRecord]
    let monthlyCompletions: [MonthlyCompletion]
    let calculationBases: [CalculationBase]
    let notifications: [ExtranetNotification]
    let partialWarnings: [String]
}
