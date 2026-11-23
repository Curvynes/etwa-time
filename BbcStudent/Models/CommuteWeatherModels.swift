import Foundation

// MARK: - Configurable Dashboard Widgets

enum DashboardWidgetKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case summary
    case calendarToday
    case upcomingExams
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

struct SBBCheckpoint: Codable, Equatable, Sendable {
    let station: SBBStation
    let departure: String?
    let departureTimestamp: Int?
    let arrival: String?
    let arrivalTimestamp: Int?
    let delay: Int?
    let platform: String?
    let prognosis: SBBPrognosis?

    var effectivePlatform: String? {
        if let p = prognosis?.platform, !p.isEmpty { return p }
        if let p = platform, !p.isEmpty { return p }
        return nil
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
        if let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines),
           !trimmedName.isEmpty {
            return trimmedName
        }
        let combined = "\(category ?? "") \(number ?? "")"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? "SBB" : combined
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

    init(
        from: SBBCheckpoint,
        to: SBBCheckpoint,
        duration: String? = nil,
        transfers: Int? = nil,
        products: [String]? = nil,
        sections: [SBBSection]? = nil
    ) {
        self.from = from
        self.to = to
        self.duration = duration
        self.transfers = transfers
        self.products = products
        self.sections = sections
    }

    var id: String {
        "\(from.departureTimestamp ?? 0)-\(to.arrivalTimestamp ?? 0)-\((products ?? []).joined(separator: ","))"
    }

    var primaryProduct: String {
        products?.first ?? "SBB"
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

    var district: String {
        switch self {
        case .bern: return "Bern-Bümpliz"
        case .zurich: return "Zürich-Altstetten"
        case .stGallen: return "St. Gallen"
        }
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
            name: displayName,
            region: district,
            countryCode: "CH",
            latitude: latitude,
            longitude: longitude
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

    func toSavedPlace() -> SavedWeatherPlace {
        SavedWeatherPlace(
            id: "\(id)",
            name: name,
            region: admin1,
            countryCode: country_code,
            latitude: latitude,
            longitude: longitude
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
}

enum WeatherConditionMapper {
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
