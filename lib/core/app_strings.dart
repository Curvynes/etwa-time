import 'package:intl/intl.dart';

/// User-selectable app display language (`Deutsch` or `English`).
enum AppLanguage {
  german('de', 'Deutsch'),
  english('en', 'English');

  const AppLanguage(this.code, this.displayLabel);

  final String code;
  final String displayLabel;

  String get localeTag => this == AppLanguage.german ? 'de_CH' : 'en_GB';

  String toJson() => code;

  static AppLanguage fromJson(dynamic value) {
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'en' || lower == 'english') return AppLanguage.english;
      if (lower == 'de' || lower == 'german' || lower == 'deutsch') {
        return AppLanguage.german;
      }
    }
    return AppLanguage.german;
  }
}

/// Centralized Swiss German (DE) and English (EN) UI copy following BBC Brand Portal Schreibregeln.
/// Zero em dashes and zero UI emojis.
class L10n {
  const L10n(this.language);

  final AppLanguage language;

  String _t(String de, String en) => language == AppLanguage.german ? de : en;

  // MARK: - Tabs & Navigation
  String get tabDashboard => _t('Übersicht', 'Dashboard');
  String get tabGrades => _t('Noten', 'Grades');
  String get tabHours => _t('Arbeitszeit', 'Hours');
  String get tabCalendar => _t('Kalender', 'Calendar');
  String get tabCourses => _t('Kurse', 'Courses');

  String get navOverview => _t('Übersicht', 'Overview');
  String get navGrades => _t('Noten', 'Grades');
  String get navHours => _t('Arbeitszeit', 'Working Hours');
  String get navCalendar => _t('Kalender', 'Calendar');
  String get navCourses => _t('Kurse', 'Courses');
  String get navSettings => _t('Einstellungen', 'Settings');
  String get navConnectAccounts => _t('Konten verbinden', 'Connect Accounts');

  // MARK: - Common Actions & States
  String get done => _t('Fertig', 'Done');
  String get cancel => _t('Abbrechen', 'Cancel');
  String get retry => _t('Erneut', 'Retry');
  String get signIn => _t('Anmelden', 'Sign In');
  String get signOut => _t('Abmelden', 'Sign Out');
  String get connect => _t('Verbinden', 'Connect');
  String connectService(String name) => _t('$name verbinden', 'Connect $name');
  String get reconnect => _t('Neu verbinden', 'Reconnect');
  String get open => _t('Öffnen', 'Open');
  String get today => _t('Heute', 'Today');
  String get allDay => _t('Ganztägig', 'All day');
  String get cached => _t('Zwischengespeichert', 'Cached');
  String get live => _t('Aktuell', 'Live');
  String get connected => _t('Verbunden', 'Connected');
  String get notConnected => _t('Nicht verbunden', 'Not Connected');
  String get connecting => _t('Verbinde...', 'Connecting...');
  String get expired => _t('Abgelaufen', 'Expired');
  String get errorLabel => _t('Fehler', 'Error');
  String get ongoing => _t('laufend', 'Ongoing');
  String get throughToday => _t('Stand heute', 'Through today');
  String get expandAll => _t('Alle öffnen', 'Expand all');
  String get collapseAll => _t('Alle schliessen', 'Collapse all');

  String syncedAt(String time) => _t('Stand $time', 'Synced $time');

  String cachedAt(String time) =>
      _t('Zwischengespeichert · $time', 'Cached · $time');

  String offlineCachedMessage(String? dateTime) {
    if (dateTime != null) {
      return _t(
        'Offline-Modus. Zwischengespeicherte Daten vom $dateTime.',
        'Offline mode. Displaying cached data from $dateTime.',
      );
    }
    return _t(
      'Offline-Modus. Verbinde dich mit dem Internet zum Synchronisieren.',
      'Offline mode. Connect to the internet to synchronize.',
    );
  }

  // MARK: - Dashboard
  String greeting(String? name) {
    final trimmed = name?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return _t('Hallo, $trimmed', 'Hello, $trimmed');
    }
    return _t('Hallo', 'Hello');
  }

  String get connectPromptTitle =>
      _t('Bbc-Konten verbinden', 'Connect your BBCAG accounts');
  String get connectPromptBody => _t(
        'Melde dich mit deinem Bbc-Extranet und Moodle an, um Noten, Arbeitszeiten, Abgaben und Kursunterlagen zentral anzuzeigen.',
        'Sign in with your BBCAG Extranet and Moodle accounts to view grades, working hours, deadlines, and course materials in one place.',
      );

  String get metricHoursToday => _t('Heute erfasst', 'Hours Today');
  String get metricLatestGrade => _t('Letzte Note', 'Latest Grade');
  String get metricDeadlines => _t('Abgaben', 'Deadlines');
  String get noData => _t('Keine Daten', 'No data');
  String get noGradesShort => _t('Keine Noten', 'No grades');
  String get upcomingShort => _t('Anstehend', 'Upcoming');

  String get todayAndNextUp => _t('Heute & Nächstes', 'Today & Next Up');
  String get noUpcomingEventsDash => _t(
        'Keine Lektionen, Schultage oder Moodle-Termine im kommenden Zeitraum.',
        'No scheduled lessons, school days, or Moodle calendar events in the upcoming window.',
      );
  String get upcomingDeadlines =>
      _t('Anstehende Moodle-Abgaben', 'Upcoming Moodle Deadlines');
  String get noUpcomingDeadlines => _t(
        'Keine anstehenden Aufgaben-Abgaben gefunden.',
        'No upcoming assignment deadlines found.',
      );
  String get recentAnnouncements =>
      _t('Mitteilungen & Updates', 'Recent Announcements & Updates');
  String get quickAccessCourses =>
      _t('Schnellzugriff: Kurse', 'Quick Access: Courses');
  String allCoursesCount(int count) => _t('Alle ($count)', 'All ($count)');

  // MARK: - Grades, Weights, Calculator & BMS
  String get gradesEyebrow => _t('EXTRANET GRADEBOOK', 'EXTRANET GRADEBOOK');
  String get academicOverview => _t('Notenübersicht', 'Academic Overview');
  String get noGradesTitle =>
      _t('Keine Extranet-Noten vorhanden', 'No Extranet Grades Returned');
  String get noGradesMessage => _t(
        'Die Extranet-API hat für dieses Konto keine Noten zurückgegeben. Du kannst das vollständige GradeBook in der Web-Ansicht prüfen.',
        'No grade entries were returned by the Extranet API for this account. You can check the full GradeBook directly in the authenticated web view.',
      );
  String get extranetNotConnectedGrades => _t(
        'Verbinde dein Bbc-Extranet-Konto, um erfasste Noten zu synchronisieren und das GradeBook zu öffnen.',
        'Connect your BBCAG Extranet account to synchronize recorded grades and open your official GradeBook.',
      );
  String get segGrades => _t('Noten', 'Grades');
  String get segBMS => 'BMS';
  String get segCalculator => _t('Rechner', 'Calculator');
  String get modeChronological => _t('Chronologisch', 'Chronological');
  String get modeByModule => _t('Nach Fach', 'By Subject');
  String get filterGradesPrompt => _t(
        'Fächer suchen',
        'Search subjects',
      );
  String get recordedLabel => _t('Erfasst', 'Recorded');
  String get latestLabel => _t('Neueste', 'Latest');
  String get averageLabel => _t('Schnitt', 'Average');
  String get weightedAvgLabel => _t('Gew. Schnitt', 'Weighted Avg');
  String get rulesInWeb => _t('Regeln im Web', 'Rules in web');
  String get openFullGradebook =>
      _t('Vollständiges GradeBook öffnen', 'Open Full GradeBook');
  String get moodleCourseTotals =>
      _t('Moodle Kursresultate', 'Moodle Course Totals');
  String get editWeightTitle => _t('Gewichtung anpassen', 'Adjust Weighting');
  String get weightLabel => _t('Gewichtung', 'Weight');
  String get weightExamples =>
      _t('Beispiele: 1, 0.5, 1/20, 2', 'Examples: 1, 0.5, 1/20, 2');
  String get resetToDefaultWeight => _t('Zurücksetzen', 'Reset');
  String get saveWeight => _t('Speichern', 'Save');
  String get weightingNotePartial => _t(
        'Hinweis: Für Noten ohne API-Gewichtung wird kein automatischer Gesamtschnitt berechnet. Tippe auf eine Note, um eine lokale Gewichtung (z.B. 1, 0.5, 1/20) zu setzen.',
        'Note: Grades missing API weights are excluded from automatic overall averages. Tap any grade to set a local weight (e.g. 1, 0.5, 1/20).',
      );

  // BMS Promotion
  String get bmsHeaderTitle => _t('BMS Promotions-Check', 'BMS Promotion Check');
  String get bmsPassedTitle => _t('Semester bestanden', 'Semester Passed');
  String get bmsFailedTitle => _t(
        'Du bestehst dieses Semester nicht',
        'You will not pass this semester',
      );
  String get bmsPassedSubtitle => _t(
        'Alle drei BMS-Promotionskriterien sind erfüllt.',
        'All three BMS promotion criteria are currently met.',
      );
  String get bmsFailedSubtitle => _t(
        'Mindestens ein Promotionskriterium ist nicht erfüllt.',
        'One or more BMS promotion criteria are not met.',
      );
  String get bmsCriterionAverage =>
      _t('Gesamtschnitt aller Fächer >= 4.0', 'Overall subject average >= 4.0');
  String get bmsCriterionBelowFourCount =>
      _t('Max. 2 ungenügende Fächer (< 4.0)', 'At most 2 subjects below 4.0');
  String get bmsCriterionDeficit => _t(
        'Max. 2.0 Minuspunkte unter 4.0',
        'At most 2.0 total deficit below 4.0',
      );
  String get bmsRoundToggle =>
      _t('Fachnoten auf 0.5 runden (BMV)', 'Round subject grades to 0.5');
  String get bmsSubjectsHeader =>
      _t('BMS-Fächer & Durchschnitte', 'BMS Subjects & Averages');
  String get bmsSelectSubjects => _t('Fächer auswählen', 'Select Subjects');
  String get bmsNoSubjectsMessage => _t(
        'Keine BMS-Fächer automatisch erkannt oder ausgewählt. Wähle unter "Fächer auswählen" deine BMS-Fächer aus den Extranet-Noten.',
        'No BMS subjects were automatically detected or selected. Use "Select Subjects" to include your BMS subjects from Extranet.',
      );
  String get bmsEqualWeightHint => _t(
        'Ungewichteter Fachextrakt (API ohne Gewichte)',
        'Equal-weighted (no API weights)',
      );

  // Grade Calculator
  String get calcImportTitle => _t('Aus Fach vorladen', 'Load from Subject');
  String get calcBlankEntry => _t('Leere Berechnung', 'Blank Calculation');
  String get calcEntriesTitle => _t('Noten & Gewichtungen', 'Grades & Weights');
  String get calcAddEntry => _t('Note hinzufügen', 'Add Grade');
  String get calcGradePlaceholder => _t('Note (1.0 - 6.0)', 'Grade (1.0 - 6.0)');
  String get calcWeightPlaceholder =>
      _t('Gewicht (1, 0.5, 1/20)', 'Weight (1, 0.5, 1/20)');
  String get calcCurrentAverage => _t('Aktueller Schnitt', 'Current Average');
  String get calcHalfGradeRounded => _t('Zeugnisnote (0.5)', 'Half-Grade (0.5)');
  String get calcTargetTitle =>
      _t('Wunschnoten-Rechner', 'Target Grade Calculator');
  String get calcTargetGradeLabel => _t('Wunschschnitt', 'Target Average');
  String get calcNextWeightLabel =>
      _t('Gewicht nächste Prüfung', 'Next Exam Weight');
  String get calcRequiredLabel => _t('Benötigte Note', 'Required Grade');
  String calcAlreadySecured(String score) => _t(
        'Bereits gesichert (mind. $score nötig)',
        'Already secured (min. $score needed)',
      );
  String calcImpossible(String score) => _t(
        'Nicht erreichbar ($score > 6.0)',
        'Not achievable ($score > 6.0)',
      );

  // MARK: - Working Hours
  String get hoursEyebrow => _t('ZEITERFASSUNG', 'TIMESHEET BALANCES');
  String get hoursTitle => _t('Arbeitszeit', 'Working Hours');
  String get extranetNotConnectedHours => _t(
        'Melde dich mit deinem Bbc-Extranet an, um heutige Arbeitszeiten, Wochen-/Monatssummen, Gleitzeit und Monatsabschlüsse zu sehen.',
        'Sign in with your BBCAG Extranet account to view today\'s logged hours, weekly/monthly totals, flextime balances, and monthly completions.',
      );
  String get metricFlextime => _t('Gleitzeit', 'Flextime');
  String get metricVacation => _t('Ferien', 'Vacation');
  String get metricCompDays => _t('Kompensation', 'Comp Days');
  String get noEntriesToday =>
      _t('Heute noch keine Stempelungen erfasst.', 'No time entries recorded today.');
  String get dailyTarget => _t('Tagessoll', 'Daily Target');
  String get periodsWorkModel =>
      _t('Perioden & Arbeitszeitmodell', 'Periods & Work Model');
  String get thisWeek => _t('Diese Woche', 'This Week');
  String get thisMonthLogged =>
      _t('Dieser Monat (erfasst)', 'This Month (Logged)');
  String targetPrefix(String formatted) =>
      _t('Soll $formatted', 'Target $formatted');
  String get monthlyCompletions =>
      _t('Monatsabschlüsse', 'Monthly Completions');
  String get noCompletions =>
      _t('Keine Monatsabschlüsse gefunden.', 'No monthly completion records found.');
  String get recordEditHours =>
      _t('Arbeitszeit erfassen / bearbeiten', 'Record or Edit Hours');

  // MARK: - Calendar
  String get noCalendarEventsTitle =>
      _t('Keine anstehenden Termine', 'No Upcoming Events');
  String get noCalendarEventsBody => _t(
        'Keine Moodle-Abgaben, Bbc-Schultage oder iCal-Lektionen im kommenden Zeitraum.',
        'No Moodle deadlines, Extranet school days, or iCal timetable lessons were found in the upcoming window.',
      );
  String get noEventsDay =>
      _t('Keine Termine an diesem Tag.', 'No events scheduled for this day.');

  // MARK: - Courses
  String get moodleNotConnected => _t(
        'Melde dich mit deinem Bbc-Moodle-Konto an, um Kurse, Unterlagen, Abgaben und Ankündigungen zu sehen.',
        'Sign in with your BBCAG Moodle account to browse enrolled courses, download course documents, track assignments, and read announcements.',
      );
  String get searchCoursesPrompt =>
      _t('Kurse durchsuchen', 'Search courses');
  String get noMatchingCourses =>
      _t('Keine passenden Kurse', 'No Matching Courses');
  String get openCourseMoodle =>
      _t('Kurs in Moodle öffnen', 'Open Course in Moodle');
  String get openAssignmentMoodle =>
      _t('Aufgabe in Moodle öffnen', 'Open Assignment in Moodle');
  String get segMaterials => _t('Unterlagen', 'Materials');
  String get segAssignments => _t('Aufgaben', 'Assignments');
  String get segAnnouncements => _t('Ankündigungen', 'Announcements');
  String get loadingMaterials =>
      _t('Kursunterlagen werden geladen...', 'Loading course materials...');
  String get noMaterials =>
      _t('Keine Unterlagen vorhanden', 'No Materials Listed');
  String get noAssignments => _t('Keine Aufgaben', 'No Assignments');
  String get noAnnouncements => _t('Keine Ankündigungen', 'No Announcements');

  // MARK: - Settings
  String get settingsAccounts => _t('Konten', 'Accounts');
  String get settingsSync => _t('Synchronisation', 'Synchronization');
  String get lastSyncLabel =>
      _t('Letzte Synchronisation', 'Last Successful Sync');
  String get neverLabel => _t('Nie', 'Never');
  String get syncNow => _t('Jetzt synchronisieren', 'Synchronize Now');
  String get syncingNow => _t('Synchronisiere...', 'Synchronizing...');
  String get settingsTimetable =>
      _t('Stundenplan-Feed (.ics)', 'Timetable Feed (.ics)');
  String get saveAndSync => _t('Speichern & laden', 'Save & Sync Feed');
  String get clearLabel => _t('Leeren', 'Clear');
  String get settingsDisplay => _t('Anzeige & Sprache', 'Display & Language');
  String get languageLabel => _t('Sprache', 'Language');
  String get appearanceLabel => _t('Erscheinungsbild', 'Appearance');
  String get defaultCalendarLabel =>
      _t('Standard-Kalenderansicht', 'Default Calendar View');
  String get showSchoolDaysLabel =>
      _t('Extranet-Schultage anzeigen', 'Show Extranet School Days');
  String get settingsCache => _t('Offline-Cache', 'Offline Cache');
  String get cacheSizeLabel => _t('Speichergrösse', 'Cached Snapshot Size');
  String get clearCacheButton =>
      _t('Lokalen Cache leeren', 'Clear Local Cache');
  String get settingsAbout => _t('Über die App', 'About');
  String get versionLabel => _t('Version', 'Version');
  String get signOutAll => _t('Alle Konten abmelden', 'Sign Out All Accounts');

  // MARK: - Course Detail & Onboarding
  String get downloadFile => _t('Datei herunterladen', 'Download File');
  String get noMaterialsMessage => _t(
        'Für diesen Kurs wurden keine herunterladbaren Dateien oder Module gefunden.',
        'No downloadable files or course modules were returned for this course.',
      );
  String get noAssignmentsMessage => _t(
        'Für diesen Kurs sind aktuell keine Aufgaben eingetragen.',
        'No assignments are currently listed for this course.',
      );
  String get noAnnouncementsMessage => _t(
        'Im Ankündigungsforum dieses Kurses wurden keine aktuellen Beiträge gefunden.',
        'No recent posts were found in this course\'s announcements forum.',
      );
  String get connectSubtitle => _t(
        'Verbinde deine Bbc-Konten. Alle Tokens bleiben lokal auf deinem Gerät sicher gespeichert.',
        'Connect your BBCAG accounts. All tokens remain stored locally on your device.',
      );
  String get extranetSubtitle => _t(
        'Noten, Arbeitszeit, Monatsabschlüsse, Mitteilungen',
        'Grades, working hours, monthly completions, notifications',
      );
  String get openingExtranetLogin =>
      _t('Extranet-Anmeldung wird geöffnet...', 'Opening Extranet Login...');
  String get signInExtranet =>
      _t('Mit Bbc-Extranet anmelden', 'Sign In with BBCAG Extranet');
  String get moodleSubtitle => _t(
        'Kurse, Unterlagen, Aufgaben, Abgaben, Ankündigungen',
        'Courses, materials, assignments, deadlines, announcements',
      );
  String get connectingMoodle =>
      _t('Verbinde mit Moodle...', 'Connecting to Moodle...');
  String get signInMoodleSSO =>
      _t('Mit Microsoft 365 / SSO anmelden', 'Sign In with Microsoft 365 / SSO');
  String get moodleLocalCredsHint => _t(
        'Nur für lokale Moodle-Konten. Dein Passwort wird einmalig gegen ein Web-Services-Token getauscht und nie gespeichert.',
        'Only for local Moodle accounts. Your password is exchanged once for a Web Services token and is never stored.',
      );
  String get signInWithCredentials =>
      _t('Mit Zugangsdaten anmelden', 'Sign In with Credentials');
  String get usernamePlaceholder => _t('Benutzername', 'Username');
  String get passwordPlaceholder => _t('Passwort', 'Password');
  String get sessionExpiredMessage => _t(
        'Sitzung abgelaufen. Bitte melde dich erneut an.',
        'Session expired. Please sign in again.',
      );
  String get moodleLocalDisclosure => _t(
        'Lokales Moodle-Konto (Benutzername & Passwort)',
        'Local Moodle Username & Password',
      );

  // MARK: - Calendar Sources & Outlook Picker
  String get calendarSourcesNav =>
      _t('Kalender & Outlook', 'Calendars & Outlook');
  String get calendarsButtonLabel => _t('Kalender', 'Calendars');
  String get outlookDeviceSection =>
      _t('Outlook & Geräte-Kalender', 'Outlook & Device Calendars');
  String get outlookConnectPrompt => _t(
        'Verbinde deine auf dem Gerät synchronisierten Outlook- oder Exchange-Kalender, um auszuwählen, welche Kalender angezeigt werden.',
        'Grant calendar access to pick which synced Outlook, Exchange, and device calendars appear here.',
      );
  String get connectOutlookCalendars =>
      _t('Outlook & Geräte-Kalender verbinden', 'Connect Outlook & Device Calendars');
  String get refreshCalendarsLabel =>
      _t('Kalender aktualisieren', 'Refresh Calendars');
  String get outlookCalendarsGroup =>
      _t('Outlook-Kalender', 'Outlook Calendars');
  String get otherCalendarsGroup => _t('Weitere Kalender', 'Other Calendars');
  String get calendarAccessDenied => _t(
        'Kalenderzugriff wurde verweigert. Aktiviere den Zugriff in den Geräteeinstellungen unter Kalender.',
        'Calendar access was denied. Enable access in device Settings under Calendar permissions.',
      );
  String get outlookFeedsSection =>
      _t('Outlook ICS-Links (Optional)', 'Outlook ICS Links (Optional)');
  String get outlookFeedsFooter => _t(
        'Falls dein Outlook-Konto nicht im Gerätekalender eingerichtet ist, kannst du unter Outlook im Web einen HTTPS-.ics-Link kopieren und hier hinzufügen.',
        'If your Outlook account is not synced in device calendar settings, publish a read-only HTTPS .ics link in Outlook Web and add it here.',
      );
  String get addOutlookFeed =>
      _t('Outlook-Feed hinzufügen', 'Add Outlook Feed');
  String get feedNamePlaceholder =>
      _t('Name (z.B. Outlook Arbeit)', 'Name (e.g. Outlook Work)');
  String get feedURLPlaceholder =>
      'https://outlook.office365.com/.../calendar.ics';
  String get addLabel => _t('Hinzufügen', 'Add');

  // MARK: - Overview Customization, Exams, SBB & Weather
  String get customizeOverview =>
      _t('Übersicht anpassen', 'Customize Overview');
  String get overviewWidgetsSection =>
      _t('Module & Reihenfolge', 'Widgets & Order');
  String get upcomingExamsTitle =>
      _t('Anstehende Prüfungen', 'Upcoming Exams');
  String get noUpcomingExams =>
      _t('Keine anstehenden Prüfungen erfasst.', 'No upcoming exams scheduled.');
  String get addExamLabel => _t('Prüfung hinzufügen', 'Add Exam');
  String get examTitlePlaceholder =>
      _t('Prüfung (z.B. LB2 Netzwerke)', 'Exam title');
  String get examSubjectPlaceholder =>
      _t('Fach / Modul (z.B. M117)', 'Subject / Module');
  String get examLocationPlaceholder =>
      _t('Raum / Ort (optional)', 'Room / Location (optional)');
  String get manualExamsSection => _t('Eigene Prüfungen', 'Custom Exams');
  String get trainTodayTitle => _t('Zug heute', 'Train Today');
  String get configureRoutePrompt => _t(
        'Verbindung oder manuelle Züge festlegen',
        'Set home & workplace stations or manual trains',
      );
  String get noCommuteTimeSelectedTitle =>
      _t('Keine Fahrzeit aktiviert', 'No commute time selected');
  String get noCommuteTimeSelectedHint => _t(
        'Aktiviere Morgen oder Abend, um SBB-Verbindungen anzuzeigen.',
        'Enable Morning or Evening to show SBB connections.',
      );
  String get configureCommuteAction =>
      _t('Fahrzeiten anpassen', 'Configure times');
  String get homeStationLabel => _t('Bahnhof Zuhause', 'Home Station');
  String get workplaceStationLabel =>
      _t('Bahnhof Arbeitsort / Schule', 'Workplace / School Station');
  String get searchStationPlaceholder =>
      _t('Bahnhof suchen (z.B. Bern)', 'Search station (e.g. Bern)');
  String get reverseDirectionLabel =>
      _t('Richtung umkehren', 'Reverse Direction');
  String get preferredTrainLabel => _t('Gewählter Zug', 'Selected Train');
  String get tapToPinTrainHint => _t(
        'Verbindung antippen, um sie als Stammzug zu fixieren',
        'Tap a connection to pin your usual train',
      );
  String get clearPreferredTrain =>
      _t('Auswahl aufheben', 'Clear Selection');
  String get manualTrainsSection =>
      _t('Manuelle Zugverbindungen', 'Manual Train Entries');
  String get trainLinePlaceholder =>
      _t('Linie (z.B. S3, IC 1)', 'Line (e.g. S3, IC 1)');
  String get trainDeparturePlaceholder =>
      _t('Ab (z.B. 07:12)', 'Dep (e.g. 07:12)');
  String get trainArrivalPlaceholder =>
      _t('An (z.B. 07:38)', 'Arr (e.g. 07:38)');
  String get trainPlatformPlaceholder =>
      _t('Gleis (optional)', 'Platform (optional)');
  String get weatherTitle => _t('Wetter', 'Weather');
  String get homeWeatherLabel => _t('Zuhause', 'Home');
  String get workplaceWeatherLabel => _t('Arbeitsort', 'Workplace');
  String get configureWeatherPrompt => _t(
        'Orte für Zuhause & Arbeitsort festlegen',
        'Set locations for home & workplace',
      );
  String get searchCityPlaceholder =>
      _t('Ort suchen (z.B. Bern, Zürich)', 'Search city (e.g. Bern, Zurich)');
  String get platformAbbrev => _t('Gl.', 'Pl.');
  String get targetArrivalToggle =>
      _t('Ankunftszeit festlegen', 'Set Arrival Time');
  String get arriveByPrefix => _t('Ankunft bis', 'Arrive by');
  String get departFromPrefix => _t('Abfahrt ab', 'Depart from');
  String get commuteMorning => _t('Morgen', 'Morning');
  String get commuteEvening => _t('Abend', 'Evening');
  String get morningArrivalToggle =>
      _t('Morgen: Ankunft bis', 'Morning: Arrive by');
  String get eveningDepartureToggle =>
      _t('Abend: Abfahrt ab', 'Evening: Depart from');
  String get bbcCampusesLabel =>
      _t('Bbc-Standort wählen', 'Choose Bbc Campus');
  String get showStopsDetails =>
      _t('Verbindungsdetails', 'Connection Details');
  String get transferLabel => _t('Umsteigen', 'Transfer');
  String get directLabel => _t('Direkt', 'Direct');
  String get walkLabel => _t('Fussweg', 'Walk');
  String get resetToDefaults =>
      _t('Standard wiederherstellen', 'Reset to Defaults');
  String get dragToReorderHint =>
      _t('Zum Sortieren halten und ziehen', 'Drag handles to reorder');

  // MARK: - Onboarding
  String get onboardingWelcomeTitle =>
      _t('Willkommen bei Etwa Time', 'Welcome to Etwa Time');
  String get onboardingWelcomeBody => _t(
        'Dein ruhiger Lernbegleiter für Noten, Arbeitszeit, SBB-Pendelweg, TAM-Stundenplan und Abgaben.',
        'Your calm companion for grades, working hours, SBB commute, TAM timetable, and deadlines.',
      );
  String get onboardingStepLanguage =>
      _t('Sprache & Design', 'Language & Appearance');
  String get onboardingStepSchool =>
      _t('Standort & BMS-Schule', 'Campus & BMS School');
  String get onboardingStepLocationCommute =>
      _t('Standort, Pendelweg & Wetter', 'Campus, Commute & Weather');
  String get onboardingStepAccounts =>
      _t('Konten verbinden', 'Connect Accounts');
  String get onboardingStepCommute =>
      _t('Pendelweg & Wetter', 'Commute & Weather');
  String get onboardingStepNotifications =>
      _t('Mitteilungen & Updates', 'Notifications & Updates');
  String get onboardingInstallUpdatesTitle =>
      _t('Nahtlose App-Updates', 'Seamless App Updates');
  String get onboardingInstallUpdatesBody => _t(
        'Erlaube Etwa Time das Installieren von Updates, damit neue Versionen direkt in der App geladen werden können.',
        'Allow Etwa Time to install updates so new versions install seamlessly inside the app.',
      );
  String get onboardingAllowUpdatesButton =>
      _t('Updates zulassen', 'Allow App Installs');
  String get onboardingRequiredBadge => _t('Erforderlich', 'Required');
  String get onboardingAllowedBadge => _t('Erlaubt', 'Allowed');
  String get onboardingInstallPermissionRequiredHint => _t(
        'Bitte zuerst «Updates zulassen» aktivieren, um fortzufahren.',
        'Please enable "Allow App Installs" first to continue.',
      );
  String get noTrainsTitle => _t('Keine Züge', 'No trains');
  String get noTrainsSetupSubtitle => _t(
        'Zugzeiten und Pendelweg sind noch nicht eingerichtet.',
        'Train times and commute route are not set up yet.',
      );
  String get editTrainTimesButton =>
      _t('Zugzeiten bearbeiten', 'Edit train times');
  String get tamExtranetSyncTitle =>
      _t('TAM -> Extranet Sync', 'TAM -> Extranet Sync');
  String get tamExtranetSyncSubtitle => _t(
        'Neue TAM-Noten automatisch ins Extranet eintragen',
        'Submit new TAM grades to Extranet automatically',
      );
  String get tamExtranetRiskWarning => _t(
        'Auf eigene Gefahr: Eindeutig erkannte TAM-Noten werden per API direkt ins Extranet geschrieben. Prüfe unsichere Einträge selbst.',
        'At your own risk: Unambiguously matched TAM grades are posted directly to Extranet. Verify uncertain entries manually.',
      );
  String get tamExtranetRiskCheckbox => _t(
        'Ich trage die Noten auf eigene Gefahr ein',
        'I understand and submit at my own risk',
      );
  String tamExtranetSubmitButton(int count) => _t(
        '$count Noten ins Extranet eintragen',
        'Submit $count grades to Extranet',
      );
  String get tamExtranetManualSectionTitle =>
      _t('Manuell im Extranet prüfen / eintragen', 'Review & enter manually in Extranet');
  String get tamExtranetReadySectionTitle =>
      _t('Bereit zum Eintragen', 'Ready to submit');
  String get tamExtranetOpenManualButton =>
      _t('Im Extranet manuell eintragen', 'Open Extranet manually');
  String get tamExtranetNothingPending => _t(
        'Alle TAM-Noten sind bereits im Extranet vorhanden.',
        'All TAM grades are already synced to Extranet.',
      );
  String get tamExtranetChecking => _t(
        'Prüfe vorhandene Noten im Extranet...',
        'Checking existing grades in Extranet...',
      );
  String get tamExtranetAlreadyExistsSectionTitle =>
      _t('Bereits im Extranet', 'Already in Extranet');
  String tamExtranetSkippedExisting(int count) => _t(
        '$count Noten übersprungen (bereits im Extranet vorhanden).',
        '$count grades skipped (already exist in Extranet).',
      );
  String get tamExtranetRecheckTooltip =>
      _t('Extranet erneut prüfen', 'Re-check Extranet');
  String get tamAutoTransferToggleLabel =>
      _t('TAM -> Extranet Auto-Übertragung', 'TAM -> Extranet Auto-Transfer');
  String get tamAutoTransferDisabledSubtitle => _t(
        'Deaktiviert · Haftungsausschluss lesen zum Aktivieren',
        'Disabled · Review disclaimer to enable',
      );
  String get tamAutoTransferEnabledSubtitle =>
      _t('Aktiviert (auf eigene Gefahr)', 'Enabled (at your own risk)');
  String get tamAutoTransferDisclaimerTitle => _t(
        'Haftungsausschluss: Auto-Übertragung',
        'Disclaimer: Auto-Transfer',
      );
  String get tamAutoTransferDisclaimerLead => _t(
        'Bevor du die automatische Übertragung von Noten aus dem TAM-Intranet ins BBCAG Extranet aktivierst, lies bitte diesen Hinweis sorgfältig durch.',
        'Before enabling automatic grade transfer from the TAM intranet to BBCAG Extranet, please read this notice carefully.',
      );
  String get tamAutoTransferDisclaimerPoint1Title => _t(
        'Keine Billigung durch den Entwickler',
        'Not condoned by the developer',
      );
  String get tamAutoTransferDisclaimerPoint1Body => _t(
        'Der Entwickler dieser App (Etwa Time) billigt oder befürwortet weder die automatische Übertragung von Noten noch irgendwelche Folgen, die daraus entstehen. Die Nutzung erfolgt ausschliesslich auf deine eigene Initiative und Verantwortung.',
        'The developer of this app (Etwa Time) does not condone automatic grade transfer or anything that happens as a result of using it. Use is strictly on your own initiative and responsibility.',
      );
  String get tamAutoTransferDisclaimerPoint2Title => _t(
        'Keine Haftung, falls etwas kaputtgeht',
        'No responsibility if anything breaks',
      );
  String get tamAutoTransferDisclaimerPoint2Body => _t(
        'Falls etwas kaputtgeht, falsche oder doppelte Noten eingetragen werden, Daten verloren gehen oder Änderungen am Extranet bzw. TAM-Intranet Fehler auslösen, übernimmt der Entwickler keinerlei Haftung oder Verantwortung.',
        'If anything breaks, submits incorrect or duplicate grades, causes data issues, or fails due to changes in Extranet or the TAM intranet, the developer takes zero liability or responsibility.',
      );
  String get tamAutoTransferDisclaimerPoint3Title => _t(
        'Eigene Kontrollpflicht',
        'Verify everything manually',
      );
  String get tamAutoTransferDisclaimerPoint3Body => _t(
        'Du bist selbst dafür verantwortlich, jede übertragene Note, Gewichtung und Kategorie im offiziellen BBCAG Extranet zu überprüfen.',
        'You are solely responsible for verifying every transferred grade, weight, and category inside the official BBCAG Extranet.',
      );
  String get tamAutoTransferDisclaimerAck => _t(
        'Ich verstehe, dass der Entwickler nichts billigt, was passiert, und nicht haftet, falls etwas kaputtgeht. Ich aktiviere dies auf eigene Gefahr.',
        'I understand that the developer does not condone anything that happens and is not responsible if anything breaks. I enable this at my own risk.',
      );
  String get tamAutoTransferDisclaimerEnableButton => _t(
        'Auf eigene Gefahr aktivieren',
        'Enable at my own risk',
      );
  String get tamFixGradeButton => _t('Korrigieren', 'Fix');
  String get tamFixGradeSheetTitle =>
      _t('Prüfung zuordnen', 'Fix exam details');
  String get tamFixModuleLabel =>
      _t('Extranet-Modul / Fach', 'Extranet module / subject');
  String get tamFixCustomModuleLabel =>
      _t('Eigenes Modul / Fachname', 'Custom module / subject name');
  String get tamFixCustomModuleOption =>
      _t('Anderes Fach eingeben', 'Enter custom subject');
  String get tamFixGradeValueLabel =>
      _t('Note (1.0 - 6.0)', 'Grade (1.0 - 6.0)');
  String get tamFixCommentLabel =>
      _t('Prüfung / Kommentar', 'Exam / comment');
  String get tamFixApplyButton => _t('Übernehmen', 'Apply');
  String get tamWebSyncTitle =>
      _t('Extranet Web-Übertragung', 'Extranet Web Transfer');
  String tamWebSyncStartButton(int count) => _t(
        '$count Noten per WebView eintragen',
        'Enter $count grades via WebView',
      );
  String get tamWebSyncAutoSaveLabel => _t('Auto-Speichern', 'Auto-save');
  String get tamWebSyncFillNowButton => _t('Ausfüllen', 'Auto-fill');
  String get tamWebSyncMarkDoneButton => _t('Weiter', 'Next');
  String get tamWebSyncSkipButton => _t('Überspringen', 'Skip');
  String get tamWebSyncLoginPrompt => _t(
        'Bitte melde dich kurz im Extranet an. Danach geht es automatisch weiter.',
        'Please sign in to Extranet briefly. Automation resumes automatically afterwards.',
      );
  String get tamWebSyncFilledManualSave => _t(
        'Formular ausgefüllt. Prüfe kurz und tippe im Extranet auf Speichern, dann auf Weiter.',
        'Form filled. Review briefly and tap Save in Extranet, then tap Next.',
      );
  String get tamWebSyncOpenModuleHint => _t(
        'Modul nicht automatisch gefunden. Tippe das Fach unten im Extranet an und drücke Ausfüllen.',
        'Module not found automatically. Tap the subject in Extranet below, then press Auto-fill.',
      );
  String tamWebSyncCompletedSummary(int count) => _t(
        '$count Noten im WebView verarbeitet. Extranet wird abgeglichen...',
        '$count grades processed in WebView. Syncing with Extranet...',
      );
  String get tamFixDateLabel => _t('Datum (TT.MM.JJJJ)', 'Date (DD.MM.YYYY)');
  String get tamFixSemesterLabel => _t('Semester (optional)', 'Semester (optional)');
  String get tamWebSyncOpeningGradebook => _t(
        'Öffne Extranet Notenbuch...',
        'Opening Extranet GradeBook...',
      );
  String tamWebSyncFilledFields(String fields) => _t(
        'Ausgefüllt: $fields',
        'Filled: $fields',
      );
  String get onboardingNext => _t('Weiter', 'Next');
  String get onboardingBack => _t('Zurück', 'Back');
  String get onboardingFinish =>
      _t('Einrichtung abschliessen', 'Finish Setup');
  String get onboardingSkip => _t('Überspringen', 'Skip');
  String get replayOnboardingLabel =>
      _t('Onboarding wiederholen', 'Replay Onboarding');
  String get privacyPolicyLabel => _t('Datenschutz', 'Privacy');

  // MARK: - TAM Intranet (BMS)
  String get tamIntranetTitle => _t('TAM Intranet', 'TAM Intranet');
  String get tamSchoolPickerLabel =>
      _t('TAM-Schule wählen', 'Choose TAM School');
  String get tamOpenPortal => _t('TAM Intranet öffnen', 'Open TAM Intranet');
  String get tamOpenGrades =>
      _t('BMS Noten in TAM öffnen', 'Open BMS Grades in TAM');
  String get tamOpenTimetable =>
      _t('Stundenplan in TAM öffnen', 'Open Timetable in TAM');
  String get tamICSPlaceholder => _t(
        'TAM Stundenplan .ics Link (optional)',
        'TAM Timetable .ics Link (optional)',
      );
  String get tamSchoolCustomPlaceholder => _t(
        'Eigenes Schulkürzel (z.B. bmz)',
        'Custom school slug (e.g. bmz)',
      );

  // MARK: - Grades, Schools & Berufsschule
  String get segAllGrades => _t('Alle', 'All');
  String get segBerufsschule => _t('Berufsschule', 'Vocational');
  String get schoolAveragesHeader =>
      _t('Durchschnitt pro Schule', 'Average by School');
  String get subjectAveragesHeader =>
      _t('Durchschnitt pro Fach', 'Average by Subject');
  String get berufsschuleSelectSubjects =>
      _t('Berufsschul-Fächer wählen', 'Select Vocational Subjects');
  String get berufsschuleHeaderTitle =>
      _t('Berufsschule & Bbc', 'Vocational School & Bbc');
  String get berufsschuleSubjectsHeader =>
      _t('Berufsschul-Fächer & Module', 'Vocational Subjects & Modules');
  String get berufsschuleNoSubjectsMessage => _t(
        'Keine Berufsschul-Fächer erkannt oder ausgewählt. Wähle unter "Berufsschul-Fächer wählen" deine Module aus.',
        'No vocational subjects were detected or selected. Use "Select Vocational Subjects" to include your modules.',
      );
  String get bmsSchoolLabel => 'BMS';
  String get berufsschuleSchoolLabel =>
      _t('Berufsschule / Bbc', 'Vocational / Bbc');
  String get passedShort => _t('Bestanden', 'Passed');
  String get modulesLabel => _t('Module', 'Modules');
  String subjectsCountLabel(int count) => _t('$count Fächer', '$count subjects');
  String gradesCountLabel(int count) => _t('$count Noten', '$count grades');

  // MARK: - Smart Calendar Split & Cancellations
  String get stundenplanModeTitle =>
      _t('Stundenplan (Mo / Di)', 'Timetable (Mon / Tue)');
  String get workCalendarModeTitle =>
      _t('Arbeitskalender (Mi - Fr)', 'Work Calendar (Wed - Fri)');
  String get allEventsModeTitle => _t('Alle Termine', 'All Events');
  String get smartScheduleSplitToggle => _t(
        'Mo/Di Stundenplan · Mi-Fr Kalender',
        'Mon/Tue Timetable · Wed-Fri Calendar',
      );
  String get lessonCancelledBadge => _t('Fällt aus', 'Cancelled');
  String get trainCancelledBadge => _t('Ausfall', 'Cancelled');

  // MARK: - Personal Reminders
  String get remindersTitle => _t('Erinnerungen', 'Reminders');
  String get addReminderLabel =>
      _t('Erinnerung hinzufügen', 'Add Reminder');
  String get reminderTitlePlaceholder =>
      _t('Erinnerung (z.B. Notenauszug abgeben)', 'Reminder title');
  String get reminderSubjectPlaceholder =>
      _t('Fach / Kontext (optional)', 'Subject / Context (optional)');
  String get reminderDueDateLabel => _t('Frist', 'Deadline');
  String get noRemindersMessage =>
      _t('Keine offenen Erinnerungen.', 'No open reminders.');
  String get notifyDeadlineToggle =>
      _t('Bei Frist benachrichtigen', 'Notify at deadline');
  String get completedRemindersHeader => _t('Erledigt', 'Completed');
  String openRemindersCount(int count) => _t('$count offen', '$count open');

  // MARK: - Notifications Settings
  String get settingsNotifications =>
      _t('Benachrichtigungen', 'Notifications');
  String get enableNotificationsLabel =>
      _t('Mitteilungen aktivieren', 'Enable Notifications');
  String get notifNewGradesLabel => _t('Neue Noten', 'New Grades');
  String get notifCancelledLessonLabel =>
      _t('Lektionsausfall (Mo/Di)', 'Cancelled Lessons (Mon/Tue)');
  String get notifCancelledTrainLabel =>
      _t('Zugausfall / Verspätung (SBB)', 'Cancelled / Delayed Trains (SBB)');
  String get notifExtranetApprovalLabel => _t(
        'Extranet-Freigaben & Notenauszug',
        'Extranet Approvals & Grade Reports',
      );
  String get notifMonthlyTimeLabel =>
      _t('Monatsabschluss Arbeitszeit', 'Monthly Time Submission');
  String get notifRemindersLabel =>
      _t('Eigene Erinnerungen', 'Personal Reminders');

  // MARK: - Unified Settings Tabs, Privacy, Custom Search, Ausfaelle & TAM Guidance
  String get settingsTabOverview => _t('Übersicht', 'Overview');
  String get settingsTabConnections => _t('Verbindungen', 'Connections');
  String get settingsTabNotifications => _t('Mitteilungen', 'Notifications');
  String get settingsTabGeneral => _t('Allgemein', 'General');

  String get settingsPrivacy =>
      _t('Datenschutz & Telemetrie', 'Privacy & Telemetry');
  String get privacyLocalTitle => _t('Datenschutz', 'Privacy');
  String get privacyLocalBody => _t(
        'Alle Daten bleiben lokal auf diesem Gerät.',
        'All data stays locally on this device.',
      );
  String get keychainZeroTrackingNote => _t(
        'Zugangsdaten und OAuth-Tokens bleiben lokal und verschlüsselt auf diesem Gerät gespeichert und werden nur an offizielle Endpunkte gesendet.',
        'Credentials and OAuth tokens remain stored locally and encrypted on this device and are sent only to official endpoints.',
      );

  String useCustomPlaceLabel(String query) =>
      _t('"$query" übernehmen', 'Use "$query"');
  String get searchAnyPlaceHint => _t(
        'Beliebigen Ort oder Bahnhof in der Schweiz suchen oder direkt eingeben',
        'Search any Swiss town or station, or enter it directly',
      );

  String get trainCancelledBannerTitle =>
      _t('ZUGAUSFALL', 'TRAIN CANCELLED');
  String get trainCancelledFallbackHint => _t(
        'Verbindung fällt aus, Alternativverbindung wählen',
        'Connection cancelled, choose an alternative',
      );
  String get lessonCancelledBannerTitle =>
      _t('LEKTION FÄLLT AUS', 'LESSON CANCELLED');
  String cancellationsCountBadge(int count) => _t(
        count == 1 ? '1 Ausfall' : '$count Ausfälle',
        count == 1 ? '1 Cancellation' : '$count Cancellations',
      );

  String get tamApiInfoNote => _t(
        'TAM Intranet hat keine öffentliche Noten-API. Der Stundenplan synchronisiert über den persönlichen .ics-Link (rest/ics/.../calendar.ics); das Notenbuch öffnet im angemeldeten Web-Portal.',
        'TAM Intranet has no public grades API. Timetable syncs via your personal .ics link (rest/ics/.../calendar.ics); grades open in the authenticated web portal.',
      );
  String get configureTAMInSettingsLabel =>
      _t('TAM in Einstellungen verwalten', 'Manage TAM in Settings');
  String get smartCalendarSectionLabel =>
      _t('Intelligenter Kalender', 'Smart Calendar');

  // MARK: - 3-School Grades, Manual Entry, TAM Sync, Reset & MeteoSwiss
  String get segBbcGrades => _t('Bbc Noten', 'Bbc Grades');
  String get showBMSTabLabel => _t('BMS-Tab anzeigen', 'Show BMS Tab');
  String get openCalculatorLabel => _t('Rechner', 'Calculator');
  String get addManualGradeLabel => _t('Note erfassen', 'Add Grade');
  String get gradeSubjectPlaceholder =>
      _t('Fach / Modul (z.B. M187, Mathematik)', 'Subject / Module (e.g. M187, Math)');
  String get gradeTitlePlaceholder =>
      _t('Prüfung / Beschreibung', 'Exam / Description');
  String get gradeValuePlaceholder =>
      _t('Note (1.0 - 6.0)', 'Grade (1.0 - 6.0)');
  String get manualBadgeLabel => _t('Manuell', 'Manual');
  String get expandGradesHint =>
      _t('Tippen für alle Noten', 'Tap to view past grades');
  String get bbcGradesSelectSubjects =>
      _t('Bbc / ÜK-Module wählen', 'Select Bbc / ÜK Modules');
  String get tamSignInAndSync =>
      _t('In TAM anmelden & synchronisieren', 'Sign in & Sync TAM');
  String get tamDisconnectLabel =>
      _t('TAM trennen & Daten löschen', 'Disconnect TAM & Clear Data');
  String get tamImportCurrentPage =>
      _t('Aktuelle Seite importieren', 'Import Current Page');
  String get tamSyncingMessage => _t(
        'Daten werden aus TAM geladen...',
        'Importing timetable & grades from TAM...',
      );
  String get tamLoginPrompt => _t(
        'Melde dich bei TAM an, damit Stundenplan & Noten direkt übernommen werden.',
        'Sign in to TAM to sync your timetable & grades automatically.',
      );
  String tamImportedSummary({required int lessons, required int grades}) => _t(
        '$lessons Lektionen · $grades Noten',
        '$lessons lessons · $grades grades',
      );
  String get resetAllLocalDataButton =>
      _t('Lokale Daten zurücksetzen', 'Reset Local Data');
  String get resetAllLocalDataConfirm => _t(
        'Alle lokalen Einstellungen, zwischengespeicherten Daten und manuelle Einträge zurücksetzen?',
        'Reset all local preferences, cached data, and manual entries?',
      );
  String get meteoSwissAttribution => 'MeteoSwiss';

  // MARK: - Auth Flows, Modals & Calendar Connections
  String get outlookConnectInSettingsHint => _t(
        'Verbinde Outlook oder Geräte-Kalender unter Einstellungen, Verbindungen.',
        'Connect Outlook or device calendars in Settings, Connections.',
      );
  String get onboardingSkipStep => _t('Später verbinden', 'Skip for now');
  String get addExamSheetTitle => _t('Neue Prüfung', 'New Exam');
  String get addReminderSheetTitle => _t('Neue Erinnerung', 'New Reminder');
  String get examDateTimeLabel => _t('Datum & Uhrzeit', 'Date & Time');
  String get outlookConnectionSection =>
      _t('Microsoft Outlook / Exchange', 'Microsoft Outlook / Exchange');
  String get manageCalendarsLabel =>
      _t('Kalender auswählen', 'Select Calendars');
  String get displayNameLabel => _t('Dein Name', 'Your Name');
  String get displayNamePlaceholder =>
      _t('Benutzername oder Vorname', 'Username or first name');
  String get fileUnavailableTitle =>
      _t('Datei nicht verfügbar', 'File Unavailable');
  String get fileUnavailableMessage => _t(
        'Die heruntergeladene Datei konnte nicht geöffnet werden. Bitte lade sie erneut herunter.',
        'The downloaded file could not be opened. Please download it again.',
      );

  // MARK: - Single Campus, Experimental TAM Grades, Background Interval, Local Logins & Outlook
  String get bbcCampusHeader => _t('Bbc Standort', 'Bbc Campus');
  String get bbcCampusAutoHint => _t(
        'Wird automatisch für Pendelweg und Wetter genutzt',
        'Automatically used for commute and weather',
      );

  String get gradeSourceSection =>
      _t('Notenquelle (Experimentell)', 'Grade Source (Experimental)');
  String get experimentalBadge => _t('Experimentell', 'Experimental');
  String get tamGradesForBmsLabel =>
      _t('BMS-Noten aus TAM', 'BMS Grades from TAM');
  String get tamGradesForBerufsschuleLabel =>
      _t('Berufsschule-Noten aus TAM', 'Vocational Grades from TAM');
  String get gradeSourceExtranetDefault =>
      _t('Extranet (Standard)', 'Extranet (Default)');
  String get gradeSourceTamExperimental =>
      _t('TAM (Experimentell)', 'TAM (Experimental)');
  String get gradeSourceTamHint => _t(
        'Lädt Noten direkt aus dem angemeldeten TAM-Notenbuch statt aus dem Extranet.',
        'Imports grades directly from the signed-in TAM gradebook instead of Extranet.',
      );

  String get tamBackgroundSyncLabel =>
      _t('TAM Hintergrund-Update', 'TAM Background Sync');
  String get every30MinutesLabel => _t('Alle 30 Min.', 'Every 30 min');
  String get every60MinutesLabel => _t('Alle 60 Min.', 'Every 60 min');
  String get tamBackgroundSyncHint => _t(
        'Prüft TAM regelmässig im Hintergrund und sendet bei neuen Noten sofort eine Mitteilung.',
        'Checks TAM periodically in the background and sends an immediate notification for new grades.',
      );

  String get autoLoginLocalTitle =>
      _t('Auto-Login (nur lokal)', 'Auto-Login (local only)');
  String get storedLocallyOnDevice =>
      _t('Lokal auf diesem Gerät gespeichert', 'Stored locally on this device');
  String get savedLoginsLabel => _t('Gespeicherte Logins', 'Saved Logins');
  String get clearAllSavedLogins =>
      _t('Alle gespeicherten Logins löschen', 'Delete All Saved Logins');
  String get savedLoginsPrivacyNote => _t(
        'Zugangsdaten für den automatischen Login werden ausschliesslich verschlüsselt auf diesem Gerät gespeichert und nie an Dritte übertragen.',
        'Credentials for automatic sign-in are stored encrypted on this device only and are never shared with third parties.',
      );

  String get loginStepSignIn => _t('1. Anmelden', '1. Sign In');
  String get loginStepImport => _t('2. Import', '2. Import');
  String get loginStepDone => _t('3. Fertig', '3. Done');
  String get loginInProgress => _t('Anmeldung läuft', 'Sign-in in progress');
  String get tamBmsLoginInstruction => _t(
        'Melde dich mit deinem BMS-Konto im TAM-Portal an. Stundenplan und Notenbuch werden danach automatisch importiert.',
        'Sign in with your BMS account in the TAM portal. Timetable and gradebook are imported automatically afterwards.',
      );
  String get tamVocationalLoginInstruction => _t(
        'Melde dich mit deinem Berufsschule-Konto im TAM-Portal an. Stundenplan und Notenbuch werden danach automatisch importiert.',
        'Sign in with your vocational school account in the TAM portal. Timetable and gradebook are imported automatically afterwards.',
      );

  String get microsoftOutlookTitle => 'Microsoft Outlook';
  String get signInWithMicrosoftAccount =>
      _t('Mit Microsoft-Konto anmelden', 'Sign In with Microsoft Account');
  String get outlookCalendarPickerSubtitle => _t(
        'Wähle vorab aus, welche Outlook-Kalender in deinem Kalender erscheinen sollen.',
        'Pre-select which Outlook calendars should appear in your calendar.',
      );
  String get applySelectionLabel =>
      _t('Auswahl übernehmen', 'Apply Selection');
  String get noCalendarsSelectedLabel =>
      _t('Keine Kalender ausgewählt', 'No calendars selected');

  // MARK: - Surface Style, Data Export & Labels
  String get surfaceStyleLabel => _t('Oberfläche', 'Surface Style');
  String get dataSectionTitle => _t('Daten', 'Data');
  String get exportDataJsonButton =>
      _t('Daten als JSON herunterladen', 'Download Data as JSON');
  String exportDataJsonSuccess(String path) =>
      _t('Export gespeichert: $path', 'Export saved: $path');
  String get deleteAllLocalDataButton =>
      _t('Alle lokalen Daten löschen', 'Delete All Local Data');
  String get roundedAverageShort => _t('Gerundet', 'Rounded');

  // MARK: - In-App APK Updater
  String get checkForUpdatesLabel =>
      _t('Nach Updates suchen', 'Check for Updates');
  String get checkingForUpdatesLabel =>
      _t('Suche nach Updates...', 'Checking for updates...');
  String get upToDateLabel =>
      _t('Du nutzt die neueste Version.', 'You are up to date.');
  String updateAvailableTitle(String version) =>
      _t('Update verfügbar: v$version', 'Update available: v$version');
  String get installUpdateLabel => _t('Installieren', 'Install');
  String get viewMoreLabel => _t('Mehr anzeigen', 'View more');
  String get changelogTitle => _t('Änderungen', 'Changelog');
  String get changelogEmptyMessage => _t(
        'Für dieses Update sind keine Details hinterlegt.',
        'No release notes provided for this update.',
      );
  String get openReleaseOnGithubLabel =>
      _t('Auf GitHub ansehen', 'View on GitHub');
  String get notifLockLiveCardLabel =>
      _t('Lock Screen Live-Karte', 'Lock Screen Live Card');
  String get notifLockLiveCardSubtitle => _t(
        'Zeigt nächsten SBB-Zug und Termin ruhig auf dem Sperrbildschirm',
        'Calmly shows next SBB train and class on the lock screen',
      );
  String downloadingUpdateLabel(int percent) =>
      _t('Lädt Update ($percent%)...', 'Downloading update ($percent%)...');
  String get updatePermissionNeededMessage => _t(
        'Bitte erlaube "Unbekannte Apps installieren" in Android und tippe erneut auf Installieren.',
        'Please allow "Install unknown apps" in Android settings, then tap Install again.',
      );
  String get updateNotConfiguredMessage => _t(
        'Noch keine GitHub- oder Update-URL verknüpft.',
        'No GitHub repo or update manifest URL configured yet.',
      );
  String get updateFailedMessage => _t(
        'Update konnte nicht geladen werden.',
        'Could not download or install update.',
      );

  /// Formats a [DateTime] with an [intl] [DateFormat] using this language's locale.
  String formatMonthYear(DateTime date) {
    try {
      return DateFormat('MMMM yyyy', language.localeTag).format(date);
    } catch (_) {
      return DateFormat('MMMM yyyy').format(date);
    }
  }
}
