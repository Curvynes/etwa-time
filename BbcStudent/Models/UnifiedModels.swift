import Foundation

/// Identifies the origin of every record or UI section so users can distinguish live integrations, caches, and web fallbacks.
enum DataSourceKind: String, Codable, Equatable, Sendable {
    case extranet
    case moodle
    case icsTimetable
    case outlook
    case deviceCalendar
    case webView
    case tamIntranet

    var displayLabel: String {
        switch self {
        case .extranet: return "Extranet"
        case .moodle: return "Moodle"
        case .icsTimetable: return "iCal"
        case .outlook: return "Outlook"
        case .deviceCalendar: return "Calendar"
        case .webView: return "Web View"
        case .tamIntranet: return "TAM"
        }
    }
}

// MARK: - Calendar Domain

enum CalendarEventCategory: String, Codable, Equatable, Sendable {
    case lesson
    case schoolDay
    case deadline
    case exam
    case event

    var displayLabel: String {
        switch self {
        case .lesson: return "Lesson"
        case .schoolDay: return "School Day"
        case .deadline: return "Deadline"
        case .exam: return "Exam"
        case .event: return "Event"
        }
    }
}

struct UnifiedCalendarEvent: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let subtitle: String?
    let location: String?
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let source: DataSourceKind
    let category: CalendarEventCategory
    let courseID: Int?
    let url: String?
    let isCancelled: Bool

    init(
        id: String,
        title: String,
        subtitle: String?,
        location: String?,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        source: DataSourceKind,
        category: CalendarEventCategory,
        courseID: Int?,
        url: String?,
        isCancelled: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.location = location
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.source = source
        self.category = category
        self.courseID = courseID
        self.url = url
        self.isCancelled = isCancelled
    }
}

// MARK: - Working Hours Summary

struct WorkingHoursSummary: Equatable, Sendable {
    /// Standard BBCAG 41h/week apprentice target (`8h 12m` = 492 minutes/day).
    static let defaultDailyTargetMinutes = 492
    static let defaultWeeklyTargetMinutes = 2_460

    let todayMinutes: Int
    let hasOpenIntervalToday: Bool
    let weekMinutes: Int
    let monthMinutes: Int
    let activeCalculationBase: CalculationBase?
    let latestCompletion: MonthlyCompletion?
    var currentMonthFlextimeSeconds: Double? = nil

    var dailyTargetMinutes: Int? {
        activeCalculationBase?.dailyTargetMinutes
    }

    var weeklyTargetMinutes: Int? {
        activeCalculationBase?.weeklyTargetMinutes
    }

    var effectiveDailyTargetMinutes: Int {
        activeCalculationBase?.dailyTargetMinutes ?? Self.defaultDailyTargetMinutes
    }

    var effectiveWeeklyTargetMinutes: Int {
        activeCalculationBase?.weeklyTargetMinutes ?? Self.defaultWeeklyTargetMinutes
    }

    /// Flextime balance in seconds from the latest monthly completion's `worktime` account.
    var flextimeSeconds: Double? {
        currentMonthFlextimeSeconds ?? latestCompletion?.workTimeAccount?.computedSeconds
    }

    /// Remaining vacation balance in seconds from the latest monthly completion's `vacation` account.
    var vacationSeconds: Double? {
        latestCompletion?.vacationAccount?.computedSeconds
    }

    /// Compensation days balance in seconds from the latest monthly completion's `compensation` account.
    var compensationSeconds: Double? {
        latestCompletion?.compensationAccount?.computedSeconds
    }

    static func formatMinutes(_ minutes: Int) -> String {
        let sign = minutes < 0 ? "-" : ""
        let absMins = abs(minutes)
        let hours = absMins / 60
        let mins = absMins % 60
        return String(format: "%@%dh %02dm", sign, hours, mins)
    }

    static func formatSeconds(_ seconds: Double, showPlusSign: Bool = true) -> String {
        guard seconds.isFinite else {
            return "0h 00m"
        }
        let clamped = max(Double(Int.min / 2), min(Double(Int.max / 2), seconds.rounded()))
        let roundedSeconds = Int(clamped)
        let sign: String
        if roundedSeconds < 0 {
            sign = "-"
        } else if showPlusSign && roundedSeconds > 0 {
            sign = "+"
        } else {
            sign = ""
        }
        let absMinutes = abs(roundedSeconds) / 60
        let hours = absMinutes / 60
        let mins = absMinutes % 60
        return String(format: "%@%dh %02dm", sign, hours, mins)
    }

    static func formatDays(fromSeconds seconds: Double, language: AppLanguage = .english) -> String {
        let singular = language == .german ? "Tag" : "day"
        let plural = language == .german ? "Tage" : "days"
        guard seconds.isFinite else {
            return "0 \(plural)"
        }
        let days = seconds / 86_400.0
        if abs(days - days.rounded()) < 0.05, abs(days) < Double(Int.max / 2) {
            let rounded = Int(days.rounded())
            return "\(rounded) \(abs(rounded) == 1 ? singular : plural)"
        }
        return String(format: "%.1f %@", days, plural)
    }
}

// MARK: - Strict Grade Weighting

struct GradeWeightingSummary: Equatable, Sendable {
    let weightedAverage: Double?
    let gradeCount: Int
    let basisExplanation: String

    /// Computes a weighted average ONLY when every grade in the scope carries an explicit positive weight
    /// (from the API or user-specified local weight overrides). Never invents equal weights.
    static func evaluate(grades: [ExtranetGrade], customWeights: [String: String] = [:]) -> GradeWeightingSummary {
        guard !grades.isEmpty else {
            return GradeWeightingSummary(
                weightedAverage: nil,
                gradeCount: 0,
                basisExplanation: "No grades available."
            )
        }

        let validWeights = ImportedGradeWeights.resolved(grades, customWeights: customWeights).compactMap { grade -> (grade: Double, weight: Double)? in
            if let rawCustom = customWeights[grade.id],
               let parsedCustom = GradeWeight.parse(rawCustom) {
                return (grade.grade, parsedCustom)
            }
            guard let w = grade.weight, w > 0 else { return nil }
            return (grade.grade, w)
        }

        guard validWeights.count == grades.count else {
            return GradeWeightingSummary(
                weightedAverage: nil,
                gradeCount: grades.count,
                basisExplanation: "Average hidden: weighting rules missing for some grades."
            )
        }

        let totalWeight = validWeights.reduce(0.0) { $0 + $1.weight }
        guard totalWeight > 0 else {
            return GradeWeightingSummary(
                weightedAverage: nil,
                gradeCount: grades.count,
                basisExplanation: "Average unavailable: total weight is zero."
            )
        }

        let weightedSum = validWeights.reduce(0.0) { $0 + ($1.grade * $1.weight) }
        return GradeWeightingSummary(
            weightedAverage: weightedSum / totalWeight,
            gradeCount: grades.count,
            basisExplanation: "Weighted across \(grades.count) grades."
        )
    }
}

// MARK: - Display Preferences

enum AppearancePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    func displayLabel(language: AppLanguage = .english) -> String {
        switch self {
        case .system: return "System"
        case .light: return language == .german ? "Hell" : "Light"
        case .dark: return language == .german ? "Dunkel" : "Dark"
        }
    }
}

enum CalendarViewMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case agenda
    case week
    case month

    var id: String { rawValue }

    func displayLabel(language: AppLanguage = .english) -> String {
        switch self {
        case .agenda: return "Agenda"
        case .week: return language == .german ? "Woche" : "Week"
        case .month: return language == .german ? "Monat" : "Month"
        }
    }
}

struct DisplayPreferences: Codable, Equatable, Sendable {
    var language: AppLanguage = .german
    var appearance: AppearancePreference = .system
    var defaultCalendarMode: CalendarViewMode = .agenda
    var icsTimetableURL: String = ""
    var showExtranetSchoolDays: Bool = true
    var bmsRoundToHalfGrade: Bool = true
    var bmsIncludedSubjects: [String] = []
    var bmsExcludedSubjects: [String] = []
    var customWeightsByGradeID: [String: String] = [:]
    var dashboardWidgets: [DashboardWidgetConfig] = DashboardWidgetKind.defaultOrder.map {
        DashboardWidgetConfig(kind: $0, isEnabled: true)
    }
    var selectedDeviceCalendarIDs: [String] = []
    var hasConfiguredDeviceCalendars: Bool = false
    var outlookCalendarFeeds: [CalendarFeedConfig] = []
    var commute: CommutePreferences = CommutePreferences()
    var weather: WeatherPreferences = WeatherPreferences()
    var manualExams: [ManualExamEntry] = []
    var hasCompletedOnboarding: Bool = false
    var tam: TAMPreferences = TAMPreferences()
    var schoolWeekdays: [Int] = [2, 3]
    var smartWeekdayCalendarSplit: Bool = true
    var timetableQuarterStarts: [Date] = SchoolQuarterCalendar.defaultStarts
    var berufsschuleIncludedSubjects: [String] = []
    var berufsschuleExcludedSubjects: [String] = []
    var bbcIncludedSubjects: [String] = []
    var bbcExcludedSubjects: [String] = []
    var showBMSTab: Bool = true
    var manualGrades: [ManualGradeEntry] = []
    var reminders: [PersonalReminder] = []
    var notifications: NotificationPreferences = NotificationPreferences()
    var userDisplayName: String = ""

    enum CodingKeys: String, CodingKey {
        case language
        case appearance
        case defaultCalendarMode
        case icsTimetableURL
        case showExtranetSchoolDays
        case bmsRoundToHalfGrade
        case bmsIncludedSubjects
        case bmsExcludedSubjects
        case customWeightsByGradeID
        case dashboardWidgets
        case selectedDeviceCalendarIDs
        case hasConfiguredDeviceCalendars
        case outlookCalendarFeeds
        case commute
        case weather
        case manualExams
        case hasCompletedOnboarding
        case tam
        case schoolWeekdays
        case smartWeekdayCalendarSplit
        case timetableQuarterStarts
        case berufsschuleIncludedSubjects
        case berufsschuleExcludedSubjects
        case bbcIncludedSubjects
        case bbcExcludedSubjects
        case showBMSTab
        case manualGrades
        case reminders
        case notifications
        case userDisplayName
    }

    init(
        language: AppLanguage = .german,
        appearance: AppearancePreference = .system,
        defaultCalendarMode: CalendarViewMode = .agenda,
        icsTimetableURL: String = "",
        showExtranetSchoolDays: Bool = true,
        bmsRoundToHalfGrade: Bool = true,
        bmsIncludedSubjects: [String] = [],
        bmsExcludedSubjects: [String] = [],
        customWeightsByGradeID: [String: String] = [:],
        dashboardWidgets: [DashboardWidgetConfig] = DashboardWidgetKind.defaultOrder.map {
            DashboardWidgetConfig(kind: $0, isEnabled: true)
        },
        selectedDeviceCalendarIDs: [String] = [],
        hasConfiguredDeviceCalendars: Bool = false,
        outlookCalendarFeeds: [CalendarFeedConfig] = [],
        commute: CommutePreferences = CommutePreferences(),
        weather: WeatherPreferences = WeatherPreferences(),
        manualExams: [ManualExamEntry] = [],
        hasCompletedOnboarding: Bool = false,
        tam: TAMPreferences = TAMPreferences(),
        schoolWeekdays: [Int] = [2, 3],
        smartWeekdayCalendarSplit: Bool = true,
        berufsschuleIncludedSubjects: [String] = [],
        berufsschuleExcludedSubjects: [String] = [],
        bbcIncludedSubjects: [String] = [],
        bbcExcludedSubjects: [String] = [],
        showBMSTab: Bool = true,
        manualGrades: [ManualGradeEntry] = [],
        reminders: [PersonalReminder] = [],
        notifications: NotificationPreferences = NotificationPreferences(),
        userDisplayName: String = ""
    ) {
        self.language = language
        self.appearance = appearance
        self.defaultCalendarMode = defaultCalendarMode
        self.icsTimetableURL = icsTimetableURL
        self.showExtranetSchoolDays = showExtranetSchoolDays
        self.bmsRoundToHalfGrade = bmsRoundToHalfGrade
        self.bmsIncludedSubjects = bmsIncludedSubjects
        self.bmsExcludedSubjects = bmsExcludedSubjects
        self.customWeightsByGradeID = customWeightsByGradeID
        self.dashboardWidgets = Self.mergedWidgets(dashboardWidgets)
        self.selectedDeviceCalendarIDs = selectedDeviceCalendarIDs
        self.hasConfiguredDeviceCalendars = hasConfiguredDeviceCalendars
        self.outlookCalendarFeeds = outlookCalendarFeeds
        self.commute = commute
        self.weather = weather
        self.manualExams = manualExams
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.tam = tam
        self.schoolWeekdays = schoolWeekdays
        self.smartWeekdayCalendarSplit = smartWeekdayCalendarSplit
        self.berufsschuleIncludedSubjects = berufsschuleIncludedSubjects
        self.berufsschuleExcludedSubjects = berufsschuleExcludedSubjects
        self.bbcIncludedSubjects = bbcIncludedSubjects
        self.bbcExcludedSubjects = bbcExcludedSubjects
        self.showBMSTab = showBMSTab
        self.manualGrades = manualGrades
        self.reminders = reminders
        self.notifications = notifications
        self.userDisplayName = userDisplayName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.language = (try? container.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .german
        self.appearance = (try? container.decodeIfPresent(AppearancePreference.self, forKey: .appearance)) ?? .system
        self.defaultCalendarMode = (try? container.decodeIfPresent(CalendarViewMode.self, forKey: .defaultCalendarMode)) ?? .agenda
        self.icsTimetableURL = (try? container.decodeIfPresent(String.self, forKey: .icsTimetableURL)) ?? ""
        self.showExtranetSchoolDays = (try? container.decodeIfPresent(Bool.self, forKey: .showExtranetSchoolDays)) ?? true
        self.bmsRoundToHalfGrade = (try? container.decodeIfPresent(Bool.self, forKey: .bmsRoundToHalfGrade)) ?? true
        self.bmsIncludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .bmsIncludedSubjects)) ?? []
        self.bmsExcludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .bmsExcludedSubjects)) ?? []
        self.customWeightsByGradeID = (try? container.decodeIfPresent([String: String].self, forKey: .customWeightsByGradeID)) ?? [:]
        let decodedWidgets = (try? container.decodeIfPresent([DashboardWidgetConfig].self, forKey: .dashboardWidgets))
            ?? DashboardWidgetKind.defaultOrder.map { DashboardWidgetConfig(kind: $0, isEnabled: true) }
        self.dashboardWidgets = Self.mergedWidgets(decodedWidgets)
        self.selectedDeviceCalendarIDs = (try? container.decodeIfPresent([String].self, forKey: .selectedDeviceCalendarIDs)) ?? []
        self.hasConfiguredDeviceCalendars = (try? container.decodeIfPresent(Bool.self, forKey: .hasConfiguredDeviceCalendars)) ?? false
        self.outlookCalendarFeeds = (try? container.decodeIfPresent([CalendarFeedConfig].self, forKey: .outlookCalendarFeeds)) ?? []
        self.commute = (try? container.decodeIfPresent(CommutePreferences.self, forKey: .commute)) ?? CommutePreferences()
        self.weather = (try? container.decodeIfPresent(WeatherPreferences.self, forKey: .weather)) ?? WeatherPreferences()
        self.manualExams = (try? container.decodeIfPresent([ManualExamEntry].self, forKey: .manualExams)) ?? []
        self.hasCompletedOnboarding = (try? container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)) ?? false
        self.tam = (try? container.decodeIfPresent(TAMPreferences.self, forKey: .tam)) ?? TAMPreferences()
        let decodedWeekdays = (try? container.decodeIfPresent([Int].self, forKey: .schoolWeekdays)) ?? [2, 3]
        self.schoolWeekdays = decodedWeekdays.isEmpty ? [2, 3] : decodedWeekdays
        self.smartWeekdayCalendarSplit = (try? container.decodeIfPresent(Bool.self, forKey: .smartWeekdayCalendarSplit)) ?? true
        self.timetableQuarterStarts = (try? container.decodeIfPresent([Date].self, forKey: .timetableQuarterStarts)) ?? SchoolQuarterCalendar.defaultStarts
        self.berufsschuleIncludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .berufsschuleIncludedSubjects)) ?? []
        self.berufsschuleExcludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .berufsschuleExcludedSubjects)) ?? []
        self.bbcIncludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .bbcIncludedSubjects)) ?? []
        self.bbcExcludedSubjects = (try? container.decodeIfPresent([String].self, forKey: .bbcExcludedSubjects)) ?? []
        self.showBMSTab = (try? container.decodeIfPresent(Bool.self, forKey: .showBMSTab)) ?? true
        self.manualGrades = (try? container.decodeIfPresent([ManualGradeEntry].self, forKey: .manualGrades)) ?? []
        self.reminders = (try? container.decodeIfPresent([PersonalReminder].self, forKey: .reminders)) ?? []
        self.notifications = (try? container.decodeIfPresent(NotificationPreferences.self, forKey: .notifications)) ?? NotificationPreferences()
        self.userDisplayName = (try? container.decodeIfPresent(String.self, forKey: .userDisplayName)) ?? ""
    }

    private static func mergedWidgets(_ existing: [DashboardWidgetConfig]) -> [DashboardWidgetConfig] {
        var seen = Set<DashboardWidgetKind>()
        var result: [DashboardWidgetConfig] = []
        for item in existing where seen.insert(item.kind).inserted {
            result.append(item)
        }
        for kind in DashboardWidgetKind.defaultOrder where !seen.contains(kind) {
            result.append(DashboardWidgetConfig(kind: kind, isEnabled: true))
        }
        return result
    }
}

/// School-year boundaries, independently editable from calendar-year quarters.
enum SchoolQuarterCalendar {
    // Calendar quarters until the student supplies class-specific quarter dates.
    static var defaultStarts: [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let year = calendar.component(.year, from: Date())
        return ((year - 1)...(year + 2)).flatMap { year in
            [1, 4, 7, 10].compactMap { month in
                calendar.date(from: DateComponents(year: year, month: month, day: 1))
            }
        }
    }

    static func interval(containing date: Date, starts: [Date]) -> DateInterval? {
        let dates = Array(Set(starts)).sorted()
        for (start, end) in zip(dates, dates.dropFirst()) where start <= date && date < end {
            return DateInterval(start: start, end: end)
        }
        return nil
    }
}
