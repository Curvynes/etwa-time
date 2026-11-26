import Foundation

// MARK: - Configurable Dashboard Widgets

enum DashboardWidgetKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case summary
    case calendarToday
    case upcomingExams
    case reminders
    case trainToday
    case weather
    case upcomingDeadlines
    case announcements
    case quickCourses

    var id: String { rawValue }

    static let defaultOrder: [DashboardWidgetKind] = [
        .summary,
        .trainToday,
        .weather,
        .calendarToday,
        .upcomingExams,
        .reminders,
        .upcomingDeadlines,
        .announcements,
        .quickCourses
    ]

    func displayLabel(language: AppLanguage) -> String {
        switch self {
        case .summary:
            return language == .german ? "Übersicht-Kopfzeile" : "Summary Header"
        case .calendarToday:
            return language == .german ? "Kalender heute" : "Calendar Today"
        case .upcomingExams:
            return language == .german ? "Anstehende Prüfungen" : "Upcoming Exams"
        case .reminders:
            return language == .german ? "Erinnerungen" : "Reminders"
        case .trainToday:
            return language == .german ? "Zug heute (SBB)" : "Train Today (SBB)"
        case .weather:
            return language == .german ? "Wetter (Zuhause & Arbeitsort)" : "Weather (Home & Workplace)"
        case .upcomingDeadlines:
            return language == .german ? "Moodle-Abgaben" : "Moodle Deadlines"
        case .announcements:
            return language == .german ? "Mitteilungen" : "Announcements"
        case .quickCourses:
            return language == .german ? "Schnellzugriff: Kurse" : "Quick Access: Courses"
        }
    }
}

struct DashboardWidgetConfig: Codable, Identifiable, Equatable, Sendable {
    var kind: DashboardWidgetKind
    var isEnabled: Bool

    var id: String { kind.rawValue }
}

// MARK: - Manual Exams & Outlook/Device Calendars

struct ManualExamEntry: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var subject: String
    var date: Date
    var location: String?

    init(
        id: String = UUID().uuidString,
        title: String,
        subject: String,
        date: Date,
        location: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subject = subject
        self.date = date
        self.location = location
    }
}

struct CalendarFeedConfig: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var name: String
    var url: String
    var isEnabled: Bool
    var isOutlook: Bool

    init(
        id: String = UUID().uuidString,
        name: String,
        url: String,
        isEnabled: Bool = true,
        isOutlook: Bool = true
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.isEnabled = isEnabled
        self.isOutlook = isOutlook
    }
}

struct DeviceCalendarSummary: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let sourceTitle: String
    let colorHex: String?
    let isOutlookSource: Bool
}

struct DeviceCalendarEvent: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let calendarID: String
    let calendarTitle: String
    let title: String
    let location: String?
    let notes: String?
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let isOutlookSource: Bool
    let url: String?
}

// MARK: - SBB Public Transport (transport.opendata.ch/v1)

struct SBBStation: Codable, Identifiable, Equatable, Sendable {
    let id: String?
    let name: String

    var stableID: String { id ?? name }
}

struct SBBLocationsResponse: Codable, Sendable {
    let stations: [SBBStation]
}

struct SBBPrognosis: Codable, Equatable, Sendable {
    let platform: String?
    let departure: String?
    let arrival: String?
}

enum SBBTrainCategoryStyle: Equatable, Sendable {
    case sBahn
    case longDistance
    case regional
}

struct SBBCheckpoint: Codable, Equatable, Sendable {
    let station: SBBStation
    let departure: String?
    let departureTimestamp: Int?
    let arrival: String?
    let arrivalTimestamp: Int?
    let delay: Int?
    let platform: String?
    let prognosis: SBBPrognosis?
    let cancelled: Bool?

    init(
        station: SBBStation,
        departure: String? = nil,
        departureTimestamp: Int? = nil,
        arrival: String? = nil,
        arrivalTimestamp: Int? = nil,
        delay: Int? = nil,
        platform: String? = nil,
        prognosis: SBBPrognosis? = nil,
        cancelled: Bool? = nil
    ) {
        self.station = station
        self.departure = departure
        self.departureTimestamp = departureTimestamp
        self.arrival = arrival
        self.arrivalTimestamp = arrivalTimestamp
        self.delay = delay
        self.platform = platform
        self.prognosis = prognosis
        self.cancelled = cancelled
    }

    private static func cleanPlatform(_ raw: String?) -> String? {
        guard var trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        while trimmed.hasSuffix("!") {
            trimmed.removeLast()
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed.isEmpty ? nil : trimmed
    }

    var effectivePlatform: String? {
        if let prog = Self.cleanPlatform(prognosis?.platform) { return prog }
        return Self.cleanPlatform(platform)
    }

    var isPlatformChanged: Bool {
        let rawProgChanged = prognosis?.platform?.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("!") == true
        let rawPlatChanged = platform?.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("!") == true
        if rawProgChanged || rawPlatChanged { return true }
        if let prog = Self.cleanPlatform(prognosis?.platform),
           let scheduled = Self.cleanPlatform(platform),
           prog != scheduled {
            return true
        }
        return false
    }

    var departureDate: Date? {
        if let ts = departureTimestamp {
            return Date(timeIntervalSince1970: TimeInterval(ts))
        }
        return Self.parseISO(prognosis?.departure ?? departure)
    }

    var arrivalDate: Date? {
        if let ts = arrivalTimestamp {
            return Date(timeIntervalSince1970: TimeInterval(ts))
        }
        return Self.parseISO(prognosis?.arrival ?? arrival)
    }

    private static func parseISO(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFrac.date(from: value) { return date }

        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]
        if let date = isoBasic.date(from: value) { return date }

        let fallback = DateFormatter()
        fallback.locale = Locale(identifier: "en_US_POSIX")
        fallback.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return fallback.date(from: value)
    }
}

struct SBBJourney: Codable, Equatable, Sendable {
    let name: String?
    let category: String?
    let number: String?
    let to: String?

    init(
        name: String? = nil,
        category: String? = nil,
        number: String? = nil,
        to: String? = nil
    ) {
        self.name = name
        self.category = category
        self.number = number
        self.to = to
    }

    var displayLine: String {
        displayLine(fallbackProduct: nil)
    }

    func displayLine(fallbackProduct: String? = nil) -> String {
        let cat = (category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawNum = (number ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if !cat.isEmpty {
            let catUp = cat.uppercased()
            let cleanNum: String
            if Self.isInternalRunNumber(rawNum, rawName: rawName, categoryUpper: catUp) {
                cleanNum = Self.extractLineNumber(fromProduct: fallbackProduct, matchingCategoryUpper: catUp) ?? ""
            } else {
                cleanNum = rawNum
            }

            if catUp == "S" || catUp == "SN" {
                if cleanNum.isEmpty { return catUp }
                let numUp = cleanNum.uppercased()
                return numUp.hasPrefix(catUp) ? numUp : "\(catUp)\(cleanNum)"
            }
            if ["T", "NFT"].contains(catUp) {
                return cleanNum.isEmpty ? "Tram" : "Tram \(cleanNum)"
            }
            if ["B", "NFB", "BUS", "NFO"].contains(catUp) {
                return cleanNum.isEmpty ? "Bus" : "Bus \(cleanNum)"
            }
            if catUp == "BAT" {
                return cleanNum.isEmpty ? "BAT" : "BAT \(cleanNum)"
            }
            if cleanNum.isEmpty { return cat }
            return cleanNum.uppercased().hasPrefix(catUp) ? cleanNum : "\(cat) \(cleanNum)"
        }

        if !rawName.isEmpty, !rawName.allSatisfy(\.isNumber) {
            return rawName
        }

        if !rawNum.isEmpty, !Self.isInternalRunNumber(rawNum, rawName: rawName, categoryUpper: "") {
            return rawNum
        }

        if let fallback = fallbackProduct?.trimmingCharacters(in: .whitespacesAndNewlines),
           !fallback.isEmpty {
            return fallback
        }

        return "SBB"
    }

    private static func isInternalRunNumber(_ num: String, rawName: String, categoryUpper: String) -> Bool {
        guard !num.isEmpty, num.allSatisfy(\.isNumber) else { return false }
        if num.count >= 4 && num.hasPrefix("0") {
            return true
        }
        let internationalCats: Set<String> = ["ICE", "TGV", "RJX", "NJ", "EN"]
        if num.count >= 4 && !internationalCats.contains(categoryUpper) && num == rawName {
            return true
        }
        return false
    }

    private static func extractLineNumber(fromProduct product: String?, matchingCategoryUpper catUp: String) -> String? {
        guard let trimmed = product?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let upper = trimmed.uppercased()
        guard upper.hasPrefix(catUp) else { return nil }
        let suffix = String(trimmed.dropFirst(catUp.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !suffix.isEmpty,
              suffix.count <= 3,
              suffix.allSatisfy(\.isNumber),
              !suffix.hasPrefix("0") else {
            return nil
        }
        return suffix
    }
}

struct SBBWalk: Codable, Equatable, Sendable {
    let duration: Int?

    init(duration: Int? = nil) {
        self.duration = duration
    }

    var minutes: Int? {
        duration.map { max(1, Int((Double($0) / 60.0).rounded())) }
    }
}

struct SBBSection: Codable, Identifiable, Equatable, Sendable {
    let journey: SBBJourney?
    let walk: SBBWalk?
    let departure: SBBCheckpoint
    let arrival: SBBCheckpoint

    init(
        journey: SBBJourney? = nil,
        walk: SBBWalk? = nil,
        departure: SBBCheckpoint,
        arrival: SBBCheckpoint
    ) {
        self.journey = journey
        self.walk = walk
        self.departure = departure
        self.arrival = arrival
    }

    var id: String {
        "\(departure.departureTimestamp ?? 0)-\(arrival.arrivalTimestamp ?? 0)-\(journey?.displayLine ?? "walk")"
    }

    var isWalk: Bool {
        journey == nil && walk != nil
    }
}

struct SBBConnection: Codable, Identifiable, Equatable, Sendable {
    let from: SBBCheckpoint
    let to: SBBCheckpoint
    let duration: String?
    let transfers: Int?
    let products: [String]?
    let sections: [SBBSection]?
    let cancelled: Bool?

    init(
        from: SBBCheckpoint,
        to: SBBCheckpoint,
        duration: String? = nil,
        transfers: Int? = nil,
        products: [String]? = nil,
        sections: [SBBSection]? = nil,
        cancelled: Bool? = nil
    ) {
        self.from = from
        self.to = to
        self.duration = duration
        self.transfers = transfers
        self.products = products
        self.sections = sections
        self.cancelled = cancelled
    }

    var isCancelled: Bool {
        cancelled == true
            || from.cancelled == true
            || to.cancelled == true
            || (sections ?? []).contains { $0.departure.cancelled == true || $0.arrival.cancelled == true }
    }

    static func categoryStyle(for line: String) -> SBBTrainCategoryStyle {
        let upper = line.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if ["IR", "IC", "EC", "ICE", "TGV", "RJX", "PE"].contains(where: { upper.hasPrefix($0) }) {
            return .longDistance
        }
        if upper.hasPrefix("SN") {
            return .sBahn
        }
        if upper.hasPrefix("S") {
            let rest = upper.dropFirst().trimmingCharacters(in: .whitespaces)
            if let first = rest.first, first.isNumber {
                return .sBahn
            }
        }
        return .regional
    }

    var id: String {
        "\(from.departureTimestamp ?? 0)-\(to.arrivalTimestamp ?? 0)-\((products ?? []).joined(separator: ","))"
    }

    var primaryProduct: String {
        if let firstJourney = transitSections.first?.journey {
            let line = displayLine(forTransitIndex: 0, journey: firstJourney)
            if !line.isEmpty { return line }
        }
        return products?.first ?? "SBB"
    }

    func displayLine(forTransitIndex index: Int, journey: SBBJourney) -> String {
        let fallback: String?
        if let products, products.count == transitSections.count, products.indices.contains(index) {
            fallback = products[index]
        } else if let products, products.count == 1, transitSections.count == 1 {
            fallback = products[0]
        } else {
            fallback = nil
        }
        return journey.displayLine(fallbackProduct: fallback)
    }

    var effectiveDeparturePlatform: String? {
        from.effectivePlatform ?? transitSections.first?.departure.effectivePlatform
    }

    var isDeparturePlatformChanged: Bool {
        if from.effectivePlatform != nil {
            return from.isPlatformChanged
        }
        return transitSections.first?.departure.isPlatformChanged ?? false
    }

    var effectiveArrivalPlatform: String? {
        to.effectivePlatform ?? transitSections.last?.arrival.effectivePlatform
    }

    var transitSections: [SBBSection] {
        (sections ?? []).filter { $0.journey != nil }
    }

    var transferStations: [String] {
        Array(transitSections.dropLast().map(\.arrival.station.name))
    }

    /// Signature matching product line + departure HH:mm for user pinning.
    var signature: String {
        let time: String
        if let date = from.departureDate {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .current
            f.dateFormat = "HH:mm"
            time = f.string(from: date)
        } else {
            time = ""
        }
        return "\(primaryProduct)|\(time)"
    }

    /// Converts SBB duration format `"00d00:33:00"` into `"33 min"` or `"1h 05m"`.
    var formattedDuration: String? {
        guard let duration else { return nil }
        let timePart = duration.split(separator: "d").last.map(String.init) ?? duration
        let comps = timePart.split(separator: ":").compactMap { Int($0) }
        guard comps.count >= 2 else { return duration }
        let hours = comps[0]
        let mins = comps[1]
        if hours == 0 {
            return "\(mins) min"
        }
        return String(format: "%dh %02dm", hours, mins)
    }
}

struct SBBConnectionsResponse: Codable, Sendable {
    let connections: [SBBConnection]
}

enum CommuteMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case sbbAPI
    case manual

    var id: String { rawValue }

    func displayLabel(language: AppLanguage) -> String {
        switch self {
        case .sbbAPI: return language == .german ? "SBB Live-API" : "SBB Live API"
        case .manual: return language == .german ? "Manuell" : "Manual Entry"
        }
    }
}

struct ManualTrainEntry: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var line: String
    var fromStation: String
    var toStation: String
    var departureTime: String
    var arrivalTime: String
    var platform: String

    init(
        id: String = UUID().uuidString,
        line: String,
        fromStation: String,
        toStation: String,
        departureTime: String,
        arrivalTime: String,
        platform: String = ""
    ) {
        self.id = id
        self.line = line
        self.fromStation = fromStation
        self.toStation = toStation
        self.departureTime = departureTime
        self.arrivalTime = arrivalTime
        self.platform = platform
    }
}

enum BBCCampus: String, CaseIterable, Codable, Identifiable, Sendable {
    case bern
    case zurich
    case stGallen

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bern: return "Bbc Bern"
        case .zurich: return "Bbc Zürich"
        case .stGallen: return "Bbc St. Gallen"
        }
    }

    var city: String {
        switch self {
        case .bern: return "Bern"
        case .zurich: return "Zürich"
        case .stGallen: return "St. Gallen"
        }
    }

    var postalCode: String {
        switch self {
        case .bern: return "3018"
        case .zurich: return "8048"
        case .stGallen: return "9000"
        }
    }

    var workplaceLabel: String {
        switch self {
        case .bern: return "3018 Bern"
        case .zurich: return "8048 Zürich"
        case .stGallen: return "9000 St. Gallen"
        }
    }

    var district: String {
        workplaceLabel
    }

    var streetAddress: String {
        switch self {
        case .bern: return "Bahnhöheweg 70, 3018 Bern"
        case .zurich: return "Max-Högger-Strasse 2, 8048 Zürich"
        case .stGallen: return "Bogenstrasse 9, 9000 St. Gallen"
        }
    }

    var latitude: Double {
        switch self {
        case .bern: return 46.937485
        case .zurich: return 47.391484
        case .stGallen: return 47.423177
        }
    }

    var longitude: Double {
        switch self {
        case .bern: return 7.395237
        case .zurich: return 8.488963
        case .stGallen: return 9.369896
        }
    }

    var nearestSBBStation: String {
        switch self {
        case .bern: return "Bern Bümpliz Süd"
        case .zurich: return "Zürich Altstetten"
        case .stGallen: return "St. Gallen"
        }
    }

    var nearestSBBStationID: String {
        switch self {
        case .bern: return "8504106"
        case .zurich: return "8503001"
        case .stGallen: return "8506302"
        }
    }

    var weatherPlace: SavedWeatherPlace {
        SavedWeatherPlace(
            id: "bbc-\(rawValue)",
            name: workplaceLabel,
            region: district,
            countryCode: "CH",
            latitude: latitude,
            longitude: longitude,
            postalCode: postalCode
        )
    }
}

enum CommuteLegPeriod: String, CaseIterable, Codable, Identifiable, Sendable {
    case morning
    case evening

    var id: String { rawValue }
}

struct CommutePreferences: Codable, Equatable, Sendable {
    var mode: CommuteMode = .sbbAPI
    var homeStation: String = ""
    var workplaceStation: String = ""
    var preferredTrainSignature: String? = nil
    var manualTrains: [ManualTrainEntry] = []
    var selectedCampus: BBCCampus? = nil
    var activePeriod: CommuteLegPeriod = .morning
    var useMorningArrivalTime: Bool = true
    var morningArrivalTime: String = "07:39"
    var useEveningDepartureTime: Bool = true
    var eveningDepartureTime: String = "17:05"

    enum CodingKeys: String, CodingKey {
        case mode
        case homeStation
        case workplaceStation
        case preferredTrainSignature
        case manualTrains
        case selectedCampus
        case activePeriod
        case useMorningArrivalTime
        case morningArrivalTime
        case useEveningDepartureTime
        case eveningDepartureTime
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case reverseDirection
        case useTargetArrivalTime
        case targetArrivalTime
    }

    init(
        mode: CommuteMode = .sbbAPI,
        homeStation: String = "",
        workplaceStation: String = "",
        preferredTrainSignature: String? = nil,
        manualTrains: [ManualTrainEntry] = [],
        selectedCampus: BBCCampus? = nil,
        activePeriod: CommuteLegPeriod = .morning,
        useMorningArrivalTime: Bool = true,
        morningArrivalTime: String = "07:39",
        useEveningDepartureTime: Bool = true,
        eveningDepartureTime: String = "17:05"
    ) {
        self.mode = mode
        self.homeStation = homeStation
        self.workplaceStation = workplaceStation
        self.preferredTrainSignature = preferredTrainSignature
        self.manualTrains = manualTrains
        self.selectedCampus = selectedCampus
        self.activePeriod = activePeriod
        self.useMorningArrivalTime = useMorningArrivalTime
        self.morningArrivalTime = morningArrivalTime
        self.useEveningDepartureTime = useEveningDepartureTime
        self.eveningDepartureTime = eveningDepartureTime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)

        self.mode = (try? container.decodeIfPresent(CommuteMode.self, forKey: .mode)) ?? .sbbAPI
        self.homeStation = (try? container.decodeIfPresent(String.self, forKey: .homeStation)) ?? ""
        self.workplaceStation = (try? container.decodeIfPresent(String.self, forKey: .workplaceStation)) ?? ""
        self.preferredTrainSignature = try? container.decodeIfPresent(String.self, forKey: .preferredTrainSignature)
        self.manualTrains = (try? container.decodeIfPresent([ManualTrainEntry].self, forKey: .manualTrains)) ?? []
        self.selectedCampus = try? container.decodeIfPresent(BBCCampus.self, forKey: .selectedCampus)

        if let period = try? container.decodeIfPresent(CommuteLegPeriod.self, forKey: .activePeriod) {
            self.activePeriod = period
        } else if let reverse = try? legacy.decodeIfPresent(Bool.self, forKey: .reverseDirection) {
            self.activePeriod = reverse ? .evening : .morning
        } else {
            self.activePeriod = .morning
        }

        if let useMorning = try? container.decodeIfPresent(Bool.self, forKey: .useMorningArrivalTime) {
            self.useMorningArrivalTime = useMorning
        } else if let legacyUseTarget = try? legacy.decodeIfPresent(Bool.self, forKey: .useTargetArrivalTime) {
            self.useMorningArrivalTime = legacyUseTarget
        } else {
            self.useMorningArrivalTime = true
        }

        let decodedMorning = (try? container.decodeIfPresent(String.self, forKey: .morningArrivalTime))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let decodedLegacyTarget = (try? legacy.decodeIfPresent(String.self, forKey: .targetArrivalTime))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let decodedMorning, !decodedMorning.isEmpty {
            self.morningArrivalTime = decodedMorning
        } else if let decodedLegacyTarget, !decodedLegacyTarget.isEmpty {
            self.morningArrivalTime = decodedLegacyTarget
        } else {
            self.morningArrivalTime = "07:39"
        }

        self.useEveningDepartureTime = (try? container.decodeIfPresent(Bool.self, forKey: .useEveningDepartureTime)) ?? true

        let decodedEvening = (try? container.decodeIfPresent(String.self, forKey: .eveningDepartureTime))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let decodedEvening, !decodedEvening.isEmpty {
            self.eveningDepartureTime = decodedEvening
        } else {
            self.eveningDepartureTime = "17:05"
        }
    }

    var useTargetArrivalTime: Bool {
        get { useMorningArrivalTime }
        set { useMorningArrivalTime = newValue }
    }

    var targetArrivalTime: String {
        get { morningArrivalTime }
        set { morningArrivalTime = newValue }
    }

    var reverseDirection: Bool {
        get { activePeriod == .evening }
        set { activePeriod = newValue ? .evening : .morning }
    }

    var activeFromStation: String {
        activePeriod == .morning ? homeStation : workplaceStation
    }

    var activeToStation: String {
        activePeriod == .morning ? workplaceStation : homeStation
    }

    var activeQueryTime: String? {
        switch activePeriod {
        case .morning:
            guard useMorningArrivalTime else { return nil }
            let trimmed = morningArrivalTime.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        case .evening:
            guard useEveningDepartureTime else { return nil }
            let trimmed = eveningDepartureTime.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    var activeQueryIsArrival: Bool {
        activePeriod == .morning
    }

    var hasConfiguredRoute: Bool {
        !homeStation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !workplaceStation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Weather (Open-Meteo + MeteoSwiss)

struct SavedWeatherPlace: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var region: String?
    var countryCode: String?
    var latitude: Double
    var longitude: Double
    var postalCode: String? = nil

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case region
        case countryCode
        case latitude
        case longitude
        case postalCode
    }

    init(
        id: String,
        name: String,
        region: String? = nil,
        countryCode: String? = nil,
        latitude: Double,
        longitude: Double,
        postalCode: String? = nil
    ) {
        self.id = id
        self.name = name
        self.region = region
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.postalCode = postalCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.region = try container.decodeIfPresent(String.self, forKey: .region)
        self.countryCode = try container.decodeIfPresent(String.self, forKey: .countryCode)
        self.latitude = try container.decode(Double.self, forKey: .latitude)
        self.longitude = try container.decode(Double.self, forKey: .longitude)
        self.postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
    }

    var subtitle: String {
        [region, countryCode].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct OpenMeteoGeocodingResult: Codable, Equatable, Sendable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let country_code: String?
    let admin1: String?
    let postcodes: [String]?

    init(
        id: Int,
        name: String,
        latitude: Double,
        longitude: Double,
        country_code: String? = nil,
        admin1: String? = nil,
        postcodes: [String]? = nil
    ) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.country_code = country_code
        self.admin1 = admin1
        self.postcodes = postcodes
    }

    static func isFourDigitSwissPostalCode(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 4 && trimmed.allSatisfy { $0.isASCII && $0.isNumber }
    }

    func toSavedPlace(preferredPostalCode: String? = nil) -> SavedWeatherPlace {
        let isSwissOrUnspecified = (country_code == nil || country_code?.uppercased() == "CH")
        let fourDigitCodes = (postcodes ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { Self.isFourDigitSwissPostalCode($0) }

        let resolvedPLZ: String?
        if isSwissOrUnspecified {
            if let preferred = preferredPostalCode?.trimmingCharacters(in: .whitespacesAndNewlines),
               Self.isFourDigitSwissPostalCode(preferred) {
                if fourDigitCodes.contains(preferred) || fourDigitCodes.isEmpty {
                    resolvedPLZ = preferred
                } else {
                    resolvedPLZ = fourDigitCodes.first
                }
            } else {
                resolvedPLZ = fourDigitCodes.first
            }
        } else {
            resolvedPLZ = nil
        }

        return SavedWeatherPlace(
            id: "\(id)",
            name: name,
            region: admin1,
            countryCode: country_code,
            latitude: latitude,
            longitude: longitude,
            postalCode: resolvedPLZ
        )
    }
}

struct OpenMeteoGeocodingResponse: Codable, Sendable {
    let results: [OpenMeteoGeocodingResult]?
}

struct OpenMeteoCurrent: Codable, Sendable {
    let temperature_2m: Double
    let apparent_temperature: Double?
    let weather_code: Int
    let wind_speed_10m: Double?
    let precipitation: Double?
}

struct OpenMeteoDaily: Codable, Sendable {
    let weather_code: [Int]?
    let temperature_2m_max: [Double]?
    let temperature_2m_min: [Double]?
    let precipitation_probability_max: [Int]?
}

struct OpenMeteoForecastResponse: Codable, Sendable {
    let current: OpenMeteoCurrent?
    let daily: OpenMeteoDaily?
}

struct MeteoSwissCurrentWeather: Codable, Equatable, Sendable {
    let icon: Int?
    let iconV2: Int?
    let temperature: Double?
}

struct MeteoSwissForecastDay: Codable, Equatable, Sendable {
    let temperatureMin: Double?
    let temperatureMax: Double?
    let precipitation: Double?
    let precipitationProbability: Int?
    let iconDay: Int?
    let iconDayV2: Int?
}

struct MeteoSwissPLZDetailResponse: Codable, Equatable, Sendable {
    let currentWeather: MeteoSwissCurrentWeather?
    let forecast: [MeteoSwissForecastDay]?
}

struct WeatherSnapshot: Codable, Equatable, Sendable {
    let place: SavedWeatherPlace
    let temperatureC: Double
    let apparentTemperatureC: Double?
    let weatherCode: Int
    let highC: Double?
    let lowC: Double?
    let precipitationProbability: Int?
    let windSpeedKmh: Double?
    let fetchedAt: Date
    let sourceLabel: String?

    enum CodingKeys: String, CodingKey {
        case place
        case temperatureC
        case apparentTemperatureC
        case weatherCode
        case highC
        case lowC
        case precipitationProbability
        case windSpeedKmh
        case fetchedAt
        case sourceLabel
    }

    init(
        place: SavedWeatherPlace,
        temperatureC: Double,
        apparentTemperatureC: Double? = nil,
        weatherCode: Int,
        highC: Double? = nil,
        lowC: Double? = nil,
        precipitationProbability: Int? = nil,
        windSpeedKmh: Double? = nil,
        fetchedAt: Date,
        sourceLabel: String? = nil
    ) {
        self.place = place
        self.temperatureC = temperatureC
        self.apparentTemperatureC = apparentTemperatureC
        self.weatherCode = weatherCode
        self.highC = highC
        self.lowC = lowC
        self.precipitationProbability = precipitationProbability
        self.windSpeedKmh = windSpeedKmh
        self.fetchedAt = fetchedAt
        self.sourceLabel = sourceLabel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.place = try container.decode(SavedWeatherPlace.self, forKey: .place)
        self.temperatureC = try container.decode(Double.self, forKey: .temperatureC)
        self.apparentTemperatureC = try container.decodeIfPresent(Double.self, forKey: .apparentTemperatureC)
        self.weatherCode = try container.decode(Int.self, forKey: .weatherCode)
        self.highC = try container.decodeIfPresent(Double.self, forKey: .highC)
        self.lowC = try container.decodeIfPresent(Double.self, forKey: .lowC)
        self.precipitationProbability = try container.decodeIfPresent(Int.self, forKey: .precipitationProbability)
        self.windSpeedKmh = try container.decodeIfPresent(Double.self, forKey: .windSpeedKmh)
        self.fetchedAt = try container.decode(Date.self, forKey: .fetchedAt)
        self.sourceLabel = try container.decodeIfPresent(String.self, forKey: .sourceLabel)
    }
}

enum WeatherConditionMapper {
    /// Maps MeteoSwiss daytime (`1..42`) and nighttime (`101..142`) icon codes to WMO codes.
    static func wmoCode(fromMeteoSwissIcon icon: Int) -> Int {
        let base = icon >= 100 ? icon - 100 : icon
        switch base {
        case 1:
            return 0
        case 2:
            return 1
        case 3, 4, 26:
            return 2
        case 5, 35:
            return 3
        case 27, 28:
            return 45
        case 6, 9, 29, 32, 33:
            return 80
        case 7, 10, 14, 15, 17, 18, 20, 21, 31:
            return 61
        case 8, 11, 16, 30, 34:
            return 71
        case 19, 22:
            return 73
        case 12, 13, 23, 24, 25, 36, 37, 38, 39, 40, 41, 42:
            return 95
        default:
            return 3
        }
    }

    static func sfSymbol(for code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 65, 66, 67, 80, 81, 82: return "cloud.rain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func description(for code: Int, language: AppLanguage) -> String {
        switch code {
        case 0: return language == .german ? "Klar" : "Clear"
        case 1: return language == .german ? "Überwiegend klar" : "Mainly clear"
        case 2: return language == .german ? "Teilweise bewölkt" : "Partly cloudy"
        case 3: return language == .german ? "Bewölkt" : "Overcast"
        case 45, 48: return language == .german ? "Nebel" : "Fog"
        case 51, 53, 55, 56, 57: return language == .german ? "Nieselregen" : "Drizzle"
        case 61, 63, 65, 66, 67: return language == .german ? "Regen" : "Rain"
        case 71, 73, 75, 77, 85, 86: return language == .german ? "Schnee" : "Snow"
        case 80, 81, 82: return language == .german ? "Regenschauer" : "Showers"
        case 95, 96, 99: return language == .german ? "Gewitter" : "Thunderstorm"
        default: return language == .german ? "Wechselhaft" : "Variable"
        }
    }
}

struct WeatherPreferences: Codable, Equatable, Sendable {
    var homePlace: SavedWeatherPlace? = nil
    var workplacePlace: SavedWeatherPlace? = nil
}

// MARK: - TAM Intranet (Sek II Kanton Zürich)

struct TAMSchool: Codable, Identifiable, Equatable, Sendable {
    let slug: String
    let name: String
    let category: String

    var id: String { slug }
    var baseURL: URL? { URL(string: "https://intranet.tam.ch/\(slug)/") }
}

enum TAMSchoolCatalog {
    static let berufsfachschulen: [TAMSchool] = [
        TAMSchool(slug: "bmz", name: "Berufsmaturitätsschule Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "tbz", name: "Technische Berufsschule Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "bbw", name: "BBW Winterthur", category: "Berufsfachschulen"),
        TAMSchool(slug: "bzu", name: "Bildungszentrum Uster", category: "Berufsfachschulen"),
        TAMSchool(slug: "bzz", name: "Bildungszentrum Zürichsee", category: "Berufsfachschulen"),
        TAMSchool(slug: "bsb", name: "Berufsschule Bülach", category: "Berufsfachschulen"),
        TAMSchool(slug: "bzlt", name: "Bildungszentrum Limmattal", category: "Berufsfachschulen"),
        TAMSchool(slug: "bfs", name: "Berufsfachschule Winterthur", category: "Berufsfachschulen"),
        TAMSchool(slug: "bsr", name: "Berufsschule Rüti", category: "Berufsfachschulen"),
        TAMSchool(slug: "gbw", name: "Gewerbliche Berufsschule Wetzikon", category: "Berufsfachschulen"),
        TAMSchool(slug: "abs", name: "Allgemeine Berufsschule Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "bbz", name: "Baugewerbliche Berufsschule Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "dhz", name: "Berufsschule für Detailhandel und Pharmazie Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "bsmg", name: "Berufsschule Mode und Gestaltung", category: "Berufsfachschulen"),
        TAMSchool(slug: "ebz", name: "EB-Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "bgz", name: "Schule für Gestaltung Zürich", category: "Berufsfachschulen"),
        TAMSchool(slug: "lss", name: "Strickhof", category: "Berufsfachschulen"),
        TAMSchool(slug: "usos", name: "United School of Sports", category: "Berufsfachschulen"),
        TAMSchool(slug: "wskvw", name: "Wirtschaftsschule KV Winterthur", category: "Berufsfachschulen"),
        TAMSchool(slug: "zag", name: "Zentrum für Ausbildung im Gesundheitswesen", category: "Berufsfachschulen")
    ]

    static let mittelschulen: [TAMSchool] = [
        TAMSchool(slug: "kzn", name: "Kantonsschule Zürich Nord", category: "Mittelschulen"),
        TAMSchool(slug: "ksh", name: "Kantonsschule Hottingen", category: "Mittelschulen"),
        TAMSchool(slug: "kfr", name: "Kantonsschule Freudenberg", category: "Mittelschulen"),
        TAMSchool(slug: "ken", name: "Kantonsschule Enge", category: "Mittelschulen"),
        TAMSchool(slug: "kue", name: "Kantonsschule Uetikon am See", category: "Mittelschulen"),
        TAMSchool(slug: "kbw", name: "Kantonsschule Büelrain", category: "Mittelschulen"),
        TAMSchool(slug: "kwi", name: "Kantonsschule Wiedikon", category: "Mittelschulen"),
        TAMSchool(slug: "krl", name: "Literargymnasium Rämibühl", category: "Mittelschulen"),
        TAMSchool(slug: "krm", name: "Math.-Naturw. Gymnasium Rämibühl", category: "Mittelschulen"),
        TAMSchool(slug: "krr", name: "Realgymnasium Rämibühl", category: "Mittelschulen"),
        TAMSchool(slug: "kkn", name: "Kantonsschule Küsnacht", category: "Mittelschulen"),
        TAMSchool(slug: "ksl", name: "Kantonsschule Limmattal", category: "Mittelschulen"),
        TAMSchool(slug: "krw", name: "Kantonsschule Rychenberg", category: "Mittelschulen"),
        TAMSchool(slug: "kst", name: "Kantonsschule Stadelhofen", category: "Mittelschulen"),
        TAMSchool(slug: "kus", name: "Kantonsschule Uster", category: "Mittelschulen"),
        TAMSchool(slug: "klw", name: "Kantonsschule Im Lee", category: "Mittelschulen"),
        TAMSchool(slug: "khp", name: "Kantonsschule Hohe Promenade", category: "Mittelschulen"),
        TAMSchool(slug: "kzi", name: "Kantonsschule Zimmerberg", category: "Mittelschulen"),
        TAMSchool(slug: "kzo", name: "Kantonsschule Zürcher Oberland", category: "Mittelschulen"),
        TAMSchool(slug: "kzu", name: "Kantonsschule Zürcher Unterland", category: "Mittelschulen"),
        TAMSchool(slug: "kme", name: "Kantonale Maturitätsschule für Erwachsene", category: "Mittelschulen")
    ]

    static let allSchools: [TAMSchool] = berufsfachschulen + mittelschulen

    static func normalizedSlug(_ rawSlug: String) -> String {
        var cleaned = rawSlug
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if cleaned.hasPrefix("https://intranet.tam.ch/") {
            cleaned = String(cleaned.dropFirst("https://intranet.tam.ch/".count))
        } else if cleaned.hasPrefix("http://intranet.tam.ch/") {
            cleaned = String(cleaned.dropFirst("http://intranet.tam.ch/".count))
        }
        cleaned = cleaned
            .split(separator: "/")
            .first
            .map(String.init) ?? ""
        let safe = cleaned.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        return safe.isEmpty ? "bmz" : safe
    }

    static func school(forSlug slug: String) -> TAMSchool {
        let normalized = normalizedSlug(slug)
        if let known = allSchools.first(where: { $0.slug.lowercased() == normalized }) {
            return known
        }
        return TAMSchool(
            slug: normalized,
            name: "TAM (\(normalized.uppercased()))",
            category: "Custom"
        )
    }
}

struct TAMPreferences: Codable, Equatable, Sendable {
    var schoolSlug: String = "bmz"
    var stundenplanICSURL: String = ""
    var isConnected: Bool = false

    var vocationalSchoolSlug: String = "tbz"
    var vocationalICSURL: String = ""
    var vocationalIsConnected: Bool = false

    enum CodingKeys: String, CodingKey {
        case vocationalSchoolSlug, vocationalICSURL, vocationalIsConnected
        case schoolSlug
        case stundenplanICSURL
        case isConnected
    }

    init(
        schoolSlug: String = "bmz",
        stundenplanICSURL: String = "",
        isConnected: Bool = false
    ) {
        self.schoolSlug = schoolSlug
        self.stundenplanICSURL = stundenplanICSURL
        self.isConnected = isConnected
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawSlug = (try? container.decodeIfPresent(String.self, forKey: .schoolSlug)) ?? "bmz"
        self.schoolSlug = rawSlug.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "bmz" : rawSlug
        self.stundenplanICSURL = (try? container.decodeIfPresent(String.self, forKey: .stundenplanICSURL)) ?? ""
        self.vocationalSchoolSlug = (try? container.decodeIfPresent(String.self, forKey: .vocationalSchoolSlug)) ?? "tbz"
        self.vocationalICSURL = (try? container.decodeIfPresent(String.self, forKey: .vocationalICSURL)) ?? ""
        self.vocationalIsConnected = (try? container.decodeIfPresent(Bool.self, forKey: .vocationalIsConnected)) ?? false
        self.isConnected = (try? container.decodeIfPresent(Bool.self, forKey: .isConnected)) ?? false
    }
}

// MARK: - Personal Reminders & Notifications

struct PersonalReminder: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var title: String
    var notes: String?
    var dueDate: Date
    var isCompleted: Bool
    var notifyAtDeadline: Bool
    var subject: String?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case notes
        case dueDate
        case isCompleted
        case notifyAtDeadline
        case subject
    }

    init(
        id: String = UUID().uuidString,
        title: String,
        notes: String? = nil,
        dueDate: Date,
        isCompleted: Bool = false,
        notifyAtDeadline: Bool = true,
        subject: String? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.dueDate = dueDate
        self.isCompleted = isCompleted
        self.notifyAtDeadline = notifyAtDeadline
        self.subject = subject
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.notes = try? container.decodeIfPresent(String.self, forKey: .notes)
        self.dueDate = (try? container.decodeIfPresent(Date.self, forKey: .dueDate)) ?? Date()
        self.isCompleted = (try? container.decodeIfPresent(Bool.self, forKey: .isCompleted)) ?? false
        self.notifyAtDeadline = (try? container.decodeIfPresent(Bool.self, forKey: .notifyAtDeadline)) ?? true
        self.subject = try? container.decodeIfPresent(String.self, forKey: .subject)
    }
}

struct NotificationPreferences: Codable, Equatable, Sendable {
    var isEnabled: Bool = false
    var notifyNewGrades: Bool = true
    var notifyCancelledSchoolLessons: Bool = true
    var notifyCancelledTrains: Bool = true
    var notifyExtranetApprovals: Bool = true
    var notifyMonthlyTimeSubmission: Bool = true
    var notifyPersonalReminders: Bool = true

    enum CodingKeys: String, CodingKey {
        case isEnabled
        case notifyNewGrades
        case notifyCancelledSchoolLessons
        case notifyCancelledTrains
        case notifyExtranetApprovals
        case notifyMonthlyTimeSubmission
        case notifyPersonalReminders
    }

    init(
        isEnabled: Bool = false,
        notifyNewGrades: Bool = true,
        notifyCancelledSchoolLessons: Bool = true,
        notifyCancelledTrains: Bool = true,
        notifyExtranetApprovals: Bool = true,
        notifyMonthlyTimeSubmission: Bool = true,
        notifyPersonalReminders: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.notifyNewGrades = notifyNewGrades
        self.notifyCancelledSchoolLessons = notifyCancelledSchoolLessons
        self.notifyCancelledTrains = notifyCancelledTrains
        self.notifyExtranetApprovals = notifyExtranetApprovals
        self.notifyMonthlyTimeSubmission = notifyMonthlyTimeSubmission
        self.notifyPersonalReminders = notifyPersonalReminders
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .isEnabled)) ?? false
        self.notifyNewGrades = (try? container.decodeIfPresent(Bool.self, forKey: .notifyNewGrades)) ?? true
        self.notifyCancelledSchoolLessons = (try? container.decodeIfPresent(Bool.self, forKey: .notifyCancelledSchoolLessons)) ?? true
        self.notifyCancelledTrains = (try? container.decodeIfPresent(Bool.self, forKey: .notifyCancelledTrains)) ?? true
        self.notifyExtranetApprovals = (try? container.decodeIfPresent(Bool.self, forKey: .notifyExtranetApprovals)) ?? true
        self.notifyMonthlyTimeSubmission = (try? container.decodeIfPresent(Bool.self, forKey: .notifyMonthlyTimeSubmission)) ?? true
        self.notifyPersonalReminders = (try? container.decodeIfPresent(Bool.self, forKey: .notifyPersonalReminders)) ?? true
    }
}

// MARK: - Manual Grades

struct ManualGradeEntry: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var school: SchoolGradeCategory
    var subject: String
    var title: String
    var grade: Double
    var weightDisplay: String
    var date: Date

    enum CodingKeys: String, CodingKey {
        case id
        case school
        case subject
        case title
        case grade
        case weightDisplay
        case date
    }

    init(
        id: String = UUID().uuidString,
        school: SchoolGradeCategory,
        subject: String,
        title: String = "",
        grade: Double,
        weightDisplay: String = "1",
        date: Date = Date()
    ) {
        self.id = id
        self.school = school
        self.subject = subject
        self.title = title
        self.grade = grade
        self.weightDisplay = weightDisplay
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.school = (try? container.decodeIfPresent(SchoolGradeCategory.self, forKey: .school)) ?? .berufsschule
        self.subject = (try? container.decodeIfPresent(String.self, forKey: .subject)) ?? ""
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.grade = try container.decode(Double.self, forKey: .grade)
        self.weightDisplay = (try? container.decodeIfPresent(String.self, forKey: .weightDisplay)) ?? "1"
        self.date = (try? container.decodeIfPresent(Date.self, forKey: .date)) ?? Date()
    }

    func toExtranetGrade() -> ExtranetGrade {
        let trimmedWeight = weightDisplay.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveWeightDisplay = trimmedWeight.isEmpty ? "1" : trimmedWeight
        return ExtranetGrade(
            id: "manual-\(id)",
            personID: "local",
            moduleID: subject,
            gradeBookID: "manual-\(school.rawValue)",
            grade: grade,
            weight: GradeWeight.parse(effectiveWeightDisplay),
            weightDisplay: effectiveWeightDisplay,
            comment: title,
            createdAt: date,
            moduleName: subject,
            institutionName: school.institutionTag
        )
    }
}
