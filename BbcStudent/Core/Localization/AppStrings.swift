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
        return t("Lernenden-Dashboard", "Student Dashboard")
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
}
