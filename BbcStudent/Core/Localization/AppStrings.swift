import Foundation

/// User-selectable app display language (`Deutsch` or `English`).
enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case german = "de"
    case english = "en"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .german: return "Deutsch"
        case .english: return "English"
        }
    }

    var locale: Locale {
        switch self {
        case .german: return Locale(identifier: "de_CH")
        case .english: return Locale(identifier: "en_GB")
        }
    }
}

/// Centralized Swiss German (DE) and English (EN) UI copy following BBC Brand Portal Schreibregeln.
struct L10n: Sendable {
    let language: AppLanguage

    init(_ language: AppLanguage) {
        self.language = language
    }

    private func t(_ de: String, _ en: String) -> String {
        language == .german ? de : en
    }

    // MARK: - Tabs & Navigation
    var tabDashboard: String { t("Übersicht", "Dashboard") }
    var tabGrades: String { t("Noten", "Grades") }
    var tabHours: String { t("Arbeitszeit", "Hours") }
    var tabCalendar: String { t("Kalender", "Calendar") }
    var tabCourses: String { t("Kurse", "Courses") }

    var navOverview: String { t("Übersicht", "Overview") }
    var navGrades: String { t("Noten", "Grades") }
    var navHours: String { t("Arbeitszeit", "Working Hours") }
    var navCalendar: String { t("Kalender", "Calendar") }
    var navCourses: String { t("Kurse", "Courses") }
    var navSettings: String { t("Einstellungen", "Settings") }
    var navConnectAccounts: String { t("Konten verbinden", "Connect Accounts") }

    // MARK: - Common Actions & States
    var done: String { t("Fertig", "Done") }
    var cancel: String { t("Abbrechen", "Cancel") }
    var retry: String { t("Erneut", "Retry") }
    var signIn: String { t("Anmelden", "Sign In") }
    var signOut: String { t("Abmelden", "Sign Out") }
    var connect: String { t("Verbinden", "Connect") }
    var reconnect: String { t("Neu verbinden", "Reconnect") }
    var open: String { t("Öffnen", "Open") }
    var today: String { t("Heute", "Today") }
    var allDay: String { t("Ganztägig", "All day") }
    var cached: String { t("Zwischengespeichert", "Cached") }
    var live: String { t("Aktuell", "Live") }
    var connected: String { t("Verbunden", "Connected") }
    var notConnected: String { t("Nicht verbunden", "Not Connected") }
    var connecting: String { t("Verbinde…", "Connecting…") }
    var expired: String { t("Abgelaufen", "Expired") }
    var errorLabel: String { t("Fehler", "Error") }
    var ongoing: String { t("laufend", "Ongoing") }

    func syncedAt(_ time: String) -> String {
        t("Stand \(time)", "Synced \(time)")
    }

    func cachedAt(_ time: String) -> String {
        t("Zwischengespeichert · \(time)", "Cached · \(time)")
    }

    func offlineCachedMessage(_ dateTime: String?) -> String {
        if let dateTime {
            return t(
                "Offline-Modus. Zwischengespeicherte Daten vom \(dateTime).",
                "Offline mode. Displaying cached data from \(dateTime)."
            )
        }
        return t(
            "Offline-Modus. Verbinde dich mit dem Internet zum Synchronisieren.",
            "Offline mode. Connect to the internet to synchronize."
        )
    }

    // MARK: - Dashboard
    func greeting(_ name: String?) -> String {
        if let name, !name.isEmpty {
            return t("Hallo, \(name)", "Hello, \(name)")
        }
        return t("Hallo", "Hello")
    }

    var connectPromptTitle: String { t("Bbc-Konten verbinden", "Connect your BBCAG accounts") }
    var connectPromptBody: String {
        t(
            "Melde dich mit deinem Bbc-Extranet und Moodle an, um Noten, Arbeitszeiten, Abgaben und Kursunterlagen zentral anzuzeigen.",
            "Sign in with your BBCAG Extranet and Moodle accounts to view grades, working hours, deadlines, and course materials in one place."
        )
    }

    var metricHoursToday: String { t("Heute erfasst", "Hours Today") }
    var metricLatestGrade: String { t("Letzte Note", "Latest Grade") }
    var metricDeadlines: String { t("Abgaben", "Deadlines") }
    var noData: String { t("Keine Daten", "No data") }
    var noGradesShort: String { t("Keine Noten", "No grades") }
    var upcomingShort: String { t("Anstehend", "Upcoming") }

    var todayAndNextUp: String { t("Heute & Nächstes", "Today & Next Up") }
    var noUpcomingEventsDash: String {
        t(
            "Keine Lektionen, Schultage oder Moodle-Termine im kommenden Zeitraum.",
            "No scheduled lessons, school days, or Moodle calendar events in the upcoming window."
        )
    }
    var upcomingDeadlines: String { t("Anstehende Moodle-Abgaben", "Upcoming Moodle Deadlines") }
    var noUpcomingDeadlines: String { t("Keine anstehenden Aufgaben-Abgaben gefunden.", "No upcoming assignment deadlines found.") }
    var recentAnnouncements: String { t("Mitteilungen & Updates", "Recent Announcements & Updates") }
    var quickAccessCourses: String { t("Schnellzugriff: Kurse", "Quick Access: Courses") }
    func allCoursesCount(_ count: Int) -> String { t("Alle (\(count))", "All (\(count))") }

    // MARK: - Grades, Weights, Calculator & BMS
    var gradesEyebrow: String { t("EXTRANET GRADEBOOK", "EXTRANET GRADEBOOK") }
    var academicOverview: String { t("Notenübersicht", "Academic Overview") }
    var noGradesTitle: String { t("Keine Extranet-Noten vorhanden", "No Extranet Grades Returned") }
    var noGradesMessage: String {
        t(
            "Die Extranet-API hat für dieses Konto keine Noten zurückgegeben. Du kannst das vollständige GradeBook in der Web-Ansicht prüfen.",
            "No grade entries were returned by the Extranet API for this account. You can check the full GradeBook directly in the authenticated web view."
        )
    }
    var extranetNotConnectedGrades: String {
        t(
            "Verbinde dein Bbc-Extranet-Konto, um erfasste Noten zu synchronisieren und das GradeBook zu öffnen.",
            "Connect your BBCAG Extranet account to synchronize recorded grades and open your official GradeBook."
        )
    }
    var segGrades: String { t("Noten", "Grades") }
    var segBMS: String { "BMS" }
    var segCalculator: String { t("Rechner", "Calculator") }
    var modeChronological: String { t("Chronologisch", "Chronological") }
    var modeByModule: String { t("Nach Fach", "By Subject") }
    var filterGradesPrompt: String { t("Fächer, Semester oder Notizen filtern", "Filter subjects, semesters, or notes") }
    var recordedLabel: String { t("Erfasst", "Recorded") }
    var latestLabel: String { t("Neueste", "Latest") }
    var averageLabel: String { t("Schnitt", "Average") }
    var weightedAvgLabel: String { t("Gew. Schnitt", "Weighted Avg") }
    var rulesInWeb: String { t("Regeln im Web", "Rules in web") }
    var openFullGradebook: String { t("Vollständiges GradeBook öffnen", "Open Full GradeBook") }
    var moodleCourseTotals: String { t("Moodle Kursresultate", "Moodle Course Totals") }
    var editWeightTitle: String { t("Gewichtung anpassen", "Adjust Weighting") }
    var weightLabel: String { t("Gewichtung", "Weight") }
    var weightExamples: String { t("Beispiele: 1, 0.5, 1/20, 2", "Examples: 1, 0.5, 1/20, 2") }
    var resetToDefaultWeight: String { t("Zurücksetzen", "Reset") }
    var saveWeight: String { t("Speichern", "Save") }
    var weightingNotePartial: String {
        t(
            "Hinweis: Für Noten ohne API-Gewichtung wird kein automatischer Gesamtschnitt berechnet. Tippe auf eine Note, um eine lokale Gewichtung (z.B. 1, 0.5, 1/20) zu setzen.",
            "Note: Grades missing API weights are excluded from automatic overall averages. Tap any grade to set a local weight (e.g. 1, 0.5, 1/20)."
        )
    }

    // BMS Promotion
    var bmsHeaderTitle: String { t("BMS Promotions-Check", "BMS Promotion Check") }
    var bmsPassedTitle: String { t("Semester bestanden", "Semester Passed") }
    var bmsFailedTitle: String { t("Du bestehst dieses Semester nicht", "You will not pass this semester") }
    var bmsPassedSubtitle: String { t("Alle drei BMS-Promotionskriterien sind erfüllt.", "All three BMS promotion criteria are currently met.") }
    var bmsFailedSubtitle: String { t("Mindestens ein Promotionskriterium ist nicht erfüllt.", "One or more BMS promotion criteria are not met.") }
    var bmsCriterionAverage: String { t("Gesamtschnitt aller Fächer ≥ 4.0", "Overall subject average ≥ 4.0") }
    var bmsCriterionBelowFourCount: String { t("Max. 2 ungenügende Fächer (< 4.0)", "At most 2 subjects below 4.0") }
    var bmsCriterionDeficit: String { t("Max. 2.0 Minuspunkte unter 4.0", "At most 2.0 total deficit below 4.0") }
    var bmsRoundToggle: String { t("Fachnoten auf 0.5 runden (BMV)", "Round subject grades to 0.5") }
    var bmsSubjectsHeader: String { t("BMS-Fächer & Durchschnitte", "BMS Subjects & Averages") }
    var bmsSelectSubjects: String { t("Fächer auswählen", "Select Subjects") }
    var bmsNoSubjectsMessage: String {
        t(
            "Keine BMS-Fächer automatisch erkannt oder ausgewählt. Wähle unter «Fächer auswählen» deine BMS-Fächer aus den Extranet-Noten.",
            "No BMS subjects were automatically detected or selected. Use 'Select Subjects' to include your BMS subjects from Extranet."
        )
    }
    var bmsEqualWeightHint: String { t("Ungewichteter Fachextrakt (API ohne Gewichte)", "Equal-weighted (no API weights)") }

    // Grade Calculator
    var calcImportTitle: String { t("Aus Fach vorladen", "Load from Subject") }
    var calcBlankEntry: String { t("Leere Berechnung", "Blank Calculation") }
    var calcEntriesTitle: String { t("Noten & Gewichtungen", "Grades & Weights") }
    var calcAddEntry: String { t("Note hinzufügen", "Add Grade") }
    var calcGradePlaceholder: String { t("Note (1.0–6.0)", "Grade (1.0–6.0)") }
    var calcWeightPlaceholder: String { t("Gewicht (1, 0.5, 1/20)", "Weight (1, 0.5, 1/20)") }
    var calcCurrentAverage: String { t("Aktueller Schnitt", "Current Average") }
    var calcHalfGradeRounded: String { t("Zeugnisnote (0.5)", "Half-Grade (0.5)") }
    var calcTargetTitle: String { t("Wunschnoten-Rechner", "Target Grade Calculator") }
    var calcTargetGradeLabel: String { t("Wunschschnitt", "Target Average") }
    var calcNextWeightLabel: String { t("Gewicht nächste Prüfung", "Next Exam Weight") }
    var calcRequiredLabel: String { t("Benötigte Note", "Required Grade") }
    func calcAlreadySecured(_ score: String) -> String {
        t("Bereits gesichert (mind. \(score) nötig)", "Already secured (min. \(score) needed)")
    }
    func calcImpossible(_ score: String) -> String {
        t("Nicht erreichbar (\(score) > 6.0)", "Not achievable (\(score) > 6.0)")
    }

    // MARK: - Working Hours
    var hoursEyebrow: String { t("ZEITERFASSUNG", "TIMESHEET BALANCES") }
    var hoursTitle: String { t("Arbeitszeit", "Working Hours") }
    var extranetNotConnectedHours: String {
        t(
            "Melde dich mit deinem Bbc-Extranet an, um heutige Arbeitszeiten, Wochen-/Monatssummen, Gleitzeit und Monatsabschlüsse zu sehen.",
            "Sign in with your BBCAG Extranet account to view today's logged hours, weekly/monthly totals, flextime balances, and monthly completions."
        )
    }
    var metricFlextime: String { t("Gleitzeit", "Flextime") }
    var metricVacation: String { t("Ferien", "Vacation") }
    var metricCompDays: String { t("Kompensation", "Comp Days") }
    var noEntriesToday: String { t("Heute noch keine Stempelungen erfasst.", "No time entries recorded today.") }
    var dailyTarget: String { t("Tagessoll", "Daily Target") }
    var periodsWorkModel: String { t("Perioden & Arbeitszeitmodell", "Periods & Work Model") }
    var thisWeek: String { t("Diese Woche", "This Week") }
    var thisMonthLogged: String { t("Dieser Monat (erfasst)", "This Month (Logged)") }
    func targetPrefix(_ formatted: String) -> String { t("Soll \(formatted)", "Target \(formatted)") }
    var monthlyCompletions: String { t("Monatsabschlüsse", "Monthly Completions") }
    var noCompletions: String { t("Keine Monatsabschlüsse gefunden.", "No monthly completion records found.") }
    var recordEditHours: String { t("Arbeitszeit erfassen / bearbeiten", "Record or Edit Hours") }

    // MARK: - Calendar
    var calendarICSHint: String {
        t(
            "Das Extranet bietet keine Stundenplan-API. Füge in den Einstellungen eine .ics-Feed-URL hinzu, um Lektionen anzuzeigen.",
            "Extranet does not expose a lesson timetable API. Add an .ics timetable feed in Settings to show class lessons here."
        )
    }
    var noCalendarEventsTitle: String { t("Keine anstehenden Termine", "No Upcoming Events") }
    var noCalendarEventsBody: String {
        t(
            "Keine Moodle-Abgaben, Bbc-Schultage oder iCal-Lektionen im kommenden Zeitraum.",
            "No Moodle deadlines, Extranet school days, or iCal timetable lessons were found in the upcoming window."
        )
    }
    var noEventsDay: String { t("Keine Termine an diesem Tag.", "No events scheduled for this day.") }

    // MARK: - Courses
    var moodleNotConnected: String {
        t(
            "Melde dich mit deinem Bbc-Moodle-Konto an, um Kurse, Unterlagen, Abgaben und Ankündigungen zu sehen.",
            "Sign in with your BBCAG Moodle account to browse enrolled courses, download course documents, track assignments, and read announcements."
        )
    }
    var searchCoursesPrompt: String { t("Kurse durchsuchen", "Search courses") }
    var noMatchingCourses: String { t("Keine passenden Kurse", "No Matching Courses") }
    var openCourseMoodle: String { t("Kurs in Moodle öffnen", "Open Course in Moodle") }
    var openAssignmentMoodle: String { t("Aufgabe in Moodle öffnen", "Open Assignment in Moodle") }
    var segMaterials: String { t("Unterlagen", "Materials") }
    var segAssignments: String { t("Aufgaben", "Assignments") }
    var segAnnouncements: String { t("Ankündigungen", "Announcements") }
    var loadingMaterials: String { t("Kursunterlagen werden geladen…", "Loading course materials…") }
    var noMaterials: String { t("Keine Unterlagen vorhanden", "No Materials Listed") }
    var noAssignments: String { t("Keine Aufgaben", "No Assignments") }
    var noAnnouncements: String { t("Keine Ankündigungen", "No Announcements") }

    // MARK: - Settings
    var settingsAccounts: String { t("Konten", "Accounts") }
    var settingsSync: String { t("Synchronisation", "Synchronization") }
    var lastSyncLabel: String { t("Letzte Synchronisation", "Last Successful Sync") }
    var neverLabel: String { t("Nie", "Never") }
    var syncNow: String { t("Jetzt synchronisieren", "Synchronize Now") }
    var syncingNow: String { t("Synchronisiere…", "Synchronizing…") }
    var settingsTimetable: String { t("Stundenplan-Feed (.ics)", "Timetable Feed (.ics)") }
    var saveAndSync: String { t("Speichern & laden", "Save & Sync Feed") }
    var clearLabel: String { t("Leeren", "Clear") }
    var settingsDisplay: String { t("Anzeige & Sprache", "Display & Language") }
    var languageLabel: String { t("Sprache", "Language") }
    var appearanceLabel: String { t("Erscheinungsbild", "Appearance") }
    var defaultCalendarLabel: String { t("Standard-Kalenderansicht", "Default Calendar View") }
    var showSchoolDaysLabel: String { t("Extranet-Schultage anzeigen", "Show Extranet School Days") }
    var settingsCache: String { t("Offline-Cache", "Offline Cache") }
    var cacheSizeLabel: String { t("Speichergrösse", "Cached Snapshot Size") }
    var clearCacheButton: String { t("Lokalen Cache leeren", "Clear Local Cache") }
    var settingsAbout: String { t("Über die App", "About") }
    var versionLabel: String { t("Version", "Version") }
    var signOutAll: String { t("Alle Konten abmelden", "Sign Out All Accounts") }

    // MARK: - Course Detail & Onboarding
    var downloadFile: String { t("Datei herunterladen", "Download File") }
    var noMaterialsMessage: String {
        t(
            "Für diesen Kurs wurden keine herunterladbaren Dateien oder Module gefunden.",
            "No downloadable files or course modules were returned for this course."
        )
    }
    var noAssignmentsMessage: String {
        t(
            "Für diesen Kurs sind aktuell keine Aufgaben eingetragen.",
            "No assignments are currently listed for this course."
        )
    }
    var noAnnouncementsMessage: String {
        t(
            "Im Ankündigungsforum dieses Kurses wurden keine aktuellen Beiträge gefunden.",
            "No recent posts were found in this course's announcements forum."
        )
    }
    var connectSubtitle: String {
        t(
            "Verbinde deine Bbc-Konten. Alle Tokens bleiben lokal auf deinem iPhone im Apple Keychain gespeichert.",
            "Connect your BBCAG accounts. All tokens remain stored locally on your iPhone in the Apple Keychain."
        )
    }
    var extranetSubtitle: String {
        t(
            "Noten, Arbeitszeit, Monatsabschlüsse, Mitteilungen",
            "Grades, working hours, monthly completions, notifications"
        )
    }
    var openingExtranetLogin: String { t("Extranet-Anmeldung wird geöffnet…", "Opening Extranet Login…") }
    var signInExtranet: String { t("Mit Bbc-Extranet anmelden", "Sign In with BBCAG Extranet") }
    var moodleSubtitle: String {
        t(
            "Kurse, Unterlagen, Aufgaben, Abgaben, Ankündigungen",
            "Courses, materials, assignments, deadlines, announcements"
        )
    }
    var connectingMoodle: String { t("Verbinde mit Moodle…", "Connecting to Moodle…") }
    var signInMoodleSSO: String { t("Mit Microsoft 365 / SSO anmelden", "Sign In with Microsoft 365 / SSO") }
    var moodleLocalCredsHint: String {
        t(
            "Nur für lokale Moodle-Konten. Dein Passwort wird einmalig gegen ein Web-Services-Token getauscht und nie gespeichert.",
            "Only for local Moodle accounts. Your password is exchanged once for a Web Services token and is never stored."
        )
    }
    var signInWithCredentials: String { t("Mit Zugangsdaten anmelden", "Sign In with Credentials") }
    var usernamePlaceholder: String { t("Benutzername", "Username") }
    var passwordPlaceholder: String { t("Passwort", "Password") }
    var sessionExpiredMessage: String { t("Sitzung abgelaufen. Bitte melde dich erneut an.", "Session expired. Please sign in again.") }
    var moodleLocalDisclosure: String { t("Lokales Moodle-Konto (Benutzername & Passwort)", "Local Moodle Username & Password") }

    // MARK: - Calendar Sources & Outlook Picker
    var calendarSourcesNav: String { t("Kalender & Outlook", "Calendars & Outlook") }
    var calendarsButtonLabel: String { t("Kalender", "Calendars") }
    var outlookDeviceSection: String { t("Outlook & iOS-Kalender", "Outlook & iOS Calendars") }
    var outlookConnectPrompt: String {
        t(
            "Verbinde deine in iOS Synchronisierten Outlook- oder Exchange-Kalender, um auszuwählen, welche Kalender angezeigt werden.",
            "Grant calendar access to pick which synced Outlook, Exchange, and iOS calendars appear here."
        )
    }
    var connectOutlookCalendars: String { t("Outlook & iOS-Kalender verbinden", "Connect Outlook & iOS Calendars") }
    var refreshCalendarsLabel: String { t("Kalender aktualisieren", "Refresh Calendars") }
    var outlookCalendarsGroup: String { t("Outlook-Kalender", "Outlook Calendars") }
    var otherCalendarsGroup: String { t("Weitere Kalender", "Other Calendars") }
    var calendarAccessDenied: String {
        t(
            "Kalenderzugriff wurde verweigert. Aktiviere den Zugriff in den iOS-Einstellungen unter Datenschutz → Kalender.",
            "Calendar access was denied. Enable access in iOS Settings under Privacy & Security → Calendars."
        )
    }
    var outlookFeedsSection: String { t("Outlook ICS-Links (Optional)", "Outlook ICS Links (Optional)") }
    var outlookFeedsFooter: String {
        t(
            "Falls dein Outlook-Konto nicht in Apple Kalender eingerichtet ist, kannst du unter Outlook im Web → Freigegebene Kalender einen HTTPS-.ics-Link kopieren und hier hinzufügen.",
            "If your Outlook account is not synced in iOS Mail/Calendar settings, publish a read-only HTTPS .ics link in Outlook Web and add it here."
        )
    }
    var addOutlookFeed: String { t("Outlook-Feed hinzufügen", "Add Outlook Feed") }
    var feedNamePlaceholder: String { t("Name (z.B. Outlook Arbeit)", "Name (e.g. Outlook Work)") }
    var feedURLPlaceholder: String { "https://outlook.office365.com/.../calendar.ics" }
    var addLabel: String { t("Hinzufügen", "Add") }

    // MARK: - Overview Customization, Exams, SBB & Weather
    var customizeOverview: String { t("Übersicht anpassen", "Customize Overview") }
    var overviewWidgetsSection: String { t("Module & Reihenfolge", "Widgets & Order") }
    var upcomingExamsTitle: String { t("Anstehende Prüfungen", "Upcoming Exams") }
    var noUpcomingExams: String { t("Keine anstehenden Prüfungen erfasst.", "No upcoming exams scheduled.") }
    var addExamLabel: String { t("Prüfung hinzufügen", "Add Exam") }
    var examTitlePlaceholder: String { t("Prüfung (z.B. LB2 Netzwerke)", "Exam title") }
    var examSubjectPlaceholder: String { t("Fach / Modul (z.B. M117)", "Subject / Module") }
    var examLocationPlaceholder: String { t("Raum / Ort (optional)", "Room / Location (optional)") }
    var manualExamsSection: String { t("Eigene Prüfungen", "Custom Exams") }
    var trainTodayTitle: String { t("Zug heute", "Train Today") }
    var configureRoutePrompt: String { t("Verbindung oder manuelle Züge festlegen", "Set home & workplace stations or manual trains") }
    var homeStationLabel: String { t("Bahnhof Zuhause", "Home Station") }
    var workplaceStationLabel: String { t("Bahnhof Arbeitsort / Schule", "Workplace / School Station") }
    var searchStationPlaceholder: String { t("Bahnhof suchen (z.B. Bern)", "Search station (e.g. Bern)") }
    var reverseDirectionLabel: String { t("Richtung umkehren", "Reverse Direction") }
    var preferredTrainLabel: String { t("Gewählter Zug", "Selected Train") }
    var tapToPinTrainHint: String { t("Verbindung antippen, um sie als Stammzug zu fixieren", "Tap a connection to pin your usual train") }
    var clearPreferredTrain: String { t("Auswahl aufheben", "Clear Selection") }
    var manualTrainsSection: String { t("Manuelle Zugverbindungen", "Manual Train Entries") }
    var trainLinePlaceholder: String { t("Linie (z.B. S3, IC 1)", "Line (e.g. S3, IC 1)") }
    var trainDeparturePlaceholder: String { t("Ab (z.B. 07:12)", "Dep (e.g. 07:12)") }
    var trainArrivalPlaceholder: String { t("An (z.B. 07:38)", "Arr (e.g. 07:38)") }
    var trainPlatformPlaceholder: String { t("Gleis (optional)", "Platform (optional)") }
    var weatherTitle: String { t("Wetter", "Weather") }
    var homeWeatherLabel: String { t("Zuhause", "Home") }
    var workplaceWeatherLabel: String { t("Arbeitsort", "Workplace") }
    var configureWeatherPrompt: String { t("Orte für Zuhause & Arbeitsort festlegen", "Set locations for home & workplace") }
    var searchCityPlaceholder: String { t("Ort suchen (z.B. Bern, Zürich)", "Search city (e.g. Bern, Zurich)") }
    var platformAbbrev: String { t("Gl.", "Pl.") }
    var targetArrivalToggle: String { t("Ankunftszeit festlegen", "Set Arrival Time") }
    var arriveByPrefix: String { t("Ankunft bis", "Arrive by") }
    var departFromPrefix: String { t("Abfahrt ab", "Depart from") }
    var commuteMorning: String { t("Morgen", "Morning") }
    var commuteEvening: String { t("Abend", "Evening") }
    var morningArrivalToggle: String { t("Morgen: Ankunft bis", "Morning: Arrive by") }
    var eveningDepartureToggle: String { t("Abend: Abfahrt ab", "Evening: Depart from") }
    var bbcCampusesLabel: String { t("Bbc-Standort wählen", "Choose Bbc Campus") }
    var showStopsDetails: String { t("Verbindungsdetails", "Connection Details") }
    var transferLabel: String { t("Umsteigen", "Transfer") }
    var directLabel: String { t("Direkt", "Direct") }
    var walkLabel: String { t("Fussweg", "Walk") }
    var resetToDefaults: String { t("Standard wiederherstellen", "Reset to Defaults") }
    var dragToReorderHint: String { t("Zum Sortieren halten und ziehen", "Drag handles to reorder") }

    // MARK: - Onboarding
    var onboardingWelcomeTitle: String { t("Willkommen bei BbcStudent", "Welcome to BbcStudent") }
    var onboardingWelcomeBody: String {
        t(
            "Dein ruhiger Lernbegleiter für Noten, Arbeitszeit, SBB-Pendelweg, TAM-Stundenplan und Abgaben.",
            "Your calm companion for grades, working hours, SBB commute, TAM timetable, and deadlines."
        )
    }
    var onboardingStepLanguage: String { t("Sprache & Design", "Language & Appearance") }
    var onboardingStepSchool: String { t("Standort & BMS-Schule", "Campus & BMS School") }
    var onboardingStepLocationCommute: String { t("Standort, Pendelweg & Wetter", "Campus, Commute & Weather") }
    var onboardingStepAccounts: String { t("Konten verbinden", "Connect Accounts") }
    var onboardingStepCommute: String { t("Pendelweg & Wetter", "Commute & Weather") }
    var onboardingStepNotifications: String { t("Mitteilungen", "Notifications") }
    var onboardingNext: String { t("Weiter", "Next") }
    var onboardingBack: String { t("Zurück", "Back") }
    var onboardingFinish: String { t("Einrichtung abschliessen", "Finish Setup") }
    var onboardingSkip: String { t("Überspringen", "Skip") }
    var replayOnboardingLabel: String { t("Onboarding wiederholen", "Replay Onboarding") }

    // MARK: - TAM Intranet (BMS)
    var tamIntranetTitle: String { t("TAM Intranet", "TAM Intranet") }
    var tamSchoolPickerLabel: String { t("TAM-Schule wählen", "Choose TAM School") }
    var tamOpenPortal: String { t("TAM Intranet öffnen", "Open TAM Intranet") }
    var tamOpenGrades: String { t("BMS Noten in TAM öffnen", "Open BMS Grades in TAM") }
    var tamOpenTimetable: String { t("Stundenplan in TAM öffnen", "Open Timetable in TAM") }
    var tamICSPlaceholder: String { t("TAM Stundenplan .ics Link (optional)", "TAM Timetable .ics Link (optional)") }
    var tamSchoolCustomPlaceholder: String { t("Eigenes Schulkürzel (z.B. bmz)", "Custom school slug (e.g. bmz)") }

    // MARK: - Grades, Schools & Berufsschule
    var segAllGrades: String { t("Alle", "All") }
    var segBerufsschule: String { t("Berufsschule", "Vocational") }
    var schoolAveragesHeader: String { t("Durchschnitt pro Schule", "Average by School") }
    var subjectAveragesHeader: String { t("Durchschnitt pro Fach", "Average by Subject") }
    var berufsschuleSelectSubjects: String { t("Berufsschul-Fächer wählen", "Select Vocational Subjects") }
    var berufsschuleHeaderTitle: String { t("Berufsschule & Bbc", "Vocational School & Bbc") }
    var berufsschuleSubjectsHeader: String { t("Berufsschul-Fächer & Module", "Vocational Subjects & Modules") }
    var berufsschuleNoSubjectsMessage: String {
        t(
            "Keine Berufsschul-Fächer erkannt oder ausgewählt. Wähle unter «Berufsschul-Fächer wählen» deine Module aus.",
            "No vocational subjects were detected or selected. Use 'Select Vocational Subjects' to include your modules."
        )
    }
    var bmsSchoolLabel: String { "BMS" }
    var berufsschuleSchoolLabel: String { t("Berufsschule / Bbc", "Vocational / Bbc") }
    var passedShort: String { t("Bestanden", "Passed") }
    var modulesLabel: String { t("Module", "Modules") }
    func subjectsCountLabel(_ count: Int) -> String { t("\(count) Fächer", "\(count) subjects") }
    func gradesCountLabel(_ count: Int) -> String { t("\(count) Noten", "\(count) grades") }

    // MARK: - Smart Calendar Split & Cancellations
    var stundenplanModeTitle: String { t("Stundenplan (Mo / Di)", "Timetable (Mon / Tue)") }
    var workCalendarModeTitle: String { t("Arbeitskalender (Mi – Fr)", "Work Calendar (Wed – Fri)") }
    var allEventsModeTitle: String { t("Alle Termine", "All Events") }
    var smartScheduleSplitToggle: String { t("Mo/Di Stundenplan · Mi–Fr Kalender", "Mon/Tue Timetable · Wed–Fri Calendar") }
    var lessonCancelledBadge: String { t("Fällt aus", "Cancelled") }
    var trainCancelledBadge: String { t("Ausfall", "Cancelled") }

    // MARK: - Personal Reminders
    var remindersTitle: String { t("Erinnerungen", "Reminders") }
    var addReminderLabel: String { t("Erinnerung hinzufügen", "Add Reminder") }
    var reminderTitlePlaceholder: String { t("Erinnerung (z.B. Notenauszug abgeben)", "Reminder title") }
    var reminderSubjectPlaceholder: String { t("Fach / Kontext (optional)", "Subject / Context (optional)") }
    var reminderDueDateLabel: String { t("Frist", "Deadline") }
    var noRemindersMessage: String { t("Keine offenen Erinnerungen.", "No open reminders.") }
    var notifyDeadlineToggle: String { t("Bei Frist benachrichtigen", "Notify at deadline") }
    var completedRemindersHeader: String { t("Erledigt", "Completed") }
    func openRemindersCount(_ count: Int) -> String { t("\(count) offen", "\(count) open") }

    // MARK: - Notifications Settings
    var settingsNotifications: String { t("Benachrichtigungen", "Notifications") }
    var enableNotificationsLabel: String { t("Mitteilungen aktivieren", "Enable Notifications") }
    var notifNewGradesLabel: String { t("Neue Noten", "New Grades") }
    var notifCancelledLessonLabel: String { t("Lektionsausfall (Mo/Di)", "Cancelled Lessons (Mon/Tue)") }
    var notifCancelledTrainLabel: String { t("Zugausfall / Verspätung (SBB)", "Cancelled / Delayed Trains (SBB)") }
    var notifExtranetApprovalLabel: String { t("Extranet-Freigaben & Notenauszug", "Extranet Approvals & Grade Reports") }
    var notifMonthlyTimeLabel: String { t("Monatsabschluss Arbeitszeit", "Monthly Time Submission") }
    var notifRemindersLabel: String { t("Eigene Erinnerungen", "Personal Reminders") }

    // MARK: - Unified Settings Tabs, Privacy, Custom Search, Ausfälle & TAM Guidance
    var settingsTabOverview: String { t("Übersicht", "Overview") }
    var settingsTabConnections: String { t("Verbindungen", "Connections") }
    var settingsTabNotifications: String { t("Mitteilungen", "Notifications") }
    var settingsTabGeneral: String { t("Allgemein", "General") }

    var settingsPrivacy: String { t("Datenschutz & Telemetrie", "Privacy & Telemetry") }
    var privacyLocalTitle: String { t("100% Lokal · Keine Telemetrie", "100% Local · Zero Telemetry") }
    var privacyLocalBody: String {
        t(
            "Alle Daten, Einstellungen, Erinnerungen und Zugangsdaten bleiben ausschliesslich lokal auf diesem Gerät. Es werden keinerlei Nutzungsdaten oder Telemetrie gesammelt.",
            "All data, preferences, reminders, and credentials stay strictly on this device. Zero analytics or telemetry are collected."
        )
    }
    var keychainZeroTrackingNote: String {
        t(
            "Zugangsdaten und OAuth-Tokens bleiben lokal in der Apple Keychain gespeichert und werden nur an offizielle Endpunkte gesendet.",
            "Credentials and OAuth tokens remain stored locally in the Apple Keychain and are sent only to official endpoints."
        )
    }

    func useCustomPlaceLabel(_ query: String) -> String {
        t("\"\(query)\" übernehmen", "Use \"\(query)\"")
    }
    var searchAnyPlaceHint: String {
        t(
            "Beliebigen Ort oder Bahnhof in der Schweiz suchen oder direkt eingeben",
            "Search any Swiss town or station, or enter it directly"
        )
    }

    var trainCancelledBannerTitle: String { t("ZUGAUSFALL", "TRAIN CANCELLED") }
    var trainCancelledFallbackHint: String {
        t("Verbindung fällt aus, Alternativverbindung wählen", "Connection cancelled, choose an alternative")
    }
    var lessonCancelledBannerTitle: String { t("LEKTION FÄLLT AUS", "LESSON CANCELLED") }
    func cancellationsCountBadge(_ count: Int) -> String {
        t(count == 1 ? "1 Ausfall" : "\(count) Ausfälle", count == 1 ? "1 Cancellation" : "\(count) Cancellations")
    }

    var tamApiInfoNote: String {
        t(
            "TAM Intranet hat keine öffentliche Noten-API. Der Stundenplan synchronisiert über den persönlichen .ics-Link (rest/ics/…/calendar.ics); das Notenbuch öffnet im angemeldeten Web-Portal.",
            "TAM Intranet has no public grades API. Timetable syncs via your personal .ics link (rest/ics/…/calendar.ics); grades open in the authenticated web portal."
        )
    }
    var configureTAMInSettingsLabel: String { t("TAM in Einstellungen verwalten", "Manage TAM in Settings") }
    var smartCalendarSectionLabel: String { t("Intelligenter Kalender", "Smart Calendar") }

    // MARK: - 3-School Grades, Manual Entry, TAM Sync, Reset & MeteoSwiss
    var segBbcGrades: String { t("Bbc Noten", "Bbc Grades") }
    var showBMSTabLabel: String { t("BMS-Tab anzeigen", "Show BMS Tab") }
    var openCalculatorLabel: String { t("Rechner", "Calculator") }
    var addManualGradeLabel: String { t("Note erfassen", "Add Grade") }
    var gradeSubjectPlaceholder: String { t("Fach / Modul (z.B. M187, Mathematik)", "Subject / Module (e.g. M187, Math)") }
    var gradeTitlePlaceholder: String { t("Prüfung / Beschreibung", "Exam / Description") }
    var gradeValuePlaceholder: String { t("Note (1.0 – 6.0)", "Grade (1.0 – 6.0)") }
    var manualBadgeLabel: String { t("Manuell", "Manual") }
    var expandGradesHint: String { t("Tippen für alle Noten", "Tap to view past grades") }
    var bbcGradesSelectSubjects: String { t("Bbc / ÜK-Module wählen", "Select Bbc / ÜK Modules") }
    var tamSignInAndSync: String { t("In TAM anmelden & synchronisieren", "Sign in & Sync TAM") }
    var tamDisconnectLabel: String { t("TAM trennen & Daten löschen", "Disconnect TAM & Clear Data") }
    var tamImportCurrentPage: String { t("Aktuelle Seite importieren", "Import Current Page") }
    var tamSyncingMessage: String { t("Daten werden aus TAM geladen…", "Importing timetable & grades from TAM…") }
    var tamLoginPrompt: String {
        t(
            "Melde dich bei TAM an, damit Stundenplan & Noten direkt übernommen werden.",
            "Sign in to TAM to sync your timetable & grades automatically."
        )
    }
    func tamImportedSummary(lessons: Int, grades: Int) -> String {
        t("\(lessons) Lektionen · \(grades) Noten", "\(lessons) lessons · \(grades) grades")
    }
    var resetAllLocalDataButton: String { t("Lokale Daten zurücksetzen", "Reset Local Data") }
    var resetAllLocalDataConfirm: String {
        t(
            "Alle lokalen Einstellungen, zwischengespeicherten Daten und manuelle Einträge zurücksetzen?",
            "Reset all local preferences, cached data, and manual entries?"
        )
    }
    var meteoSwissAttribution: String { "MeteoSwiss" }

    // MARK: - Auth Flows, Modals & Calendar Connections
    var outlookConnectInSettingsHint: String { t("Verbinde Outlook oder iOS-Kalender unter Einstellungen → Verbindungen.", "Connect Outlook or iOS Calendars in Settings → Connections.") }
    var onboardingSkipStep: String { t("Später verbinden", "Skip for now") }
    var addExamSheetTitle: String { t("Neue Prüfung", "New Exam") }
    var addReminderSheetTitle: String { t("Neue Erinnerung", "New Reminder") }
    var examDateTimeLabel: String { t("Datum & Uhrzeit", "Date & Time") }
    var outlookConnectionSection: String { t("Microsoft Outlook / Exchange", "Microsoft Outlook / Exchange") }
    var manageCalendarsLabel: String { t("Kalender auswählen", "Select Calendars") }
    var displayNameLabel: String { t("Dein Name", "Your Name") }
    var displayNamePlaceholder: String { t("Benutzername oder Vorname", "Username or first name") }
    var fileUnavailableTitle: String { t("Datei nicht verfügbar", "File Unavailable") }
    var fileUnavailableMessage: String {
        t(
            "Die heruntergeladene Datei konnte nicht geöffnet werden. Bitte lade sie erneut herunter.",
            "The downloaded file could not be opened. Please download it again."
        )
    }
}
