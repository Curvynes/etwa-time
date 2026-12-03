import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bbc_student/app/app_container.dart';
import 'package:bbc_student/app/app_store.dart';
import 'package:bbc_student/app/root_tab_view.dart';
import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:bbc_student/ui/core/ui_core.dart';
import 'package:bbc_student/ui/core/ui_sheets.dart';
import 'package:bbc_student/ui/features/calendar/calendar_view.dart';
import 'package:bbc_student/ui/features/calendar/calendar_view_model.dart';
import 'package:bbc_student/ui/features/courses/courses_list_view.dart';
import 'package:bbc_student/ui/features/dashboard/dashboard_customize_sheet.dart';
import 'package:bbc_student/ui/features/dashboard/dashboard_view.dart';
import 'package:bbc_student/ui/features/grades/grades_view.dart';
import 'package:bbc_student/ui/features/grades/tam_extranet_sync_sheet.dart';
import 'package:bbc_student/ui/features/onboarding/onboarding_view.dart';
import 'package:bbc_student/ui/features/settings/settings_view.dart';
import 'package:bbc_student/ui/features/working_hours/working_hours_view.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

class _StubDeviceCalendarService extends DeviceCalendarService {
  _StubDeviceCalendarService({
    required this.status,
    required this.calendars,
    required this.events,
  }) : super(enablePlatformChannels: false);

  final DeviceCalendarAuthStatus status;
  final List<DeviceCalendarSummary> calendars;
  final List<DeviceCalendarEvent> events;

  @override
  Future<DeviceCalendarAuthStatus> getAuthorizationStatus() async => status;

  @override
  Future<bool> requestAccess() async =>
      status == DeviceCalendarAuthStatus.granted;

  @override
  Future<List<DeviceCalendarSummary>> availableCalendars() async => calendars;

  @override
  Future<List<DeviceCalendarEvent>> fetchEvents({
    required Set<String> calendarIDs,
    DateTime? windowStart,
    DateTime? windowEnd,
  }) async {
    return events.where((e) => calendarIDs.contains(e.calendarID)).toList();
  }
}

AppStore _createTestStore({
  DisplayPreferences? preferences,
  DeviceCalendarService? deviceCalendarService,
  http.Client? rawHttpClient,
  LocalCacheStore? cacheStore,
}) {
  final prefs = preferences ??
      DisplayPreferences(
        hasCompletedOnboarding: true,
        userDisplayName: 'Alex',
      );
  final resolvedCache = cacheStore ??
      LocalCacheStore(
        directory: Directory.systemTemp.createTempSync('bbc_wave4_test_'),
        enablePlatformChannels: false,
      );
  final resolvedHttp = HttpClient(
    client: rawHttpClient ??
        MockClient((request) async {
          if (request.url.path.contains('/api/person/v1/person/')) {
            return http.Response(
              '{"pid":"1","forename":"Alex","surname":"Test"}',
              200,
            );
          }
          if (request.url.path.endsWith('/config.json')) {
            return http.Response('{}', 200);
          }
          return http.Response('[]', 200);
        }),
  );

  final store = AppStore(
    container: AppContainer(
      enablePlatformChannels: false,
      cacheStore: resolvedCache,
      preferencesStore: InMemoryPreferencesStore(prefs),
      tokenStore: InMemorySecureTokenStore(),
      httpClient: resolvedHttp,
      deviceCalendarService: deviceCalendarService,
    ),
    enablePlatformChannels: false,
  );
  store.updatePreferences((p) {
    p.language = prefs.language;
    p.appearance = prefs.appearance;
    p.defaultCalendarMode = prefs.defaultCalendarMode;
    p.userDisplayName = prefs.userDisplayName;
    p.hasCompletedOnboarding = prefs.hasCompletedOnboarding;
    p.showBMSTab = prefs.showBMSTab;
    p.manualGrades = prefs.manualGrades;
    p.manualExams = prefs.manualExams;
    p.weather = prefs.weather;
    p.commute = prefs.commute;
    p.useTamGradesForBms = prefs.useTamGradesForBms;
    p.useTamGradesForBerufsschule = prefs.useTamGradesForBerufsschule;
    p.enableTamToExtranetAutoTransfer = prefs.enableTamToExtranetAutoTransfer;
    p.tamBackgroundSyncIntervalMinutes = prefs.tamBackgroundSyncIntervalMinutes;
    p.selectedDeviceCalendarIDs = prefs.selectedDeviceCalendarIDs;
    p.hasConfiguredDeviceCalendars = prefs.hasConfiguredDeviceCalendars;
  });
  store.isShowingOnboarding = false;
  return store;
}

Widget _wrapWithApp(Widget child, {AppLanguage language = AppLanguage.german}) {
  return MaterialApp(
    theme: BbcTheme.light(),
    darkTheme: BbcTheme.dark(),
    locale: language == AppLanguage.german
        ? const Locale('de', 'CH')
        : const Locale('en', 'GB'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [
      Locale('de', 'CH'),
      Locale('de'),
      Locale('en', 'GB'),
      Locale('en'),
    ],
    home: child,
  );
}

String _meteoSwissPlzPayload(double tempC) {
  return jsonEncode({
    'currentWeather': {
      'time': 1795436400000,
      'icon': 1,
      'iconV2': 1,
      'temperature': tempC,
    },
    'forecast': [
      {
        'dayDate': '2026-11-26',
        'temperatureMin': tempC - 3.0,
        'temperatureMax': tempC + 4.0,
        'precipitation': 0.0,
        'iconDayV2': 1,
      },
    ],
  });
}

void main() {
  setUpAll(() async {
    ZurichTime.ensureInitialized();
    await Future.wait([
      initializeDateFormatting('de_CH'),
      initializeDateFormatting('en_GB'),
    ]);
  });

  group('Experimental Grade Source Toggles', () {
    test('uses Extranet BMS/Berufsschule by default, toggles independently, and preserves manual + BBC grades', () async {
      final tempDir = Directory.systemTemp.createTempSync('bbc_grades_toggle_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final cacheStore = LocalCacheStore(
        directory: tempDir,
        enablePlatformChannels: false,
      );

      final extranetSnapshot = ExtranetDashboardSnapshot(
        grades: [
          ExtranetGrade(
            id: 'ext-bms-1',
            personID: 'ext-1',
            moduleID: 'math',
            grade: 4.5,
            weight: 1.0,
            moduleName: 'Mathematik',
            institutionName: 'BMS Zürich',
            createdAt: DateTime.utc(2026, 11, 10),
          ),
          ExtranetGrade(
            id: 'ext-voc-1',
            personID: 'ext-1',
            moduleID: 'm183',
            grade: 5.0,
            weight: 1.0,
            moduleName: 'Modul 183',
            institutionName: 'TBZ Berufsschule',
            createdAt: DateTime.utc(2026, 11, 11),
          ),
          ExtranetGrade(
            id: 'ext-bbc-1',
            personID: 'ext-1',
            moduleID: 'm187',
            grade: 5.5,
            weight: 1.0,
            moduleName: 'Modul 187 · Grundlagen ICT',
            institutionName: 'BBC Bern',
            createdAt: DateTime.utc(2026, 11, 12),
          ),
        ],
      );

      await cacheStore.save<ExtranetDashboardSnapshot>(
        AppCacheKey.extranetSnapshot,
        extranetSnapshot,
        (s) => s.toJson(),
        syncedAt: DateTime.utc(2026, 11, 20),
      );

      final manualBms = ManualGradeEntry(
        id: 'man-bms-1',
        school: SchoolGradeCategory.bms,
        subject: 'Physik',
        title: 'Labor',
        grade: 5.25,
        date: DateTime.utc(2026, 11, 15),
      );
      final manualBbc = ManualGradeEntry(
        id: 'man-bbc-1',
        school: SchoolGradeCategory.bbc,
        subject: 'Modul 106',
        title: 'LB',
        grade: 5.75,
        date: DateTime.utc(2026, 11, 16),
      );

      final store = _createTestStore(
        cacheStore: cacheStore,
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          manualGrades: [manualBms, manualBbc],
        ),
      );
      addTearDown(store.dispose);

      await store.bootstrap();

      store.applyTAMSyncResult(
        TAMSyncPayload(
          schoolSlug: 'bmz',
          grades: [
            ExtranetGrade(
              id: 'bms-math-1',
              grade: 5.2,
              weight: 1.0,
              moduleName: 'Mathematik',
              createdAt: DateTime.utc(2026, 11, 13),
            ),
          ],
        ),
        vocationalOverride: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      store.applyTAMSyncResult(
        TAMSyncPayload(
          schoolSlug: 'tbz',
          grades: [
            ExtranetGrade(
              id: 'voc-183-1',
              grade: 5.8,
              weight: 1.0,
              moduleName: 'Modul 183',
              createdAt: DateTime.utc(2026, 11, 14),
            ),
          ],
        ),
        vocationalOverride: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Default: Extranet BMS + Extranet Berufsschule + Extranet BBC + manual
      expect(store.preferences.useTamGradesForBms, isFalse);
      expect(store.preferences.useTamGradesForBerufsschule, isFalse);
      var ids = store.combinedGrades.map((g) => g.id).toSet();
      expect(ids, containsAll([
        'ext-bms-1',
        'ext-voc-1',
        'ext-bbc-1',
        'manual-man-bms-1',
        'manual-man-bbc-1',
      ]));
      expect(ids, isNot(contains('tam-bms-bmz-bms-math-1')));
      expect(ids, isNot(contains('tam-vocational-tbz-voc-183-1')));

      // Switch BMS independently to TAM
      store.setUseTamGradesForBms(true);
      ids = store.combinedGrades.map((g) => g.id).toSet();
      expect(ids, containsAll([
        'tam-bms-bmz-bms-math-1',
        'ext-voc-1',
        'ext-bbc-1',
        'manual-man-bms-1',
        'manual-man-bbc-1',
      ]));
      expect(ids, isNot(contains('ext-bms-1')));
      expect(ids, isNot(contains('tam-vocational-tbz-voc-183-1')));

      // Switch Berufsschule independently to TAM while BMS is back on Extranet
      store.setUseTamGradesForBms(false);
      store.setUseTamGradesForBerufsschule(true);
      ids = store.combinedGrades.map((g) => g.id).toSet();
      expect(ids, containsAll([
        'ext-bms-1',
        'tam-vocational-tbz-voc-183-1',
        'ext-bbc-1',
        'manual-man-bms-1',
        'manual-man-bbc-1',
      ]));
      expect(ids, isNot(contains('tam-bms-bmz-bms-math-1')));
      expect(ids, isNot(contains('ext-voc-1')));

      // Both on TAM still preserves manual + BBC grades
      store.setUseTamGradesForBms(true);
      ids = store.combinedGrades.map((g) => g.id).toSet();
      expect(ids, containsAll([
        'tam-bms-bmz-bms-math-1',
        'tam-vocational-tbz-voc-183-1',
        'ext-bbc-1',
        'manual-man-bms-1',
        'manual-man-bbc-1',
      ]));
      expect(ids, isNot(contains('ext-bms-1')));
      expect(ids, isNot(contains('ext-voc-1')));

      // Let unawaited cache writes from applyTAMSyncResult settle before tempDir cleanup.
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
  });

  group('TAM Background Refresh & Notifications', () {
    test('BackgroundRefreshPolicy evaluates fetchTAMGrades on 30m vs 60m interval', () {
      final now = ZurichTime.wallClockToUtc(2026, 11, 26, 10, 0);
      final prefs30 = DisplayPreferences(
        tamBackgroundSyncIntervalMinutes: 30,
        notifications: NotificationPreferences(
          isEnabled: true,
          notifyNewGrades: true,
          notifyExtranetApprovals: false,
          notifyCancelledSchoolLessons: false,
          notifyCancelledTrains: false,
        ),
      );
      final prefs60 = DisplayPreferences(
        tamBackgroundSyncIntervalMinutes: 60,
        notifications: NotificationPreferences(
          isEnabled: true,
          notifyNewGrades: true,
          notifyExtranetApprovals: false,
          notifyCancelledSchoolLessons: false,
          notifyCancelledTrains: false,
        ),
      );

      expect(
        BackgroundRefreshPolicy.effectiveTamInterval(prefs30),
        const Duration(minutes: 30),
      );
      expect(
        BackgroundRefreshPolicy.effectiveTamInterval(prefs60),
        const Duration(minutes: 60),
      );

      // At 35m elapsed: due for 30m, NOT due for 60m
      final plan30At35m = BackgroundRefreshPolicy.evaluate(
        BackgroundRefreshContext(
          now: now,
          isLowPowerModeEnabled: false,
          isOffline: false,
          notificationAuthGranted: true,
          hasExtranetToken: false,
          hasTAMSession: true,
          preferences: prefs30,
          lastTAMCheckAt: now.subtract(const Duration(minutes: 35)),
        ),
      );
      expect(plan30At35m.shouldRun, isTrue);
      expect(plan30At35m.fetchTAMGrades, isTrue);

      final plan60At35m = BackgroundRefreshPolicy.evaluate(
        BackgroundRefreshContext(
          now: now,
          isLowPowerModeEnabled: false,
          isOffline: false,
          notificationAuthGranted: true,
          hasExtranetToken: false,
          hasTAMSession: true,
          preferences: prefs60,
          lastTAMCheckAt: now.subtract(const Duration(minutes: 35)),
        ),
      );
      expect(plan60At35m.shouldRun, isFalse);
      expect(plan60At35m.fetchTAMGrades, isFalse);
      expect(
        plan60At35m.bailoutReason,
        BackgroundRefreshBailoutReason.nothingScheduledOrDue,
      );

      // At 61m elapsed: due for 60m
      final plan60At61m = BackgroundRefreshPolicy.evaluate(
        BackgroundRefreshContext(
          now: now,
          isLowPowerModeEnabled: false,
          isOffline: false,
          notificationAuthGranted: true,
          hasExtranetToken: false,
          hasTAMSession: true,
          preferences: prefs60,
          lastTAMCheckAt: now.subtract(const Duration(minutes: 61)),
        ),
      );
      expect(plan60At61m.shouldRun, isTrue);
      expect(plan60At61m.fetchTAMGrades, isTrue);
    });

    test('SyncChangeDetector.detectNewTAMGrades produces NotificationCategory.newGrade for new IDs', () {
      final oldGrade = ExtranetGrade(
        id: 'tam-bms-bmz-1',
        grade: 5.0,
        moduleName: 'Mathematik',
      );
      final newGrade = ExtranetGrade(
        id: 'tam-bms-bmz-2',
        grade: 5.5,
        moduleName: 'Physik',
      );
      final prefs = NotificationPreferences(
        isEnabled: true,
        notifyNewGrades: true,
      );

      final payloads = SyncChangeDetector.detectNewTAMGrades(
        previous: [oldGrade],
        current: [oldGrade, newGrade],
        preferences: prefs,
        language: AppLanguage.german,
      );

      expect(payloads.length, 1);
      expect(payloads.single.category, NotificationCategory.newGrade);
      expect(payloads.single.id, 'tam-grade-tam-bms-bmz-2');
      expect(payloads.single.title, contains('Physik'));
      expect(payloads.single.body, contains('5.5'));
      expect(payloads.single.body, contains('TAM'));

      // Empty baseline does not notify to avoid initial-import flood
      expect(
        SyncChangeDetector.detectNewTAMGrades(
          previous: const [],
          current: [oldGrade, newGrade],
          preferences: prefs,
          language: AppLanguage.german,
        ),
        isEmpty,
      );
    });
  });

  group('Local-Only Encrypted Credential Store', () {
    test('save, load, savedServices, delete, clearAll round-trip cleanly', () async {
      final tokenStore = InMemorySecureTokenStore();
      final credStore = LocalCredentialStore(tokenStore);

      expect(await credStore.savedServices(), isEmpty);
      expect(await credStore.load(LoginServiceKind.tamBms), isNull);

      final bmsCred = SavedLoginCredential(
        username: 'alex.muster@stud.bmz.ch',
        password: 'super-secret-password',
        updatedAt: DateTime.utc(2026, 11, 26, 8, 30),
      );
      final outlookCred = SavedLoginCredential(
        username: 'alex.muster@bbcag.ch',
        password: 'outlook-secret-password',
        updatedAt: DateTime.utc(2026, 11, 26, 8, 31),
      );

      await credStore.save(LoginServiceKind.tamBms, bmsCred);
      await credStore.save(LoginServiceKind.outlook, outlookCred);

      final loadedBms = await credStore.load(LoginServiceKind.tamBms);
      expect(loadedBms, bmsCred);
      expect(
        await credStore.savedServices(),
        {LoginServiceKind.tamBms, LoginServiceKind.outlook},
      );

      await credStore.delete(LoginServiceKind.tamBms);
      expect(await credStore.load(LoginServiceKind.tamBms), isNull);
      expect(await credStore.savedServices(), {LoginServiceKind.outlook});

      await credStore.clearAll();
      expect(await credStore.savedServices(), isEmpty);
      expect(await credStore.load(LoginServiceKind.outlook), isNull);
    });
  });

  group('All-Day Holiday Relevance Filter', () {
    test('hides far-future holiday/teacher-training notices, keeps current/next week, and keeps normal lessons/exams', () {
      // Thursday 2026-11-26: current week Mon 23 Nov..Sun 29 Nov; next week Mon 30 Nov..Sun 6 Dec.
      final now = ZurichTime.wallClockToUtc(2026, 11, 26, 9, 0);

      final currentWeekHoliday = UnifiedCalendarEvent(
        id: 'hol-curr',
        title: 'Herbstferien',
        startDate: ZurichTime.wallClockToUtc(2026, 11, 24),
        endDate: ZurichTime.wallClockToUtc(2026, 11, 25),
        isAllDay: true,
        source: DataSourceKind.tamIntranet,
        category: CalendarEventCategory.lesson,
      );
      final nextWeekTraining = UnifiedCalendarEvent(
        id: 'train-next',
        title: 'Weiterbildung Lehrpersonen (unterrichtsfrei)',
        startDate: ZurichTime.wallClockToUtc(2026, 12, 3),
        endDate: ZurichTime.wallClockToUtc(2026, 12, 4),
        isAllDay: true,
        source: DataSourceKind.tamIntranet,
        category: CalendarEventCategory.lesson,
      );
      final farFutureFerien = UnifiedCalendarEvent(
        id: 'hol-far',
        title: 'Weihnachtsferien',
        startDate: ZurichTime.wallClockToUtc(2026, 12, 21),
        endDate: ZurichTime.wallClockToUtc(2027, 1, 3),
        isAllDay: true,
        source: DataSourceKind.tamIntranet,
        category: CalendarEventCategory.lesson,
      );
      final farFutureTraining = UnifiedCalendarEvent(
        id: 'train-far',
        title: 'Weiterbildung Lehrpersonen',
        startDate: ZurichTime.wallClockToUtc(2027, 1, 15),
        endDate: ZurichTime.wallClockToUtc(2027, 1, 16),
        isAllDay: true,
        source: DataSourceKind.icsTimetable,
        category: CalendarEventCategory.lesson,
      );
      final farFutureTimedLesson = UnifiedCalendarEvent(
        id: 'lesson-far',
        title: 'Mathematik',
        startDate: ZurichTime.wallClockToUtc(2027, 1, 15, 8, 15),
        endDate: ZurichTime.wallClockToUtc(2027, 1, 15, 9, 45),
        isAllDay: false,
        source: DataSourceKind.tamIntranet,
        category: CalendarEventCategory.lesson,
      );
      final farFutureTimedExam = UnifiedCalendarEvent(
        id: 'exam-far',
        title: 'Prüfung vor Ferien',
        startDate: ZurichTime.wallClockToUtc(2026, 12, 18, 10, 0),
        endDate: ZurichTime.wallClockToUtc(2026, 12, 18, 11, 0),
        isAllDay: false,
        source: DataSourceKind.extranet,
        category: CalendarEventCategory.exam,
      );

      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          currentWeekHoliday,
          now: now,
        ),
        isTrue,
      );
      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          nextWeekTraining,
          now: now,
        ),
        isTrue,
      );
      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          farFutureFerien,
          now: now,
        ),
        isFalse,
      );
      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          farFutureTraining,
          now: now,
        ),
        isFalse,
      );
      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          farFutureTimedLesson,
          now: now,
        ),
        isTrue,
      );
      expect(
        CalendarNoticeFilter.shouldShowInAgendaOrOverview(
          farFutureTimedExam,
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('Outlook Pick-Before-Display', () {
    test('parseCalendarsResponse defaults isSelected=false, refreshDeviceCalendars does not auto-enable, and unifiedCalendarEvents includes only selected Outlook calendars', () async {
      final raw = jsonEncode({
        'accountEmail': 'alex@bbcag.ch',
        'calendars': [
          {'id': 'cal-work', 'name': 'Kalender', 'colorHex': '#0078D4'},
          {'id': 'cal-team', 'name': 'Team Ferien', 'colorHex': '#107C10'},
        ],
      });

      final parsed = OutlookCalendarService.parseCalendarsResponse(raw);
      expect(parsed.accountEmail, 'alex@bbcag.ch');
      expect(parsed.calendars.length, 2);
      expect(parsed.calendars.every((c) => !c.isSelected), isTrue);

      final stubDeviceCal = _StubDeviceCalendarService(
        status: DeviceCalendarAuthStatus.granted,
        calendars: const [
          DeviceCalendarSummary(
            id: 'dev-1',
            title: 'Privat',
            sourceTitle: 'Outlook',
            isOutlookSource: true,
          ),
        ],
        events: [
          DeviceCalendarEvent(
            id: 'dev-ev-1',
            calendarID: 'dev-1',
            calendarTitle: 'Privat',
            title: 'Unselected Device Event',
            startDate: ZurichTime.wallClockToUtc(2026, 11, 27, 10, 0),
            endDate: ZurichTime.wallClockToUtc(2026, 11, 27, 11, 0),
            isAllDay: false,
            isOutlookSource: true,
          ),
        ],
      );

      final store = _createTestStore(deviceCalendarService: stubDeviceCal);
      addTearDown(store.dispose);

      // refreshDeviceCalendars must NOT auto-select calendars without user pick
      await store.refreshDeviceCalendars();
      expect(store.availableDeviceCalendars.length, 1);
      expect(store.preferences.selectedDeviceCalendarIDs, isEmpty);
      expect(
        store.unifiedCalendarEvents
            .where((e) => e.title == 'Unselected Device Event'),
        isEmpty,
      );

      // Apply Outlook calendars with only 'cal-work' selected
      final choices = [
        parsed.calendars[0].copyWith(isSelected: true),
        parsed.calendars[1].copyWith(isSelected: false),
      ];
      final evWork = ICSEvent(
        id: 'ev-work-1',
        title: 'Daily Standup',
        startDate: ZurichTime.wallClockToUtc(2026, 11, 26, 9, 0),
        endDate: ZurichTime.wallClockToUtc(2026, 11, 26, 9, 30),
        isAllDay: false,
      );
      final evTeam = ICSEvent(
        id: 'ev-team-1',
        title: 'Hidden Team Event',
        startDate: ZurichTime.wallClockToUtc(2026, 11, 26, 14, 0),
        endDate: ZurichTime.wallClockToUtc(2026, 11, 26, 15, 0),
        isAllDay: false,
      );

      await store.applyOutlookSelection(
        accountEmail: parsed.accountEmail!,
        calendars: choices,
        eventsByCalendarId: {
          'cal-work': [evWork],
          'cal-team': [evTeam],
        },
      );

      final unifiedTitles =
          store.unifiedCalendarEvents.map((e) => e.title).toSet();
      expect(unifiedTitles, contains('Daily Standup'));
      expect(unifiedTitles, isNot(contains('Hidden Team Event')));

      // Unselecting removes events immediately
      await store.toggleOutlookCalendarChoice('cal-work');
      expect(
        store.unifiedCalendarEvents.map((e) => e.title),
        isNot(contains('Daily Standup')),
      );
    });

    test('parseCalendarsResponse supports OWA CalendarGroups payloads and scripts stay CSP-safe without eval/Function', () {
      final owaRaw = jsonEncode({
        'Body': {
          'ResponseMessages': {
            'Items': [
              {
                'CalendarGroups': [
                  {
                    'Calendars': [
                      {
                        'FolderId': {'Id': 'AAMkCal1'},
                        'CalendarName': 'Meine Termine',
                        'CalendarColor': '#0078D4',
                      },
                      {
                        'FolderId': {'Id': 'AAMkCal2'},
                        'DisplayName': 'Ferienplan',
                      },
                    ],
                  },
                ],
              },
            ],
          },
        },
        'accountEmail': 'student@bbcag.ch',
      });

      final parsed = OutlookCalendarService.parseCalendarsResponse(owaRaw);
      expect(parsed.accountEmail, 'student@bbcag.ch');
      expect(parsed.calendars.length, 2);
      expect(parsed.calendars[0].name, 'Meine Termine');
      expect(parsed.calendars[1].name, 'Ferienplan');
      expect(parsed.calendars.every((c) => !c.isSelected), isTrue);

      final eventsRaw = jsonEncode({
        'AAMkCal1': [
          {
            'ItemId': {'Id': 'item-1'},
            'Subject': 'JavaFX Scene Navigator',
            'Start': '2026-11-26T12:00:00Z',
            'End': '2026-11-26T13:00:00Z',
            'Location': {'DisplayName': 'Attrium'},
            'IsAllDayEvent': false,
          },
        ],
      });
      final events = OutlookCalendarService.parseEventsResponse(
        eventsRaw,
        calendarNamesById: const {'AAMkCal1': 'Meine Termine'},
      );
      expect(events['AAMkCal1']?.length, 1);
      expect(events['AAMkCal1']!.single.title, 'JavaFX Scene Navigator');
      expect(events['AAMkCal1']!.single.location, 'Attrium');

      for (final script in [
        OutlookCalendarService.installPassiveObserverScript,
        OutlookCalendarService.extractUserAndCalendarsScript,
        OutlookCalendarService.buildFetchEventsScript(
          const ['AAMkCal1', 'shared:team@bbcag.ch'],
          DateTime.utc(2026, 11, 20),
          DateTime.utc(2026, 12, 20),
          ownerEmailsByCalendarId: const {'AAMkCal1': 'shared@bbcag.ch'},
        ),
      ]) {
        expect(script.contains('eval('), isFalse);
        expect(script.contains('new Function'), isFalse);
        expect(script.contains('AsyncFn'), isFalse);
      }

      // Shared & group calendar discovery checks
      expect(
        OutlookCalendarService.extractUserAndCalendarsScript,
        contains('calendarGroups'),
      );
      expect(
        OutlookCalendarService.extractUserAndCalendarsScript,
        contains('GetCalendarFolders'),
      );
      expect(
        OutlookCalendarService.extractUserAndCalendarsScript,
        contains('GetUserUnifiedGroups'),
      );
      expect(
        OutlookCalendarService.extractUserAndCalendarsScript
            .contains('if (calendars.length === 0) {\n  const restHeaders'),
        isFalse,
      );

      final sharedRaw = jsonEncode({
        'accountEmail': 'student@bbcag.ch',
        'calendars': [
          {
            'id': 'cal-own',
            'name': 'Calendar',
            'ownerEmail': 'student@bbcag.ch',
          },
          {
            'id': 'cal-shared',
            'name': 'Team Schichtplan',
            'ownerEmail': 'team@bbcag.ch',
            'isShared': true,
          },
        ],
      });
      final sharedParsed =
          OutlookCalendarService.parseCalendarsResponse(sharedRaw);
      expect(sharedParsed.calendars.length, 2);
      expect(sharedParsed.calendars[0].accountEmail, 'student@bbcag.ch');
      expect(sharedParsed.calendars[1].accountEmail, 'team@bbcag.ch');
      expect(sharedParsed.calendars.every((c) => !c.isSelected), isTrue);
    });
  });

  group('UI / Layout Widget Tests (390x844)', () {
    testWidgets('SectionHeader keeps trailing icon on right edge with zero overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'Zug heute',
                    trailing: IconButton(
                      icon: const Icon(Icons.swap_horiz_rounded),
                      onPressed: () {},
                    ),
                  ),
                  const SizedBox(height: 16),
                  SectionHeader(
                    title: 'Wetter',
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final headerRect = tester.getRect(find.byType(SectionHeader).first);
      final swapRect = tester.getRect(
        find.widgetWithIcon(IconButton, Icons.swap_horiz_rounded),
      );
      expect(swapRect.right, closeTo(headerRect.right, 1.5));
      expect(swapRect.center.dx, greaterThan(300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('DashboardView Weather renders 1 location, 2 locations, loading (isSyncing), and error with retry CTA without overflow', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 1 & 2 locations + loading + error
      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          weather: WeatherPreferences(
            homePlace: BBCCampus.zurich.weatherPlace,
          ),
        ),
        rawHttpClient: MockClient((request) async {
          if (request.url.host == 'app-prod-ws.meteoswiss-app.ch') {
            return http.Response(_meteoSwissPlzPayload(7.0), 200);
          }
          if (request.url.host == 'api.open-meteo.com') {
            return http.Response(
              jsonEncode({
                'current': {
                  'temperature_2m': 7.0,
                  'weather_code': 1,
                },
                'daily': {
                  'weather_code': [1],
                  'temperature_2m_max': [10.0],
                  'temperature_2m_min': [3.0],
                  'precipitation_probability_max': [10],
                },
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(store.dispose);

      // 1 location
      await tester.runAsync(() => store.refreshWeather());
      await tester.pumpWidget(_wrapWithApp(DashboardView(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('ZÜRICH'), findsNothing);
      expect(find.text('Bbc Zürich'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2 locations
      store.updatePreferences((p) {
        p.weather.workplacePlace = BBCCampus.stGallen.weatherPlace;
      });
      await tester.runAsync(() => store.refreshWeather());
      await tester.pumpAndSettle();
      expect(find.text('Bbc Zürich'), findsOneWidget);
      expect(find.text('Bbc St. Gallen'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Error state with retry CTA (fresh store with no cached snapshots)
      final errStore = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          weather: WeatherPreferences(
            homePlace: BBCCampus.zurich.weatherPlace,
          ),
        ),
        rawHttpClient: MockClient((request) async {
          if (request.url.host == 'app-prod-ws.meteoswiss-app.ch' ||
              request.url.host == 'api.open-meteo.com') {
            return http.Response('error', 503);
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(errStore.dispose);
      await tester.runAsync(() => errStore.refreshWeather());
      await tester.pumpWidget(_wrapWithApp(DashboardView(store: errStore)));
      await tester.pumpAndSettle();
      expect(errStore.weatherSync.lastError, isNotNull);
      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Loading state (isSyncing == true)
      final holdWeather = Completer<http.Response>();
      final loadStore = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          weather: WeatherPreferences(
            homePlace: BBCCampus.zurich.weatherPlace,
          ),
        ),
        rawHttpClient: MockClient((request) async {
          if (request.url.host == 'app-prod-ws.meteoswiss-app.ch') {
            return holdWeather.future;
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(() {
        if (!holdWeather.isCompleted) {
          holdWeather.complete(http.Response(_meteoSwissPlzPayload(6.0), 200));
        }
        loadStore.dispose();
      });

      await tester.pumpWidget(_wrapWithApp(DashboardView(store: loadStore)));
      Future<void>? pendingRefresh;
      await tester.runAsync(() async {
        pendingRefresh = loadStore.refreshWeather();
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pump();
      expect(loadStore.weatherSync.isSyncing, isTrue);
      expect(find.byType(CircularProgressIndicator), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        holdWeather.complete(http.Response(_meteoSwissPlzPayload(6.0), 200));
        await pendingRefresh;
      });
      await tester.pumpAndSettle();
      expect(loadStore.weatherSync.isSyncing, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CalendarView renders strictly ONE Stundenplan card even with multiple quarters', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final starts = SchoolQuarterCalendar.defaultStarts;
      expect(starts.length, greaterThanOrEqualTo(4));

      // Pick the current quarter and the next upcoming quarter so both satisfy t.end.isAfter(now)
      final nowUtc = DateTime.now().toUtc();
      final currentOrFutureStarts = <DateTime>[];
      for (var i = 0; i + 1 < starts.length; i++) {
        if (starts[i + 1].isAfter(nowUtc)) {
          currentOrFutureStarts.add(starts[i]);
        }
      }
      expect(currentOrFutureStarts.length, greaterThanOrEqualTo(2));

      final q1Start = currentOrFutureStarts[0];
      final q2Start = currentOrFutureStarts[1];
      DateTime firstMondayOnOrAfter(DateTime start) {
        var d = start;
        while (ZurichTime.gregorianWeekday(d) != 2) {
          d = ZurichTime.addZurichDays(d, 1);
        }
        return ZurichTime.wallClockToUtc(
          ZurichTime.toZurich(d).year,
          ZurichTime.toZurich(d).month,
          ZurichTime.toZurich(d).day,
          8,
          15,
        );
      }

      final monQ1 = firstMondayOnOrAfter(q1Start);
      final monQ2 = firstMondayOnOrAfter(q2Start);

      final store = _createTestStore();
      addTearDown(store.dispose);

      await tester.runAsync(() async {
        store.applyTAMSyncResult(
          TAMSyncPayload(
            schoolSlug: 'bmz',
            events: [
              ICSEvent(
                id: 'q1-math',
                title: 'Mathematik Q1',
                location: '101',
                startDate: monQ1,
                endDate: monQ1.add(const Duration(minutes: 90)),
                isAllDay: false,
              ),
              ICSEvent(
                id: 'q2-phys',
                title: 'Physik Q2',
                location: '202',
                startDate: monQ2,
                endDate: monQ2.add(const Duration(minutes: 90)),
                isAllDay: false,
              ),
            ],
          ),
          vocationalOverride: false,
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });

      await tester.pumpWidget(_wrapWithApp(CalendarView(store: store)));
      await tester.pumpAndSettle();

      // AppBar shows calendar sources icon top-left without "Heute" in leading,
      // and hides the Extranet timetable notice
      final calendarAppBar = find.descendant(
        of: find.byType(CalendarView),
        matching: find.byType(AppBar),
      );
      expect(
        find.descendant(
          of: calendarAppBar,
          matching: find.byIcon(Icons.event_note_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: calendarAppBar,
          matching: find.text('Heute'),
        ),
        findsNothing,
      );
      expect(
        find.textContaining('Das Extranet bietet keine Stundenplan-API'),
        findsNothing,
      );

      // Stundenplan dropdown & Mo/Di toggle are hidden; Heute/Morgen quick buttons sit below Agenda/Woche/Monat
      expect(find.text('Stundenplan · Montag & Dienstag'), findsNothing);
      expect(find.text('Mo/Di Stundenplan · Mi-Fr Kalender'), findsNothing);
      expect(find.byKey(const ValueKey('calendar_quick_today')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('calendar_quick_tomorrow')),
        findsOneWidget,
      );
      expect(find.text('Intelligenter Kalender'), findsNothing);
      expect(find.textContaining('Mi - Fr'), findsNothing);

      final todayBtnRect =
          tester.getRect(find.byKey(const ValueKey('calendar_quick_today')));
      final modeRect =
          tester.getRect(find.byType(SegmentedButton<CalendarViewMode>));
      expect(todayBtnRect.top, greaterThanOrEqualTo(modeRect.bottom));
      expect(tester.takeException(), isNull);

      // Verify SegmentedButton dark mode theme uses subtle neutral grays without purple tint
      final darkTheme = BbcTheme.dark();
      const darkColors = BbcColors.dark;
      final segStyle = darkTheme.segmentedButtonTheme.style!;
      final unselectedBg = segStyle.backgroundColor!.resolve({})!;
      final selectedBg =
          segStyle.backgroundColor!.resolve({WidgetState.selected})!;
      final unselectedSide = segStyle.side!.resolve({});
      final selectedSide = segStyle.side!.resolve({WidgetState.selected});
      expect(unselectedBg, const Color(0xFF141414));
      expect(selectedBg, const Color(0xFF282828));
      expect(selectedBg, isNot(unselectedBg));
      expect((selectedBg.r * 255).round(), (selectedBg.g * 255).round());
      expect((selectedBg.g * 255).round(), (selectedBg.b * 255).round());
      expect(unselectedSide, isNotNull);
      expect(unselectedSide!.color, isNot(Colors.transparent));
      expect(unselectedSide.color.a, greaterThan(0));
      expect(selectedSide?.color.a, greaterThan(unselectedSide.color.a));

      // Verify dark primaryButton is dark & subtle (not bright lavender) with crisp white contrast
      expect(darkColors.primaryButton.computeLuminance(), lessThan(0.12));
      final btnBg = darkTheme.filledButtonTheme.style!.backgroundColor!.resolve({});
      expect(btnBg, darkColors.primaryButton);
    });

    testWidgets('GradesView puts calculator in top-left AppBar.leading, navigates to SubjectGradesDetailPage with untruncated long exam titles, and hides Tippe für alle Noten', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const longExamTitle =
          'Leistungsbeurteilung 2: Verteilte Systeme, Authentifizierung, Token-Persistenz und sichere Netzwerkarchitektur';
      expect(longExamTitle.length, greaterThan(80));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          manualGrades: [
            ManualGradeEntry(
              id: 'm183-1',
              school: SchoolGradeCategory.berufsschule,
              subject: 'Modul 183',
              title: longExamTitle,
              grade: 5.5,
              weightDisplay: '1',
              date: DateTime.utc(2026, 11, 20),
            ),
            ManualGradeEntry(
              id: 'm183-2',
              school: SchoolGradeCategory.berufsschule,
              subject: 'Modul 183',
              title: 'Kurze LB',
              grade: 5.0,
              weightDisplay: '0.5',
              date: DateTime.utc(2026, 11, 22),
            ),
            ManualGradeEntry(
              id: 'm162-1',
              school: SchoolGradeCategory.berufsschule,
              subject: 'Modul 162',
              title: 'Datenmodellierung',
              grade: 5.25,
              weightDisplay: '1',
              date: DateTime.utc(2026, 11, 21),
            ),
          ],
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(GradesView(store: store)));
      await tester.pumpAndSettle();

      // Calculator icon sits top-left in AppBar.leading
      final gradesAppBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(gradesAppBar.leading, isNotNull);
      final calcRect =
          tester.getRect(find.byIcon(Icons.calculate_outlined));
      final settingsRect =
          tester.getRect(find.byIcon(Icons.settings_outlined));
      expect(calcRect.left, lessThan(settingsRect.left));

      expect(find.text('Tippe für alle Noten'), findsNothing);
      expect(find.text('Tippen für alle Noten'), findsNothing);
      final filterField = tester.widget<TextField>(find.byType(TextField).first);
      expect(filterField.decoration?.hintText, 'Fächer suchen');
      expect(find.text('Modul 183'), findsOneWidget);
      expect(find.text('Modul 162'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final m183Box = find.ancestor(
        of: find.text('Modul 183'),
        matching: find.byType(ConstrainedBox),
      ).first;
      final m162Box = find.ancestor(
        of: find.text('Modul 162'),
        matching: find.byType(ConstrainedBox),
      ).first;
      final m183Rect = tester.getRect(m183Box);
      final m162Rect = tester.getRect(m162Box);
      expect(m183Rect.height, greaterThanOrEqualTo(68));
      expect(m183Rect.height, closeTo(m162Rect.height, 0.5));

      // Tap Modul 183 to push SubjectGradesDetailPage with complete untruncated grade title
      await tester.tap(find.text('Modul 183'));
      await tester.pumpAndSettle();

      final longTitleFinder = find.text(longExamTitle);
      final shortTitleFinder = find.text('Kurze LB');
      expect(longTitleFinder, findsOneWidget);
      expect(shortTitleFinder, findsOneWidget);

      final longTextWidget = tester.widget<Text>(longTitleFinder);
      expect(longTextWidget.maxLines, isNull);
      expect(longTextWidget.overflow, isNull);
      expect(tester.takeException(), isNull);

      // Pop back and open Grade Calculator to test searchable subject picker
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.calculate_outlined));
      await tester.pumpAndSettle();

      expect(find.text('Leere Berechnung'), findsOneWidget);
      await tester.tap(find.text('Leere Berechnung'));
      await tester.pumpAndSettle();

      // Filter dropdown subjects via search bar
      await tester.enterText(
        find.descendant(
          of: find.byType(BottomSheet).last,
          matching: find.byType(TextField),
        ),
        '183',
      );
      await tester.pumpAndSettle();
      final filteredOption = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.text('Modul 183'),
      );
      expect(filteredOption, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet).last,
          matching: find.text('Modul 162'),
        ),
        findsNothing,
      );

      await tester.tap(filteredOption);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('WorkingHoursView hides work badge, removes Lernende block below monthly hours, and prefers closed punches', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final tempDir = Directory.systemTemp.createTempSync('bbc_hours_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final cacheStore = LocalCacheStore(
        directory: tempDir,
        enablePlatformChannels: false,
      );
      final now = DateTime.now().toUtc();
      await tester.runAsync(() async {
        await cacheStore.save<ExtranetDashboardSnapshot>(
          AppCacheKey.extranetSnapshot,
          ExtranetDashboardSnapshot(
            todayRecords: [
              TimesheetRecord(
                id: 'work-1',
                date: now,
                interval: const TimesheetInterval(from: '08:00', to: '12:00'),
                category: 'work',
              ),
              TimesheetRecord(
                id: 'school-1',
                date: now,
                interval: const TimesheetInterval(type: 'days', amount: 1.0),
              ),
            ],
            calculationBases: [
              CalculationBase(
                id: 'cb-1',
                workModelName: 'Lernende',
                timebaseInMinutes: 492,
                workTimePercentage: 100,
                numberOfVacationDaysPerYear: 25,
                validFrom: DateTime.utc(2026, 1, 1),
              ),
            ],
          ),
          (s) => s.toJson(),
          syncedAt: now,
        );
      });

      final store = _createTestStore(cacheStore: cacheStore);
      addTearDown(store.dispose);
      await tester.runAsync(() => store.bootstrap());

      await tester.pumpWidget(_wrapWithApp(WorkingHoursView(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('08:00 - 12:00'), findsOneWidget);
      expect(find.text('work'), findsNothing);
      expect(find.text('Work'), findsNothing);
      expect(find.text('1 Schultag'), findsOneWidget);
      // Only the top Hero card title shows "Lernende", never the removed block under monthly hours
      expect(find.text('Lernende'), findsOneWidget);
      expect(find.textContaining('Ferientage/Jahr'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('GradesView BMS tab keeps summary rectangle, removes criteria list & bmsRoundToggle', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          showBMSTab: true,
          manualGrades: [
            ManualGradeEntry(
              id: 'bms-math-1',
              school: SchoolGradeCategory.bms,
              subject: 'Mathematik',
              title: 'Probe 1',
              grade: 5.5,
              weightDisplay: '1',
              date: DateTime.utc(2026, 11, 20),
            ),
          ],
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(GradesView(store: store)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('BMS'));
      await tester.pumpAndSettle();

      expect(find.text('Semester bestanden'), findsOneWidget);
      expect(find.text('Gesamtschnitt aller Fächer >= 4.0'), findsNothing);
      expect(find.text('Max. 2 ungenügende Fächer (< 4.0)'), findsNothing);
      expect(find.text('Alle drei BMS-Promotionskriterien sind erfüllt.'), findsNothing);
      expect(find.text('Fachnoten auf 0.5 runden (BMV)'), findsNothing);
      expect(find.byType(Switch), findsNothing);

      final gradesScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Mathematik'),
        200,
        scrollable: gradesScrollable,
      );
      expect(find.text('Mathematik'), findsOneWidget);
      expect(find.text('Fachnoten auf 0.5 runden (BMV)'), findsNothing);
      expect(find.byType(Switch), findsNothing);

      await tester.scrollUntilVisible(
        find.text('TAM in Einstellungen verwalten'),
        200,
        scrollable: gradesScrollable,
      );
      expect(find.text('Fachnoten auf 0.5 runden (BMV)'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsView renders 3 tabs without Übersicht, omits Standort/Farbschema/Oberfläche on Allgemein, keeps bmsRoundToggle/JSON export/delete/About-onboarding + 1.0.0-beta.16 (16), and DashboardCustomizeSheet holds the single Standort selector', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(SettingsView(store: store)));
      await tester.pumpAndSettle();

      // SettingsView has strictly 3 tabs: Verbindungen, Mitteilungen, Allgemein (no Übersicht)
      expect(find.text('Übersicht'), findsNothing);
      final doneButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Fertig'),
      );
      expect(
        doneButton.style?.backgroundColor?.resolve({}),
        Theme.of(tester.element(find.text('Fertig')))
            .extension<BbcColors>()!
            .primaryButton,
      );
      expect(find.text('Verbindungen'), findsOneWidget);
      expect(find.text('Mitteilungen'), findsAtLeastNWidgets(1));
      expect(find.text('Allgemein'), findsOneWidget);
      expect(SettingsTab.values, [
        SettingsTab.connections,
        SettingsTab.notifications,
        SettingsTab.general,
      ]);

      // General tab: NO Standort selector, NO 100% Lokal, NO Farbschema, NO Oberfläche,
      // keeps bmsRoundToggle, JSON export + delete inside Daten card, Onboarding wiederholen + Beta 4 version in Über die App
      await tester.tap(find.text('Allgemein'));
      await tester.pumpAndSettle();
      expect(find.text('Bbc Standort'), findsNothing);
      expect(find.text('Bbc-Standort wählen'), findsNothing);
      expect(find.textContaining('100% Lokal'), findsNothing);
      expect(find.text('Farbschema'), findsNothing);
      expect(find.text('Color Theme'), findsNothing);
      expect(find.text('Oberfläche'), findsNothing);
      expect(find.text('Material Design'), findsNothing);
      expect(find.text('Liquid Glass'), findsNothing);

      final generalScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Fachnoten auf 0.5 runden (BMV)'),
        200,
        scrollable: generalScrollable,
      );
      expect(find.text('Fachnoten auf 0.5 runden (BMV)'), findsOneWidget);
      final roundBefore = store.preferences.bmsRoundToHalfGrade;
      await tester.tap(find.text('Fachnoten auf 0.5 runden (BMV)'));
      await tester.pumpAndSettle();
      expect(store.preferences.bmsRoundToHalfGrade, !roundBefore);

      await tester.scrollUntilVisible(
        find.text('Daten als JSON herunterladen'),
        200,
        scrollable: generalScrollable,
      );
      expect(find.text('Daten'), findsOneWidget);
      expect(find.text('Daten als JSON herunterladen'), findsOneWidget);
      expect(find.text('Alle lokalen Daten löschen'), findsOneWidget);
      expect(find.textContaining('100% Lokal'), findsNothing);
      final dataCard = find.ancestor(
        of: find.text('Daten als JSON herunterladen'),
        matching: find.byType(BbcCard),
      ).first;
      expect(
        find.descendant(
          of: dataCard,
          matching: find.text('Alle lokalen Daten löschen'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dataCard,
          matching: find.text('Onboarding wiederholen'),
        ),
        findsNothing,
      );

      final exportRect =
          tester.getRect(find.text('Daten als JSON herunterladen'));
      final deleteRect =
          tester.getRect(find.text('Alle lokalen Daten löschen'));
      expect(deleteRect.top, greaterThan(exportRect.bottom));

      await tester.scrollUntilVisible(
        find.text('Onboarding wiederholen'),
        200,
        scrollable: generalScrollable,
      );
      expect(find.text('Über die App'), findsOneWidget);
      expect(find.text('Etwa Time'), findsOneWidget);
      expect(AppVersion.displayVersion, '1.0.0-beta.16 (16)');
      expect(find.text('1.0.0-beta.16 (16)'), findsOneWidget);
      expect(find.text('Onboarding wiederholen'), findsOneWidget);
      expect(find.text('Alle lokalen Daten löschen'), findsOneWidget);

      final aboutCard = find.ancestor(
        of: find.text('Version'),
        matching: find.byType(BbcCard),
      ).first;
      expect(
        find.descendant(
          of: aboutCard,
          matching: find.text('Nach Updates suchen'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: aboutCard,
          matching: find.text('Datenschutz'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: aboutCard,
          matching: find.text('Onboarding wiederholen'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: aboutCard,
          matching: find.text('Alle lokalen Daten löschen'),
        ),
        findsNothing,
      );

      final aboutRect = tester.getRect(find.text('Über die App'));
      final onboardingRect = tester.getRect(find.text('Onboarding wiederholen'));
      expect(onboardingRect.top, greaterThan(aboutRect.bottom));
      expect(deleteRect.top, lessThan(aboutRect.top));
      expect(find.text('Farbschema'), findsNothing);
      expect(find.text('Oberfläche'), findsNothing);
      expect(find.text('Bbc Standort'), findsNothing);
      expect(find.text('Bbc-Standort wählen'), findsNothing);
      expect(tester.takeException(), isNull);

      // Connections tab: verify Notenquelle (Experimentell), 30/60 Min, Outlook, and no delete saved logins button
      await tester.tap(find.text('Verbindungen'));
      await tester.pumpAndSettle();

      final connScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Notenquelle (Experimentell)'),
        200,
        scrollable: connScrollable,
      );
      expect(find.text('Notenquelle (Experimentell)'), findsOneWidget);
      expect(find.text('BMS-Noten aus TAM'), findsOneWidget);
      expect(find.text('Berufsschule-Noten aus TAM'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('1 Min. (Exp.)'),
        200,
        scrollable: connScrollable,
      );
      expect(find.text('1 Min. (Exp.)'), findsOneWidget);
      expect(find.text('5 Min.'), findsOneWidget);
      expect(find.text('10 Min.'), findsOneWidget);
      expect(find.text('30 Min.'), findsOneWidget);
      expect(find.text('1 Std.'), findsOneWidget);

      final r5 = tester.getRect(find.text('5 Min.'));
      final r10 = tester.getRect(find.text('10 Min.'));
      final r30 = tester.getRect(find.text('30 Min.'));
      final r60 = tester.getRect(find.text('1 Std.'));
      final r1m = tester.getRect(find.text('1 Min. (Exp.)'));
      expect(r10.center.dy, closeTo(r5.center.dy, 1.5));
      expect(r30.center.dy, closeTo(r5.center.dy, 1.5));
      expect(r60.center.dy, closeTo(r5.center.dy, 1.5));
      expect(r1m.top, greaterThan(r5.bottom));

      await tester.ensureVisible(find.text('1 Min. (Exp.)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 Min. (Exp.)'));
      await tester.pumpAndSettle();
      expect(store.preferences.tamBackgroundSyncIntervalMinutes, 1);

      await tester.scrollUntilVisible(
        find.text('Mit Microsoft-Konto anmelden'),
        200,
        scrollable: connScrollable,
      );
      expect(find.text('Microsoft Outlook'), findsAtLeastNWidgets(1));

      await tester.scrollUntilVisible(
        find.text('Synchronisation'),
        200,
        scrollable: connScrollable,
      );
      expect(find.text('Alle gespeicherten Logins löschen'), findsNothing);
      expect(find.text('Delete All Saved Logins'), findsNothing);
      expect(find.text('Gespeicherte Logins'), findsNothing);

      // Notifications tab: clean short title, no test notification button
      await tester.tap(find.text('Mitteilungen').first);
      await tester.pumpAndSettle();
      expect(find.text('Mitteilungen'), findsAtLeastNWidgets(2));
      expect(find.text('Android-Berechtigungsstatus'), findsNothing);
      expect(find.text('Testmitteilung senden'), findsNothing);

      // Overview customization sheet holds the single Bbc Standort selector
      await tester.pumpWidget(_wrapWithApp(DashboardCustomizeSheet(store: store)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bbc Standort'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bbc Standort'), findsOneWidget);
      expect(find.text('Bbc-Standort wählen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Surface Styles, Theme Contrast & JSON Data Export', () {
    testWidgets('BbcTheme.light / BbcTheme.dark with Material & Liquid Glass preserve WCAG contrast and AppBar brandPrimary icon colors', (tester) async {
      double contrastRatio(Color a, Color b) {
        final l1 = a.computeLuminance();
        final l2 = b.computeLuminance();
        final bright = l1 > l2 ? l1 : l2;
        final dark = l1 > l2 ? l2 : l1;
        return (bright + 0.05) / (dark + 0.05);
      }

      final contrastFailures = <String>[];
      for (final style in AppSurfaceStyle.values) {
        expect(AppSurfaceStyle.fromJson(style.toJson()), style);

        final prefs = DisplayPreferences(surfaceStyle: style);
        final roundTripped = DisplayPreferences.fromJson(prefs.toJson());
        expect(roundTripped.surfaceStyle, style);

        for (final brightness in Brightness.values) {
          final resolved = BbcColors.resolve(
            brightness,
            surfaceStyle: style,
          );
          expect(
            resolved.isLiquidGlass,
            style == AppSurfaceStyle.liquidGlass,
          );
          final brandVsCanvas =
              contrastRatio(resolved.brandPrimary, resolved.canvas);
          if (brandVsCanvas < 4.5) {
            contrastFailures.add(
              '$brightness $style brandPrimary vs canvas: ${brandVsCanvas.toStringAsFixed(2)}',
            );
          }

          final themeData = brightness == Brightness.light
              ? BbcTheme.light(surfaceStyle: style)
              : BbcTheme.dark(surfaceStyle: style);

          final onPrimaryContrast = contrastRatio(
            themeData.colorScheme.onPrimary,
            resolved.brandPrimary,
          );
          if (onPrimaryContrast < 4.5) {
            contrastFailures.add(
              '$brightness $style onPrimary vs brandPrimary: ${onPrimaryContrast.toStringAsFixed(2)}',
            );
          }
          expect(
            themeData.scaffoldBackgroundColor,
            style == AppSurfaceStyle.liquidGlass
                ? Colors.transparent
                : resolved.canvas,
          );

          late ThemeData capturedTheme;
          late BbcColors capturedColors;
          await tester.pumpWidget(
            MaterialApp(
              theme: themeData,
              themeAnimationDuration: Duration.zero,
              home: Builder(
                builder: (ctx) {
                  capturedTheme = Theme.of(ctx);
                  capturedColors = ctx.bbcColors;
                  return const SizedBox.shrink();
                },
              ),
            ),
          );
          expect(capturedColors.brandPrimary, resolved.brandPrimary);
          expect(
            capturedTheme.appBarTheme.iconTheme?.color,
            capturedColors.brandPrimary,
          );
          expect(
            capturedTheme.appBarTheme.actionsIconTheme?.color,
            capturedColors.brandPrimary,
          );
          expect(
            capturedTheme.textButtonTheme.style?.foregroundColor?.resolve({}),
            brightness == Brightness.dark
                ? BbcColors.dark.inkPrimary
                : BbcColors.light.brandPrimary,
          );
        }
      }
      expect(contrastFailures, isEmpty);

      expect(AppSurfaceStyle.fromJson('unknown-style'), AppSurfaceStyle.material);
    });

    test('AppStore.buildLocalDataExportJson emits valid JSON with preferences, manualGrades, reminders, and snapshots while excluding raw tokens/passwords', () async {
      final tempDir = Directory.systemTemp.createTempSync('bbc_export_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final cacheStore = LocalCacheStore(
        directory: tempDir,
        enablePlatformChannels: false,
      );
      await cacheStore.save<ExtranetDashboardSnapshot>(
        AppCacheKey.extranetSnapshot,
        ExtranetDashboardSnapshot(
          grades: [
            ExtranetGrade(
              id: 'ext-grade-1',
              grade: 5.5,
              moduleName: 'Modul 187',
            ),
          ],
        ),
        (s) => s.toJson(),
        syncedAt: DateTime.utc(2026, 11, 25),
      );
      await cacheStore.save<MoodleSnapshot>(
        AppCacheKey.moodleSnapshot,
        MoodleSnapshot(
          courses: [
            MoodleCourse(
              id: 42,
              shortName: 'M187',
              fullName: 'Modul 187 Grundlagen',
            ),
          ],
        ),
        (s) => s.toJson(),
        syncedAt: DateTime.utc(2026, 11, 25),
      );

      final store = _createTestStore(cacheStore: cacheStore);
      addTearDown(store.dispose);

      // Seed sensitive OAuth tokens & saved credentials that must NEVER leak into JSON export
      const secretToken = 'secret-oauth-access-token-xyz';
      const secretRefresh = 'secret-oauth-refresh-token-xyz';
      const secretPassword = 'super-secret-tam-password-999';
      await store.container.tokenStore.saveJson(
        'extranet.oauth.token',
        ExtranetToken(
          accessToken: secretToken,
          refreshToken: secretRefresh,
          tokenType: 'Bearer',
          scope: 'openid',
          expiresAt: DateTime.utc(2026, 12, 1),
        ),
        (t) => t.toJson(),
      );
      await LocalCredentialStore(store.container.tokenStore).save(
        LoginServiceKind.tamBms,
        SavedLoginCredential(
          username: 'alex@stud.bmz.ch',
          password: secretPassword,
          updatedAt: DateTime.utc(2026, 11, 26),
        ),
      );

      await store.bootstrap();

      store.updatePreferences((p) {
        p.surfaceStyle = AppSurfaceStyle.liquidGlass;
        p.manualGrades = [
          ManualGradeEntry(
            id: 'man-1',
            school: SchoolGradeCategory.bms,
            subject: 'Mathematik',
            title: 'Probe',
            grade: 5.25,
            date: DateTime.utc(2026, 11, 24),
          ),
        ];
        p.reminders = [
          PersonalReminder(
            id: 'rem-1',
            title: 'Notenauszug einreichen',
            dueDate: DateTime.utc(2026, 11, 30),
          ),
        ];
      });

      final jsonString = store.buildLocalDataExportJson();
      final decoded = jsonDecode(jsonString) as Map<String, dynamic>;

      expect(AppVersion.versionName, '1.0.0-beta.16');
      expect(decoded['appVersion'], '1.0.0-beta.16');
      expect(decoded['exportedAt'], isA<String>());

      final prefsJson = decoded['preferences'] as Map<String, dynamic>;
      expect(prefsJson['surfaceStyle'], 'liquidGlass');
      expect((prefsJson['manualGrades'] as List<dynamic>).length, 1);
      expect((prefsJson['reminders'] as List<dynamic>).length, 1);

      final extranetJson = decoded['extranetSnapshot'] as Map<String, dynamic>;
      expect((extranetJson['grades'] as List<dynamic>).length, 1);
      final moodleJson = decoded['moodleSnapshot'] as Map<String, dynamic>;
      expect((moodleJson['courses'] as List<dynamic>).length, 1);

      expect(jsonString, isNot(contains(secretToken)));
      expect(jsonString, isNot(contains(secretRefresh)));
      expect(jsonString, isNot(contains(secretPassword)));
      expect(jsonString, isNot(contains('accessToken')));
      expect(jsonString, isNot(contains('refreshToken')));
    });
  });

  group('Outlook Selected Calendars End-to-End Display', () {
    test('buildFetchEventsScript emits whole-second UTC ISO timestamps and parseEventsResponse handles wrapped + legacy formats', () {
      final start = DateTime.utc(2026, 11, 20, 8, 5, 9, 123, 456);
      final end = DateTime.utc(2026, 12, 20, 18, 30, 0, 789, 10);
      final script = OutlookCalendarService.buildFetchEventsScript(
        ['cal-personal', 'cal-shared'],
        start,
        end,
        ownerEmailsByCalendarId: {
          'cal-shared': 'inf_ba_bav_api_zh@bbcag.ch',
        },
      );

      expect(script, contains('2026-11-20T08:05:09Z'));
      expect(script, contains('2026-12-20T18:30:00Z'));
      expect(script, isNot(contains('.123456Z')));
      expect(script, contains('eventsByCalendar'));
      expect(script, contains('diagnostics'));

      // Wrapped format ({ eventsByCalendar, diagnostics })
      final wrappedRaw = jsonEncode({
        'eventsByCalendar': {
          'cal-shared': [
            {
              'Id': 'ev-1',
              'Subject': 'JavaFX Scene Navigator (Attrium)',
              'Start': {'DateTime': '2026-11-26T12:00:00', 'TimeZone': 'UTC'},
              'End': {'DateTime': '2026-11-26T13:30:00', 'TimeZone': 'UTC'},
              'Location': {'DisplayName': 'BBC Attrium'},
            },
          ],
        },
        'diagnostics': ['cal-shared=>1 [gcv_folder_noanchor:200]'],
      });

      final parsedWrapped = OutlookCalendarService.parseEventsResponse(
        wrappedRaw,
        calendarNamesById: const {
          'cal-shared': 'Informatik Basislehrjahr Applikationsentwicklung (ZH)',
        },
      );
      expect(parsedWrapped['cal-shared'], hasLength(1));
      expect(
        parsedWrapped['cal-shared']!.first.title,
        'JavaFX Scene Navigator (Attrium)',
      );
      expect(parsedWrapped['cal-shared']!.first.location, 'BBC Attrium');
      expect(
        OutlookCalendarService.extractEventDiagnostics(wrappedRaw),
        ['cal-shared=>1 [gcv_folder_noanchor:200]'],
      );

      // Legacy format ({ calId: [...] }) with OWA StartWithTimeZone fallback
      final legacyRaw = jsonEncode({
        'cal-personal': [
          {
            'ItemId': {'Id': 'owa-99'},
            'Subject': 'Team Daily Standup',
            'StartWithTimeZone': '2026-11-27T08:00:00Z',
            'EndWithTimeZone': '2026-11-27T08:30:00Z',
          },
        ],
      });
      final parsedLegacy = OutlookCalendarService.parseEventsResponse(
        legacyRaw,
        calendarNamesById: const {'cal-personal': 'Calendar'},
      );
      expect(parsedLegacy['cal-personal'], hasLength(1));
      expect(parsedLegacy['cal-personal']!.first.title, 'Team Daily Standup');
    });

    testWidgets('OutlookLoginSheet keeps IsolatedWebView mounted in IndexedStack across steps', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        return tester.binding.setSurfaceSize(null);
      });

      final store = _createTestStore();
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(OutlookLoginSheet(store: store)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final indexedStackFinder = find.byType(IndexedStack);
      expect(indexedStackFinder, findsOneWidget);
      final webViewFinder = find.byKey(const ValueKey('outlook_isolated_webview'));
      expect(
        find.descendant(of: indexedStackFinder, matching: webViewFinder),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('applyOutlookSelection feeds personal + shared Outlook events into CalendarViewModel and CalendarView', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      final todayZurich = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
      final eventStart = todayZurich.add(const Duration(hours: 9));
      final eventEnd = todayZurich.add(const Duration(hours: 11));
      // Also test next Monday to ensure smart-split fallback shows Outlook on Mon/Tue when no timetable is present
      var mondayZurich = todayZurich;
      while (ZurichTime.toZurich(mondayZurich).weekday != DateTime.monday) {
        mondayZurich = ZurichTime.addZurichDays(mondayZurich, 1);
      }

      const personalId = 'personal-cal-id';
      const sharedId = 'shared-bbc-cal-id';
      const personalTitle = 'Mein Outlook Termin';
      const sharedTitle = 'Aufgaben besprechen in 2-3er Teams';

      await tester.runAsync(() async {
        await store.applyOutlookSelection(
          accountEmail: 'zpetzb@bbcag.ch',
          calendars: [
            OutlookCalendarChoice(
              id: personalId,
              name: 'Calendar',
              isSelected: true,
              accountEmail: 'bruno.petzold@bbcag.ch',
            ),
            OutlookCalendarChoice(
              id: sharedId,
              name: 'Informatik Basislehrjahr Applikationsentwicklung (ZH)',
              isSelected: true,
              accountEmail: 'inf_ba_bav_api_zh@bbcag.ch',
            ),
          ],
          eventsByCalendarId: {
            personalId: [
              ICSEvent(
                id: 'outlook-p-1',
                title: personalTitle,
                startDate: mondayZurich.add(const Duration(hours: 10)),
                endDate: mondayZurich.add(const Duration(hours: 11)),
                isAllDay: false,
              ),
            ],
            sharedId: [
              ICSEvent(
                id: 'outlook-s-1',
                title: sharedTitle,
                location: 'Attrium',
                startDate: eventStart,
                endDate: eventEnd,
                isAllDay: false,
              ),
            ],
          },
        );
      });

      final unified = store.unifiedCalendarEvents;
      expect(unified.where((e) => e.source == DataSourceKind.outlook), hasLength(2));

      final vm = CalendarViewModel(store);
      expect(
        vm.eventsOn(todayZurich).map((e) => e.title),
        contains(sharedTitle),
      );
      expect(
        vm.eventsOn(mondayZurich).map((e) => e.title),
        contains(personalTitle),
      );
      expect(
        vm.agendaSections
            .expand((s) => s.events)
            .map((e) => e.title),
        containsAll([sharedTitle, personalTitle]),
      );

      await tester.pumpWidget(_wrapWithApp(CalendarView(store: store)));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text(sharedTitle),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(sharedTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('DayTimelineLayout stacks >=30m sequential events full width, splits 15m close-adjacent & overlapping events side by side, and separates all-day events', () {
      UnifiedCalendarEvent makeEvent(
        String id,
        String title,
        int startH,
        int startM,
        int endH,
        int endM, {
        bool isAllDay = false,
      }) {
        return UnifiedCalendarEvent(
          id: id,
          title: title,
          startDate: ZurichTime.wallClockToUtc(2026, 11, 26, startH, startM),
          endDate: ZurichTime.wallClockToUtc(2026, 11, 26, endH, endM),
          isAllDay: isAllDay,
          source: DataSourceKind.outlook,
          category: CalendarEventCategory.event,
        );
      }

      final events = [
        makeEvent('all', 'Birthday', 0, 0, 23, 59, isAllDay: true),
        makeEvent('s1', 'Lesson 1', 8, 30, 9, 15),
        makeEvent('s2', 'Workshop', 9, 15, 9, 45),
        makeEvent('o1', 'Workshop A', 10, 0, 11, 0),
        makeEvent('o2', 'Workshop B', 10, 30, 11, 30),
        makeEvent('p1', 'Putzdienst', 12, 45, 13, 0),
        makeEvent('p2', 'Separation of Concerns', 13, 0, 13, 30),
      ];

      final layout = DayTimelineLayout.compute(events, compactRange: true);
      expect(layout.allDayEvents.map((e) => e.id), ['all']);
      expect(layout.startHour, 8);
      expect(layout.endHour, 14);
      expect(layout.blocks, hasLength(6));

      final fullLayout = DayTimelineLayout.compute(events);
      expect(fullLayout.startHour, 6);
      expect(fullLayout.endHour, 18);

      final s1 = layout.blocks.firstWhere((b) => b.event.id == 's1');
      final s2 = layout.blocks.firstWhere((b) => b.event.id == 's2');
      final o1 = layout.blocks.firstWhere((b) => b.event.id == 'o1');
      final o2 = layout.blocks.firstWhere((b) => b.event.id == 'o2');
      final p1 = layout.blocks.firstWhere((b) => b.event.id == 'p1');
      final p2 = layout.blocks.firstWhere((b) => b.event.id == 'p2');

      expect(s1.columnCount, 1);
      expect(s2.columnCount, 1);
      expect(o1.columnCount, 2);
      expect(o2.columnCount, 2);
      expect(o1.column, isNot(o2.column));
      expect(p1.columnCount, 2);
      expect(p2.columnCount, 2);
      expect(p1.column, isNot(p2.column));
    });

    testWidgets('CalendarView removes scrollable filter bar, renders hourly timeline for dense Agenda/Woche/Monat days in Liquid Glass without GridView or exceptions', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final today = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
      // Build 400+ events spanning 80 days across 2 Outlook calendars with noisy email signature notes
      final cal1Events = <ICSEvent>[
        for (var d = 0; d < 80; d++)
          for (var slot = 0; slot < 3; slot++)
            ICSEvent(
              id: 'c1-$d-$slot',
              title: d == 0 && slot == 0
                  ? 'Einstieg JavaFX Workshop'
                  : 'Basis Termin $d-$slot',
              location: d == 0 && slot == 0 ? 'Attrium' : null,
              notes: 'Leandra Spuhler\nBerufsbildnerin\nTel +41 58 101 12 23',
              startDate: ZurichTime.addZurichDays(today, d)
                  .add(Duration(hours: 9 + slot * 2)),
              endDate: ZurichTime.addZurichDays(today, d)
                  .add(Duration(hours: 10 + slot * 2)),
              isAllDay: false,
            ),
      ];
      final cal2Events = <ICSEvent>[
        for (var d = 0; d < 80; d++)
          for (var slot = 0; slot < 2; slot++)
            ICSEvent(
              id: 'c2-$d-$slot',
              title: d == 0 && slot == 0 ? 'Pause ZH' : 'MD Event $d-$slot',
              notes: 'Multi-line\nsignature\nspam',
              startDate: ZurichTime.addZurichDays(today, d)
                  .add(Duration(hours: 13 + slot)),
              endDate: ZurichTime.addZurichDays(today, d)
                  .add(Duration(hours: 14 + slot)),
              isAllDay: false,
            ),
      ];

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
        ),
      );
      addTearDown(store.dispose);
      store.updatePreferences((p) {
        p.surfaceStyle = AppSurfaceStyle.liquidGlass;
        p.smartWeekdayCalendarSplit = false;
      });

      await tester.runAsync(() async {
        await store.applyOutlookSelection(
          accountEmail: 'alex@bbcag.ch',
          calendars: [
            OutlookCalendarChoice(
              id: 'cal-1',
              name: 'Informatik Basislehrjahr Applikationsentwicklung (ZH)',
              isSelected: true,
            ),
            OutlookCalendarChoice(
              id: 'cal-2',
              name: 'Applikationsentwicklung Basisausbildung Zürich (MD)',
              isSelected: true,
            ),
          ],
          eventsByCalendarId: {
            'cal-1': cal1Events,
            'cal-2': cal2Events,
          },
        );
      });

      // Verify CalendarAggregator does not leak raw multi-line notes into subtitle
      final unifiedFirst = store.unifiedCalendarEvents
          .firstWhere((e) => e.title == 'Einstieg JavaFX Workshop');
      expect(
        unifiedFirst.subtitle,
        'Informatik Basislehrjahr Applikationsentwicklung (ZH)',
      );
      expect(unifiedFirst.subtitle, isNot(contains('Tel +41')));

      await tester.pumpWidget(
        MaterialApp(
          theme: BbcTheme.light(surfaceStyle: AppSurfaceStyle.liquidGlass),
          locale: const Locale('de', 'CH'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('de', 'CH'), Locale('de')],
          home: CalendarView(store: store),
        ),
      );
      await tester.pumpAndSettle();

      // Stundenplan dropdown, Mo/Di toggle, and timeline calendar dot legend are hidden;
      // Heute/Morgen quick buttons sit below Agenda/Woche/Monat directly above the timeline
      expect(find.text('Stundenplan · Montag & Dienstag'), findsNothing);
      expect(find.text('Mo/Di Stundenplan · Mi-Fr Kalender'), findsNothing);
      expect(find.text('App-Entw. (ZH)'), findsNothing);
      expect(
        find.text('App-Entw. Basisausbildung Zürich (MD)'),
        findsNothing,
      );
      final todayQuickBtn = find.byKey(const ValueKey('calendar_quick_today'));
      final tomorrowQuickBtn =
          find.byKey(const ValueKey('calendar_quick_tomorrow'));
      expect(todayQuickBtn, findsOneWidget);
      expect(tomorrowQuickBtn, findsOneWidget);
      expect(
        tester.getRect(todayQuickBtn).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byType(SegmentedButton<CalendarViewMode>)).bottom,
        ),
      );

      // Agenda shows ONLY today by default; BOTH calendars show together on hourly timeline
      expect(find.text('Einstieg JavaFX Workshop'), findsOneWidget);
      expect(find.text('Pause ZH'), findsOneWidget);
      expect(find.text('Basis Termin 1-0'), findsNothing);
      expect(find.textContaining('Weitere Tage'), findsNothing);
      expect(find.text('06:00'), findsAtLeastNWidgets(1));
      expect(find.text('18:00'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);

      // Tap Morgen button -> shows tomorrow's calendar schedule and hides today's
      await tester.tap(tomorrowQuickBtn);
      await tester.pumpAndSettle();
      expect(find.text('Basis Termin 1-0'), findsOneWidget);
      expect(find.text('Einstieg JavaFX Workshop'), findsNothing);
      expect(tester.takeException(), isNull);

      // Tap Heute button -> returns to today's schedule
      await tester.tap(todayQuickBtn);
      await tester.pumpAndSettle();
      expect(find.text('Einstieg JavaFX Workshop'), findsOneWidget);
      expect(find.text('Basis Termin 1-0'), findsNothing);
      expect(tester.takeException(), isNull);

      // Tap a timeline event to open the full detail bottom sheet
      await tester.tap(find.text('Einstieg JavaFX Workshop'));
      await tester.pumpAndSettle();
      expect(find.text('Attrium'), findsAtLeastNWidgets(1));
      await tester.tap(find.text('Fertig'));
      await tester.pumpAndSettle();

      // Switch to Woche after viewing Morgen -> must open on TODAY's day, not tomorrow
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(tomorrowQuickBtn);
      await tester.pumpAndSettle();
      expect(find.text('Basis Termin 1-0'), findsOneWidget);

      await tester.tap(find.text('Woche'));
      await tester.pumpAndSettle();
      expect(find.text('Einstieg JavaFX Workshop'), findsOneWidget);
      expect(find.text('06:00'), findsAtLeastNWidgets(1));
      expect(find.text('18:00'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);

      // Switch to Monat and verify NO GridView + hourly timeline + zero exceptions
      await tester.tap(find.text('Monat'));
      await tester.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);
      expect(find.text('Einstieg JavaFX Workshop'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Navigate Next month & Previous month rapidly
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Clock-Out Punch Merging & Rate-Limit Backoff', () {
    test('summarizeWorkingHours stops open counter when periodRecords has closed punch or durationSeconds > 0', () {
      final now = ZurichTime.wallClockToUtc(2026, 11, 26, 17, 30);
      final day = ZurichTime.wallClockToUtc(2026, 11, 26, 0, 0);

      final snapshotWithClosedPeriodOverride = ExtranetDashboardSnapshot(
        todayRecords: [
          TimesheetRecord(
            id: 'rec-open',
            date: day,
            interval: const TimesheetInterval(from: '12:17'),
            category: 'work',
          ),
        ],
        periodRecords: [
          TimesheetRecord(
            id: 'rec-open',
            date: day,
            interval: const TimesheetInterval(from: '12:17', to: '16:50'),
            category: 'work',
          ),
        ],
      );

      final mergedSummary = ExtranetService.summarizeWorkingHours(
        snapshotWithClosedPeriodOverride,
        now: now,
      );
      expect(mergedSummary.hasOpenIntervalToday, isFalse);
      expect(mergedSummary.todayMinutes, 273);

      final finalizedByDuration = TimesheetRecord(
        id: 'rec-dur',
        date: day,
        interval: const TimesheetInterval(from: '12:17'),
        durationSeconds: 180 * 60,
      );
      expect(finalizedByDuration.isOpenInterval, isFalse);
      expect(finalizedByDuration.durationMinutes(referenceNow: now), 180);
    });

    test('HttpClient backs off after HTTP 429 and DisplayPreferences normalizes all supported intervals', () async {
      var networkCalls = 0;
      final client = HttpClient(
        client: MockClient((request) async {
          networkCalls++;
          return http.Response('Too Many Requests', 429, headers: {'retry-after': '120'});
        }),
      );
      addTearDown(client.close);

      final url = Uri.parse('https://intranet.tam.ch/bmz/grades');
      await expectLater(
        () => client.getData(url),
        throwsA(isA<HttpError>().having((e) => e.kind, 'kind', HttpErrorKind.rateLimited)),
      );
      expect(networkCalls, 1);

      // Second call within backoff window is blocked locally without hitting network
      await expectLater(
        () => client.getData(url),
        throwsA(isA<HttpError>().having((e) => e.kind, 'kind', HttpErrorKind.rateLimited)),
      );
      expect(networkCalls, 1);

      for (final minutes in const [1, 5, 10, 30, 60]) {
        expect(DisplayPreferences.normalizeTamSyncInterval(minutes), minutes);
        final prefs = DisplayPreferences(tamBackgroundSyncIntervalMinutes: minutes);
        expect(
          BackgroundRefreshPolicy.effectiveTamInterval(prefs),
          Duration(minutes: minutes),
        );
      }
      expect(DisplayPreferences.normalizeTamSyncInterval(99), 30);
    });
  });

  group('SBB Commute Period Toggle & Tab/Button Visibility', () {
    test('CommutePreferences resolves effectiveActivePeriod and stations when one period is disabled', () {
      final morningOnly = CommutePreferences(
        mode: CommuteMode.sbbAPI,
        homeStation: 'Rotkreuz',
        workplaceStation: 'Zürich Altstetten',
        activePeriod: CommuteLegPeriod.evening,
        useMorningArrivalTime: true,
        morningArrivalTime: '07:39',
        useEveningDepartureTime: false,
        eveningDepartureTime: '17:05',
      );
      expect(morningOnly.hasBothPeriodsEnabled, isFalse);
      expect(morningOnly.hasAnyPeriodEnabled, isTrue);

      final noneEnabled = morningOnly.copyWith(useMorningArrivalTime: false);
      expect(noneEnabled.hasAnyPeriodEnabled, isFalse);
      expect(morningOnly.enabledPeriods, [CommuteLegPeriod.morning]);
      expect(morningOnly.effectiveActivePeriod, CommuteLegPeriod.morning);
      expect(morningOnly.activeFromStation, 'Rotkreuz');
      expect(morningOnly.activeToStation, 'Zürich Altstetten');
      expect(morningOnly.activeQueryTime, '07:39');
      expect(morningOnly.activeQueryIsArrival, isTrue);

      final eveningOnly = CommutePreferences(
        mode: CommuteMode.sbbAPI,
        homeStation: 'Rotkreuz',
        workplaceStation: 'Zürich Altstetten',
        activePeriod: CommuteLegPeriod.morning,
        useMorningArrivalTime: false,
        morningArrivalTime: '07:39',
        useEveningDepartureTime: true,
        eveningDepartureTime: '17:05',
      );
      expect(eveningOnly.hasBothPeriodsEnabled, isFalse);
      expect(eveningOnly.enabledPeriods, [CommuteLegPeriod.evening]);
      expect(eveningOnly.effectiveActivePeriod, CommuteLegPeriod.evening);
      expect(eveningOnly.activeFromStation, 'Zürich Altstetten');
      expect(eveningOnly.activeToStation, 'Rotkreuz');
      expect(eveningOnly.activeQueryTime, '17:05');
      expect(eveningOnly.activeQueryIsArrival, isFalse);

      // BackgroundRefreshPolicy skips evening window when useEveningDepartureTime is false
      final eveningTime = ZurichTime.wallClockToUtc(2026, 11, 26, 17, 0);
      expect(
        BackgroundRefreshPolicy.activeCommuteWindow(
          now: eveningTime,
          commute: morningOnly,
        ),
        isNull,
      );
    });

    testWidgets('DashboardView hides Abend tab and swap button when Abend is turned off', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          commute: CommutePreferences(
            mode: CommuteMode.sbbAPI,
            homeStation: 'Rotkreuz',
            workplaceStation: 'Zürich Altstetten',
            activePeriod: CommuteLegPeriod.morning,
            useMorningArrivalTime: true,
            morningArrivalTime: '07:39',
            useEveningDepartureTime: true,
            eveningDepartureTime: '17:05',
          ),
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(DashboardView(store: store)));
      await tester.pumpAndSettle();

      // Both enabled -> Morgen and Abend tabs + swap button exist
      expect(find.textContaining('Morgen'), findsOneWidget);
      expect(find.textContaining('Abend'), findsOneWidget);
      expect(
        find.widgetWithIcon(IconButton, Icons.swap_horiz_rounded),
        findsOneWidget,
      );

      // Turn off Abend (even if activePeriod was previously evening) -> Abend tab and swap button disappear
      store.updatePreferences((prefs) {
        prefs.commute.activePeriod = CommuteLegPeriod.evening;
        prefs.commute.useEveningDepartureTime = false;
      });
      await tester.pumpAndSettle();

      expect(find.textContaining('Abend'), findsNothing);
      expect(find.textContaining('Morgen'), findsNothing);
      expect(
        find.widgetWithIcon(IconButton, Icons.swap_horiz_rounded),
        findsNothing,
      );
      expect(find.text('Rotkreuz -> Zürich Altstetten'), findsOneWidget);
      expect(find.text('<= 07:39'), findsOneWidget);

      // Guarded store methods do not switch into disabled leg
      store.swapCommuteDirection();
      store.setCommutePeriod(CommuteLegPeriod.evening);
      await tester.pumpAndSettle();
      expect(find.text('Rotkreuz -> Zürich Altstetten'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Turn off Morgen and turn on Abend -> evening route only, no Morgen tab or swap button
      store.updatePreferences((prefs) {
        prefs.commute.useMorningArrivalTime = false;
        prefs.commute.useEveningDepartureTime = true;
      });
      await tester.pumpAndSettle();

      expect(find.textContaining('Morgen'), findsNothing);
      expect(find.textContaining('Abend'), findsNothing);
      expect(
        find.widgetWithIcon(IconButton, Icons.swap_horiz_rounded),
        findsNothing,
      );
      expect(find.text('Zürich Altstetten -> Rotkreuz'), findsOneWidget);
      expect(find.text('>= 17:05'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Turn off both Morgen and Abend -> shows clean empty state CTA inside Zug heute card
      store.updatePreferences((prefs) {
        prefs.commute.useMorningArrivalTime = false;
        prefs.commute.useEveningDepartureTime = false;
      });
      await tester.pumpAndSettle();

      expect(find.text('Keine Fahrzeit aktiviert'), findsOneWidget);
      expect(
        find.text('Aktiviere Morgen oder Abend, um SBB-Verbindungen anzuzeigen.'),
        findsOneWidget,
      );
      expect(find.text('Fahrzeiten anpassen'), findsOneWidget);
      expect(find.text('Rotkreuz -> Zürich Altstetten'), findsNothing);
      expect(find.text('Zürich Altstetten -> Rotkreuz'), findsNothing);
      expect(find.byIcon(Icons.wb_twilight_rounded), findsNothing);
      expect(find.byIcon(Icons.nights_stay_outlined), findsNothing);
      expect(
        find.widgetWithIcon(IconButton, Icons.swap_horiz_rounded),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Hardening & Neutral Dark Mode Regression Checks', () {
    test('BbcColors.dark uses neutral black/charcoal background tones without purple tint', () {
      for (final surfaceStyle in AppSurfaceStyle.values) {
        final dark = BbcColors.resolve(
          Brightness.dark,
          surfaceStyle: surfaceStyle,
        );
        for (final neutralColor in [
          dark.canvas,
          dark.surface,
          dark.surfaceSubtle,
          dark.ambientTop,
          dark.ambientBottom,
        ]) {
          final r = (neutralColor.r * 255).round();
          final g = (neutralColor.g * 255).round();
          final b = (neutralColor.b * 255).round();
          expect(r, g, reason: 'Neutral dark surface red == green');
          expect(g, b, reason: 'Neutral dark surface green == blue');
        }
      }
    });

    test('LocalCacheStore serializes concurrent saves to the same key cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('bbc_cache_race_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final cacheStore = LocalCacheStore(
        directory: tempDir,
        enablePlatformChannels: false,
      );

      await Future.wait([
        for (var i = 0; i < 12; i++)
          cacheStore.save<Map<String, dynamic>>(
            'concurrent_key',
            {'seq': i},
            (v) => v,
          ),
      ]);

      final loaded = await cacheStore.load<Map<String, dynamic>>(
        'concurrent_key',
        (raw) => Map<String, dynamic>.from(raw as Map),
      );
      expect(loaded, isNotNull);
      expect(loaded!.payload['seq'], 11);
    });

    test('HttpClient.getData keeps distinct Authorization requests separate', () async {
      final authHeaders = <String>[];
      final client = HttpClient(
        client: MockClient((request) async {
          final auth = request.headers['Authorization'] ?? '';
          authHeaders.add(auth);
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return http.Response(auth, 200);
        }),
      );
      addTearDown(client.close);

      final url = Uri.parse('https://extranet.bbcag.ch/api/person/v1/me');
      final results = await Future.wait([
        client.getData(url, headers: const {'Authorization': 'Bearer token-a'}),
        client.getData(url, headers: const {'Authorization': 'Bearer token-b'}),
      ]);

      expect(utf8.decode(results[0]), 'Bearer token-a');
      expect(utf8.decode(results[1]), 'Bearer token-b');
      expect(authHeaders.length, 2);
    });
  });

  group('Beta 2 Screens & Moodle Deep Link Handling', () {
    testWidgets('GradesView, WorkingHoursView, and CoursesListView logged-out empty states use German "<Service> verbinden" CTAs and Note erfassen on each Grades tab', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          showBMSTab: true,
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(GradesView(store: store)));
      await tester.pumpAndSettle();

      final filterField = tester.widget<TextField>(find.byType(TextField).first);
      expect(filterField.decoration?.hintText, 'Fächer suchen');

      // 1. Berufsschule tab (default)
      var emptyState = find.byType(EmptyStateView);
      expect(emptyState, findsOneWidget);
      expect(
        find.descendant(
          of: emptyState,
          matching: find.text('TAM Berufsschule verbinden'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Verbinden '), findsNothing);
      var manualGradeBtn = find.ancestor(
        of: find.text('Note erfassen'),
        matching: find.byType(OutlinedButton),
      );
      expect(manualGradeBtn, findsOneWidget);
      expect(
        tester.getRect(manualGradeBtn).top,
        greaterThanOrEqualTo(tester.getRect(emptyState).bottom),
      );

      // 2. Bbc Noten tab
      await tester.tap(find.text('Bbc Noten'));
      await tester.pumpAndSettle();
      emptyState = find.byType(EmptyStateView);
      expect(emptyState, findsOneWidget);
      expect(
        find.descendant(
          of: emptyState,
          matching: find.text('Extranet verbinden'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Verbinden '), findsNothing);
      manualGradeBtn = find.ancestor(
        of: find.text('Note erfassen'),
        matching: find.byType(OutlinedButton),
      );
      expect(manualGradeBtn, findsOneWidget);
      expect(
        tester.getRect(manualGradeBtn).top,
        greaterThanOrEqualTo(tester.getRect(emptyState).bottom),
      );

      // 3. BMS tab
      await tester.tap(find.text('BMS'));
      await tester.pumpAndSettle();
      emptyState = find.byType(EmptyStateView);
      expect(emptyState, findsOneWidget);
      expect(
        find.descendant(
          of: emptyState,
          matching: find.text('TAM BMS verbinden'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Verbinden '), findsNothing);
      manualGradeBtn = find.ancestor(
        of: find.text('Note erfassen'),
        matching: find.byType(OutlinedButton),
      );
      expect(manualGradeBtn, findsOneWidget);
      expect(
        tester.getRect(manualGradeBtn).top,
        greaterThanOrEqualTo(tester.getRect(emptyState).bottom),
      );

      // 4. WorkingHoursView logged-out empty state
      await tester.pumpWidget(_wrapWithApp(WorkingHoursView(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('Extranet verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);

      // 5. CoursesListView logged-out empty state
      await tester.pumpWidget(_wrapWithApp(CoursesListView(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('Moodle verbinden'), findsOneWidget);
      expect(find.textContaining('Verbinden '), findsNothing);

      expect(tester.takeException(), isNull);
    });

    testWidgets('DashboardView shows Übersicht anpassen button when logged out (both empty and content states)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(DashboardView(store: store)));
      await tester.pumpAndSettle();

      final customizeBtn = find.ancestor(
        of: find.text('Übersicht anpassen'),
        matching: find.byType(OutlinedButton),
      );
      expect(customizeBtn, findsOneWidget);

      // Even with weather enabled (hasAnyOverviewContent == true), logged-out state still shows Übersicht anpassen
      store.updatePreferences((p) {
        p.weather = WeatherPreferences(homePlace: BBCCampus.zurich.weatherPlace);
      });
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Übersicht anpassen'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.ancestor(
          of: find.text('Übersicht anpassen'),
          matching: find.byType(OutlinedButton),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    test('AppStore deep link handling routes bbcstudent://token=... callback URL cleanly', () async {
      TestWidgetsFlutterBinding.ensureInitialized();

      final tempDir = Directory.systemTemp.createTempSync('bbc_deeplink_test_');

      const deepLinkChannel = MethodChannel('ch.bbcag.student/deep_links');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(deepLinkChannel, (call) async {
        if (call.method == 'getInitialLink') {
          return null;
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(deepLinkChannel, null));

      final store = AppStore(
        container: AppContainer(
          enablePlatformChannels: true,
          cacheStore: LocalCacheStore(
            directory: tempDir,
            enablePlatformChannels: false,
          ),
          preferencesStore: InMemoryPreferencesStore(
            DisplayPreferences(hasCompletedOnboarding: true),
          ),
          tokenStore: InMemorySecureTokenStore(),
          httpClient: HttpClient(
            client: MockClient((request) async {
              final body = request.body;
              if (body.contains('core_webservice_get_site_info')) {
                return http.Response(
                  jsonEncode({
                    'userid': 77,
                    'username': 'alex.moodle',
                    'fullname': 'Alex Test',
                    'sitename': 'Bbc Moodle',
                  }),
                  200,
                );
              }
              return http.Response('[]', 200);
            }),
          ),
          deviceCalendarService: DeviceCalendarService(
            enablePlatformChannels: false,
          ),
          notificationManager: NotificationManager(
            enablePlatformChannels: false,
          ),
          appUpdateService: AppUpdateService(
            systemBridge: NativeSystemBridge(enablePlatformChannels: false),
            client: MockClient((_) async => http.Response('[]', 200)),
            enablePlatformChannels: false,
          ),
        ),
        enablePlatformChannels: true,
      );
      addTearDown(() async {
        store.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      await store.bootstrap();

      store.beginMoodleSSOSignIn();
      expect(store.isShowingMoodleSSOSheet, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final launch = store.activeMoodleLaunchRequest;
      expect(launch, isNotNull);

      final sig = PKCEPair.md5Hex('${MoodleAuthService.baseURL}${launch!.passport}');
      final payload = base64Url.encode(
        utf8.encode('$sig:::wstoken-beta2:::privtoken-beta2'),
      );
      final callbackUrl = 'bbcstudent://token=$payload';

      // Non-bbcstudent:// URL is ignored cleanly
      await messenger.handlePlatformMessage(
        deepLinkChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onLink', 'https://example.com/?token=ignored'),
        ),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(store.moodleConnection.isConnected, isFalse);
      expect(store.activeMoodleLaunchRequest, isNotNull);

      // Valid bbcstudent://token=... URL completes Moodle SSO and clears active launch state
      await messenger.handlePlatformMessage(
        deepLinkChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('onLink', callbackUrl),
        ),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(store.isShowingMoodleSSOSheet, isFalse);
      expect(store.activeMoodleLaunchRequest, isNull);
      expect(store.moodleConnection.isConnected, isTrue);

      final savedSession = await store.container.moodleAuthService.currentSession();
      expect(savedSession, isNotNull);
      expect(savedSession!.token, 'wstoken-beta2');
      expect(savedSession.privateToken, 'privtoken-beta2');
    });

    testWidgets('SettingsView hides delete saved logins button even when saved logins exist', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      await store.saveLocalLoginCredential(
        LoginServiceKind.tamBms,
        username: 'student.bms',
        password: 'secret',
      );

      await tester.pumpWidget(_wrapWithApp(SettingsView(store: store)));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Gespeicherte Logins'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Gespeicherte Logins'), findsOneWidget);
      expect(find.text('TAM BMS'), findsOneWidget);
      expect(find.text('Alle gespeicherten Logins löschen'), findsNothing);
      expect(find.text('Delete All Saved Logins'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CalendarView centers highlighted day cell content in Month and Week views when day has no events', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(CalendarView(store: store)));
      await tester.pumpAndSettle();

      final todayZurich = ZurichTime.toZurich(DateTime.now().toUtc());
      final todayLabel = todayZurich.day.toString();

      Finder selectedDayBoxFinder() {
        return find.byWidgetPredicate((widget) {
          if (widget is! Container) return false;
          final dec = widget.decoration;
          if (dec is! BoxDecoration) return false;
          return dec.color != null &&
              dec.color != Colors.transparent &&
              dec.borderRadius == BorderRadius.circular(10);
        });
      }

      // Month view check
      await tester.tap(find.text('Monat'));
      await tester.pumpAndSettle();

      final monthBox = selectedDayBoxFinder().first;
      final monthBoxRect = tester.getRect(monthBox);
      final monthTextRect = tester.getRect(
        find.descendant(of: monthBox, matching: find.text(todayLabel)),
      );
      expect(
        (monthTextRect.center.dy - monthBoxRect.center.dy).abs(),
        lessThanOrEqualTo(1.0),
      );

      // Week view check
      await tester.tap(find.text('Woche'));
      await tester.pumpAndSettle();

      final weekBox = selectedDayBoxFinder().first;
      final weekBoxRect = tester.getRect(weekBox);
      final weekTexts = find.descendant(of: weekBox, matching: find.byType(Text));
      expect(weekTexts, findsNWidgets(2));
      final topRect = tester.getRect(weekTexts.at(0));
      final dayRect = tester.getRect(weekTexts.at(1));
      final contentMidY = (topRect.top + dayRect.bottom) / 2.0;
      expect(
        (contentMidY - weekBoxRect.center.dy).abs(),
        lessThanOrEqualTo(1.0),
      );
      expect(tester.takeException(), isNull);
    });

    test('AppUpdateService compares versions, parses GitHub/manifest releases, and verifies APK SHA-256 before install', () async {
      expect(
        AppUpdateService.isNewerVersion(
          candidateVersion: '1.0.0-beta.9',
          currentVersion: '1.0.0-beta.8',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerVersion(
          candidateVersion: '1.0.0',
          currentVersion: '1.0.0-beta.8',
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerVersion(
          candidateVersion: 'v1.0.0-beta.8',
          candidateBuildNumber: 9,
          currentVersion: '1.0.0-beta.8',
          currentBuildNumber: 8,
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isNewerVersion(
          candidateVersion: '1.0.0-beta.8',
          currentVersion: '1.0.0-beta.8',
          currentBuildNumber: 8,
        ),
        isFalse,
      );

      final fakeApkBytes = utf8.encode('fake-apk-binary-payload');
      final fakeSha256 = sha256.convert(fakeApkBytes).toString();

      final ghClient = MockClient((request) async {
        if (request.url.path == '/repos/etwa/etwa-time/releases') {
          return http.Response(
            jsonEncode([
              {
                'tag_name': 'v1.0.0-beta.10',
                'draft': true,
                'prerelease': true,
                'assets': [
                  {
                    'name': 'etwa-time-draft.apk',
                    'browser_download_url': 'https://example.com/draft.apk',
                  },
                ],
              },
              {
                'tag_name': 'v1.0.0-beta.9',
                'draft': false,
                'prerelease': true,
                'html_url': 'https://github.com/etwa/etwa-time/releases/tag/v1.0.0-beta.9',
                'body': 'Beta 9\nSHA-256: $fakeSha256',
                'assets': [
                  {
                    'name': 'etwa-time-1.0.0-beta.9.apk',
                    'size': fakeApkBytes.length,
                    'browser_download_url': 'https://example.com/etwa-time-1.0.0-beta.9.apk',
                  },
                ],
              },
            ]),
            200,
          );
        }
        if (request.url.path == '/latest.json') {
          return http.Response(
            jsonEncode({
              'version': '1.0.0-beta.9',
              'buildNumber': 9,
              'apkUrl': './downloads/etwa-time-latest.apk',
              'sha256': fakeSha256,
              'sizeBytes': fakeApkBytes.length,
            }),
            200,
          );
        }
        if (request.url.path.endsWith('.apk')) {
          return http.Response.bytes(fakeApkBytes, 200);
        }
        return http.Response('Not Found', 404);
      });

      final installedPaths = <String>[];
      final fakeBridge = _FakeInstallBridge(installedPaths);
      final service = AppUpdateService(
        systemBridge: fakeBridge,
        client: ghClient,
        enablePlatformChannels: false,
      );
      addTearDown(service.dispose);

      final ghRelease = await service.checkForUpdate(
        githubRepo: 'etwa/etwa-time',
        currentVersion: '1.0.0-beta.8',
        currentBuildNumber: 8,
      );
      expect(ghRelease, isNotNull);
      expect(ghRelease!.version, '1.0.0-beta.9');
      expect(ghRelease.sha256, fakeSha256);

      final manifestRelease = await service.checkForUpdate(
        manifestUrl: 'https://downloads.etwa.example/latest.json',
        currentVersion: '1.0.0-beta.8',
        currentBuildNumber: 8,
      );
      expect(manifestRelease, isNotNull);
      expect(
        manifestRelease!.apkUrl.toString(),
        'https://downloads.etwa.example/downloads/etwa-time-latest.apk',
      );

      final tempDir = Directory.systemTemp.createTempSync('etwa_update_test_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final outcome = await service.downloadAndInstall(
        ghRelease,
        downloadDir: tempDir,
      );
      expect(outcome, ApkInstallOutcome.launched);
      expect(installedPaths, hasLength(1));
      expect(File(installedPaths.single).existsSync(), isTrue);

      final badRelease = AppUpdateRelease(
        version: '1.0.0-beta.9',
        apkUrl: ghRelease.apkUrl,
        sha256: '0' * 64,
      );
      await expectLater(
        () => service.downloadAndInstall(badRelease, downloadDir: tempDir),
        throwsStateError,
      );
    });

    testWidgets('DashboardView Overview update banner opens UpdateChangelogSheet via Mehr anzeigen', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final updateClient = MockClient((request) async {
        if (request.url.path == '/repos/Curvynes/etwa-time/releases') {
          return http.Response(
            jsonEncode([
              {
                'tag_name': 'v9.9.9',
                'draft': false,
                'prerelease': false,
                'html_url': 'https://github.com/Curvynes/etwa-time/releases/tag/v9.9.9',
                'body': '''**Etwa Time** `9.9.9+99` (Android APK)

### Changelog
- Native Home Screen Widgets (W1 bis W6)
- Lock Screen Live-Karte und Ringe (L1 bis L4)

- **SHA-256:** `${'a' * 64}`
- **Install:** Download APK''',
                'assets': [
                  {
                    'name': 'etwa-time-9.9.9.apk',
                    'size': 64000000,
                    'browser_download_url': 'https://example.com/etwa-time-9.9.9.apk',
                  },
                ],
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final updateService = AppUpdateService(
        systemBridge: NativeSystemBridge(enablePlatformChannels: false),
        client: updateClient,
        enablePlatformChannels: false,
      );
      addTearDown(updateService.dispose);

      final store = AppStore(
        container: AppContainer(
          enablePlatformChannels: false,
          cacheStore: LocalCacheStore(
            directory: Directory.systemTemp.createTempSync('bbc_changelog_test_'),
            enablePlatformChannels: false,
          ),
          preferencesStore: InMemoryPreferencesStore(
            DisplayPreferences(
              hasCompletedOnboarding: true,
              language: AppLanguage.german,
            ),
          ),
          tokenStore: InMemorySecureTokenStore(),
          appUpdateService: updateService,
        ),
      );
      addTearDown(store.dispose);

      await store.checkForAppUpdate(manual: true);
      expect(store.availableAppUpdate, isNotNull);
      expect(
        store.availableAppUpdate!.changelogLines,
        containsAll([
          'Native Home Screen Widgets (W1 bis W6)',
          'Lock Screen Live-Karte und Ringe (L1 bis L4)',
        ]),
      );

      await tester.pumpWidget(_wrapWithApp(DashboardView(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('Update verfügbar: v9.9.9'), findsOneWidget);
      expect(find.text('Mehr anzeigen'), findsOneWidget);

      await tester.tap(find.text('Mehr anzeigen'));
      await tester.pumpAndSettle();

      final sheet = find.byType(UpdateChangelogSheet);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Änderungen')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Native Home Screen Widgets (W1 bis W6)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Lock Screen Live-Karte und Ringe (L1 bis L4)'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    test('WidgetSnapshotBuilder, tab deep links & NotificationPreferences.showLockScreenLiveCard serialize cleanly', () {
      final prefs = DisplayPreferences(
        language: AppLanguage.german,
        appearance: AppearancePreference.dark,
        notifications: NotificationPreferences(
          isEnabled: true,
          showLockScreenLiveCard: true,
        ),
        commute: CommutePreferences(
          homeStation: 'Zürich HB',
          workplaceStation: 'Brugg AG',
        ),
      );
      final roundTrip = DisplayPreferences.fromJson(prefs.toJson());
      expect(roundTrip.notifications.showLockScreenLiveCard, isTrue);

      final nowUtc = DateTime.utc(2026, 11, 27, 6, 24);
      final events = [
        UnifiedCalendarEvent(
          id: 'ev1',
          title: 'M241 Betriebssysteme',
          location: 'Zi 204',
          startDate: DateTime.utc(2026, 11, 27, 7, 15),
          endDate: DateTime.utc(2026, 11, 27, 8, 45),
          isAllDay: false,
          source: DataSourceKind.tamIntranet,
          category: CalendarEventCategory.lesson,
        ),
      ];
      final sbb = [
        SBBConnection(
          from: const SBBCheckpoint(
            station: SBBStation(name: 'Zürich HB'),
            departureTimestamp: 1795761360,
            platform: '16',
            cancelled: true,
          ),
          to: const SBBCheckpoint(
            station: SBBStation(name: 'Brugg AG'),
            arrivalTimestamp: 1795762920,
          ),
          products: const ['IR 36'],
          cancelled: true,
        ),
      ];
      final work = const WorkingHoursSummary(
        todayMinutes: 342,
        hasOpenIntervalToday: true,
        weekMinutes: 1400,
        monthMinutes: 5600,
        currentMonthFlextimeSeconds: 15300,
      );
      final grades = [
        ExtranetGrade(
          id: 'g1',
          moduleName: 'M320',
          grade: 5.5,
          weight: 1.0,
        ),
      ];

      final snap = WidgetSnapshotBuilder.build(
        preferences: prefs,
        calendarEvents: events,
        sbbConnections: sbb,
        workingHours: work,
        grades: grades,
        now: nowUtc,
      );

      expect(snap['theme'], 'dark');
      expect((snap['nextEvent'] as Map)['title'], 'M241 Betriebssysteme');
      expect((snap['commute'] as Map)['hasData'], isTrue);
      expect(((snap['commute'] as Map)['row1'] as Map)['isCancelled'], isTrue);
      expect((snap['workHours'] as Map)['todayFormatted'], '05:42');
      expect((snap['grades'] as Map)['average'], '5.50');
      expect((snap['lockScreen'] as Map)['liveCardEnabled'], isTrue);
      expect((snap['lockScreen'] as Map)['inlineText'].toString(), contains('AUSFALL'));

      final emptySnap = WidgetSnapshotBuilder.build(
        preferences: DisplayPreferences(),
        calendarEvents: const [],
        sbbConnections: const [],
        now: nowUtc,
      );
      expect((emptySnap['commute'] as Map)['hasData'], isFalse);
      expect((emptySnap['workHours'] as Map)['hasData'], isFalse);
      expect((emptySnap['grades'] as Map)['hasData'], isFalse);

      final store = _createTestStore(preferences: prefs);
      addTearDown(store.dispose);
      expect(store.handleAppDeepLink('bbcstudent://tab/calendar'), isTrue);
      expect(store.selectedTab, AppTab.calendar);
      expect(store.handleAppDeepLink('bbcstudent://tab/hours'), isTrue);
      expect(store.selectedTab, AppTab.hours);
      expect(store.handleAppDeepLink('bbcstudent://tab/grades'), isTrue);
      expect(store.selectedTab, AppTab.grades);
    });

    testWidgets('TamToExtranetMatcher classifies unambiguous vs manual grades and TamExtranetSyncSheet enforces risk checkbox', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final tamReady = ExtranetGrade(
        id: 'tam-1',
        moduleName: 'M241 Betriebssysteme',
        institutionName: 'Berufsschule · TBZ',
        grade: 5.5,
        weight: 1.0,
      );
      final tamNoWeight = ExtranetGrade(
        id: 'tam-2',
        moduleName: 'M320 OOP',
        institutionName: 'Berufsschule · TBZ',
        grade: 5.0,
        weight: null,
      );
      final tamUnclearCat = ExtranetGrade(
        id: 'tam-3',
        moduleName: 'Biologie',
        institutionName: 'BMS · BMZ',
        grade: 4.5,
        weight: 0.5,
      );
      final tamAlreadySynced = ExtranetGrade(
        id: 'tam-4',
        moduleName: 'M114',
        institutionName: 'Berufsschule · TBZ',
        grade: 5.0,
        weight: 1.0,
      );

      final extranetGrades = [
        ExtranetGrade(
          id: 'ex-1',
          moduleID: '241',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 241: Betriebssysteme',
          institutionName: 'Berufsschule',
          grade: 4.5,
          weight: 1.0,
        ),
        ExtranetGrade(
          id: 'ex-2',
          moduleID: '320',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 320: OOP',
          institutionName: 'Berufsschule',
          grade: 4.0,
          weight: 1.0,
        ),
        ExtranetGrade(
          id: 'ex-3',
          moduleID: '114',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 114',
          institutionName: 'Berufsschule',
          grade: 5.0,
          weight: 1.0,
        ),
      ];
      const books = [
        ExtranetGradeBook(id: 'gb-voc', name: 'Berufsschule'),
      ];

      final plan = TamToExtranetMatcher.analyze(
        tamGrades: [tamReady, tamNoWeight, tamUnclearCat, tamAlreadySynced],
        extranetGrades: extranetGrades,
        gradeBooks: books,
      );
      expect(plan.alreadySyncedCount, 1);
      expect(plan.ready.map((c) => c.tamGrade.id), ['tam-1']);
      expect(plan.needsManual, hasLength(2));
      expect(
        plan.needsManual.first.uncertainties,
        contains(TamSyncUncertainty.missingWeight),
      );
      expect(
        plan.needsManual.last.uncertainties,
        contains(TamSyncUncertainty.unclearCategory),
      );

      final cache = LocalCacheStore(
        directory: Directory.systemTemp.createTempSync('bbc_tam_sync_ui_'),
        enablePlatformChannels: false,
      );
      final store = _createTestStore(cacheStore: cache);
      addTearDown(store.dispose);
      await tester.runAsync(() async {
        await cache.saveExtranetSnapshot(
          ExtranetDashboardSnapshot(grades: extranetGrades, gradeBooks: books),
        );
        await cache.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          [tamReady, tamNoWeight, tamUnclearCat],
          (l) => l.map((e) => e.toJson()).toList(),
        );
        await store.bootstrap();
      });

      await tester.pumpWidget(_wrapWithApp(TamExtranetSyncSheet(store: store)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Auf eigene Gefahr'), findsOneWidget);
      expect(find.text('1 Noten per WebView eintragen'), findsOneWidget);
      final submitBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '1 Noten per WebView eintragen'),
      );
      expect(submitBtn.onPressed, isNull);

      await tester.tap(find.text('Ich trage die Noten auf eigene Gefahr ein'));
      await tester.pumpAndSettle();

      final enabledBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '1 Noten per WebView eintragen'),
      );
      expect(enabledBtn.onPressed, isNotNull);
      expect(find.text('Gewichtung fehlt'), findsOneWidget);
      expect(find.text('Kategorie / Modul unklar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('OnboardingView Step 4 requires install-updates permission and keeps Finish unhighlighted before notifications', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore(
        preferences: DisplayPreferences(hasCompletedOnboarding: false),
      );
      addTearDown(store.dispose);

      // Required install permission missing -> disabled Finish OutlinedButton + hint
      await tester.pumpWidget(
        _wrapWithApp(
          OnboardingView(store: store, overrideCanInstallPackages: false),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('Weiter'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Updates zulassen'), findsOneWidget);
      expect(find.text('Erforderlich'), findsOneWidget);
      expect(find.byType(BbcGradientButton), findsNothing);
      final blockedFinish = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Einrichtung abschliessen'),
      );
      expect(blockedFinish.onPressed, isNull);

      // Install permission granted, notifications NOT yet enabled -> enabled non-glowing OutlinedButton
      await tester.pumpWidget(
        _wrapWithApp(
          OnboardingView(store: store, overrideCanInstallPackages: true),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BbcGradientButton), findsNothing);
      final readyNonGlowFinish = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Einrichtung abschliessen'),
      );
      expect(readyNonGlowFinish.onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Overview unconfigured train shows Keine Züge CTA and tapping upcoming event opens Calendar on that day', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final futureExamDate = ZurichTime.addZurichDays(
        ZurichTime.startOfDayUtc(DateTime.now().toUtc()),
        3,
      ).add(const Duration(hours: 10));

      final store = _createTestStore(
        preferences: DisplayPreferences(
          hasCompletedOnboarding: true,
          userDisplayName: 'Alex',
          commute: CommutePreferences(
            homeStation: '',
            workplaceStation: '',
          ),
          manualExams: [
            ManualExamEntry(
              id: 'm1',
              title: 'Mathe Prüfung Linear',
              subject: 'Mathematik',
              date: futureExamDate,
              location: 'Raum 302',
            ),
          ],
        ),
      );
      addTearDown(store.dispose);

      await tester.pumpWidget(_wrapWithApp(RootTabView(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('Keine Züge'), findsOneWidget);
      expect(find.text('Zugzeiten bearbeiten'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Mathe Prüfung Linear'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mathe Prüfung Linear').first);
      await tester.pumpAndSettle();

      expect(store.selectedTab, AppTab.calendar);
      // Event detail sheet displays the exam date & location on Calendar tab
      expect(find.text('Raum 302'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
    });

    test('TamToExtranetMatcher detects canonical TAM vs Extranet duplicates 1-to-1 and handles duplicate values', () {
      const books = [
        ExtranetGradeBook(id: 'gb-bms', name: 'BMS'),
        ExtranetGradeBook(id: 'gb-voc', name: 'Berufsschule'),
      ];
      final extranetGrades = [
        ExtranetGrade(
          id: 'ex-de-1',
          moduleID: '101',
          gradeBookID: 'gb-bms',
          moduleName: 'Deutsch',
          institutionName: 'BMS',
          grade: 5.5,
          weight: 1.0,
          comment: 'Vortrag',
        ),
        ExtranetGrade(
          id: 'ex-ma-1',
          moduleID: '102',
          gradeBookID: 'gb-bms',
          moduleName: 'Mathematik',
          institutionName: 'BMS',
          grade: 5.5,
          weight: 1.0,
          comment: 'Probe 1',
        ),
        ExtranetGrade(
          id: 'ex-162',
          moduleID: '162',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 162: Daten analysieren',
          institutionName: 'Berufsschule',
          grade: 5.0,
          weight: 1.0,
        ),
      ];

      final tamDeSynced = ExtranetGrade(
        id: 'tam-de',
        moduleName: 'Deutsch (DE24a)',
        institutionName: 'BMS · BMZ',
        grade: 5.5,
        weight: 1.0,
        comment: 'Vortrag',
      );
      final tamMaSynced = ExtranetGrade(
        id: 'tam-ma-1',
        moduleName: 'MA',
        institutionName: 'BMS · BMZ',
        grade: 5.5,
        weight: 1.0,
        comment: 'Probe 1',
      );
      final tamMaNew = ExtranetGrade(
        id: 'tam-ma-2',
        moduleName: 'MA',
        institutionName: 'BMS · BMZ',
        grade: 5.5,
        weight: 1.0,
        comment: 'Probe 2',
      );
      final tam162Synced = ExtranetGrade(
        id: 'tam-162',
        moduleName: 'M162 - Daten',
        institutionName: 'Berufsschule · TBZ',
        grade: 5.0,
        weight: 1.0,
      );

      final plan = TamToExtranetMatcher.analyze(
        tamGrades: [tamDeSynced, tamMaSynced, tamMaNew, tam162Synced],
        extranetGrades: extranetGrades,
        gradeBooks: books,
      );

      expect(plan.alreadySyncedCount, 3);
      expect(
        plan.alreadySynced.map((m) => m.tamGrade.id).toSet(),
        {'tam-de', 'tam-ma-1', 'tam-162'},
      );
      expect(plan.ready.map((c) => c.tamGrade.id), ['tam-ma-2']);
      expect(plan.needsManual, isEmpty);
    });

    testWidgets('AppStore.submitTamGradesToExtranet verifies live Extranet grades and skips existing entries without duplicate POSTs', (tester) async {
      await tester.runAsync(() async {
        final postedPayloads = <Map<String, dynamic>>[];
        final tokenStore = InMemorySecureTokenStore();
        await tokenStore.saveJson(
          'extranet.oauth.token',
          ExtranetToken(
            accessToken:
                'header.${base64UrlEncode(utf8.encode('{"extra_person":"4298"}'))}.sig',
            refreshToken: 'ref',
            tokenType: 'Bearer',
            scope: 'openid',
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
          ),
          (t) => t.toJson(),
        );

        final mockClient = MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'POST' && path.endsWith('/api/gradebook/v1/grade')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            postedPayloads.add(body);
            return http.Response(
              jsonEncode({
                'pid': 999,
                'personId': 4298,
                'moduleId': body['moduleId'],
                'gradeBookId': body['gradeBookId'],
                'grade': body['grade'],
                'weight': body['weight'],
                'comment': body['comment'],
              }),
              201,
            );
          }
          if (path.endsWith('/api/gradebook/v1/gradebook')) {
            return http.Response(
              jsonEncode([
                {'pid': 10, 'name': 'BMS'},
              ]),
              200,
            );
          }
          if (path.endsWith('/api/gradebook/v1/grade')) {
            return http.Response(
              jsonEncode([
                {
                  'pid': 501,
                  'personId': 4298,
                  'moduleId': 101,
                  'gradeBookId': 10,
                  'grade': 5.5,
                  'weight': 60,
                  'comment': 'Probe 1',
                },
              ]),
              200,
            );
          }
          if (path.endsWith('/api/gradebook/v1/module')) {
            return http.Response(
              jsonEncode([
                {'pid': 101, 'name': 'Deutsch'},
              ]),
              200,
            );
          }
          if (path.contains('/api/person/v1/person/')) {
            return http.Response('{"pid":4298,"forename":"Alex","surname":"Test"}', 200);
          }
          return http.Response('[]', 200);
        });

        final cache = LocalCacheStore(
          directory: Directory.systemTemp.createTempSync('bbc_tam_live_check_'),
          enablePlatformChannels: false,
        );
        final tamExistingOnServer = ExtranetGrade(
          id: 'tam-dup',
          moduleName: 'Deutsch (DE24a)',
          institutionName: 'BMS',
          grade: 5.5,
          weight: 1.0,
          comment: 'Probe 1',
        );
        final tamTrulyMissing = ExtranetGrade(
          id: 'tam-new',
          moduleName: 'Deutsch (DE24a)',
          institutionName: 'BMS',
          grade: 5.0,
          weight: 1.0,
          comment: 'Probe 2',
        );
        // Cached snapshot was stale (had only an unrelated Deutsch 4.5), so live check is what catches tam-dup!
        await cache.saveExtranetSnapshot(
          ExtranetDashboardSnapshot(
            grades: [
              ExtranetGrade(
                id: 'ex-stale',
                moduleID: '101',
                gradeBookID: '10',
                moduleName: 'Deutsch',
                institutionName: 'BMS',
                grade: 4.5,
                weight: 1.0,
              ),
            ],
            gradeBooks: const [ExtranetGradeBook(id: '10', name: 'BMS')],
          ),
        );
        await cache.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          [tamExistingOnServer, tamTrulyMissing],
          (l) => l.map((e) => e.toJson()).toList(),
        );

        final store = AppStore(
          container: AppContainer(
            enablePlatformChannels: false,
            cacheStore: cache,
            preferencesStore: InMemoryPreferencesStore(
              DisplayPreferences(hasCompletedOnboarding: true),
            ),
            tokenStore: tokenStore,
            httpClient: HttpClient(client: mockClient),
          ),
          enablePlatformChannels: false,
        );
        addTearDown(store.dispose);
        await store.bootstrap();

        final initialPlan = store.analyzeTamToExtranetGrades();
        expect(initialPlan.ready, hasLength(2));

        final results = await store.submitTamGradesToExtranet(initialPlan.ready);
        expect(results, hasLength(2));
        expect(results[0].alreadyExists, isTrue);
        expect(results[0].success, isFalse);
        expect(results[1].success, isTrue);
        expect(results[1].alreadyExists, isFalse);

        // Server must receive ONLY the missing grade (5.0), NEVER the duplicate 5.5!
        expect(postedPayloads, hasLength(1));
        expect(postedPayloads.single['grade'], 5.0);
        expect(postedPayloads.single['comment'], 'Probe 2');
      });
    });

    testWidgets('TamExtranetSyncSheet displays Bereits im Extranet section for already synced grades', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cache = LocalCacheStore(
        directory: Directory.systemTemp.createTempSync('bbc_tam_synced_ui_'),
        enablePlatformChannels: false,
      );
      final store = _createTestStore(cacheStore: cache);
      addTearDown(store.dispose);

      await tester.runAsync(() async {
        await cache.saveExtranetSnapshot(
          ExtranetDashboardSnapshot(
            grades: [
              ExtranetGrade(
                id: 'ex-1',
                moduleID: '101',
                gradeBookID: 'gb-bms',
                moduleName: 'Deutsch',
                institutionName: 'BMS',
                grade: 5.5,
                weight: 1.0,
                comment: 'Vortrag',
              ),
            ],
            gradeBooks: const [ExtranetGradeBook(id: 'gb-bms', name: 'BMS')],
          ),
        );
        await cache.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          [
            ExtranetGrade(
              id: 'tam-1',
              moduleName: 'Deutsch (DE24a)',
              institutionName: 'BMS',
              grade: 5.5,
              weight: 1.0,
              comment: 'Vortrag',
            ),
          ],
          (l) => l.map((e) => e.toJson()).toList(),
        );
        await store.bootstrap();
      });

      await tester.pumpWidget(_wrapWithApp(TamExtranetSyncSheet(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('1 bereits synchron'), findsOneWidget);
      expect(find.text('Bereits im Extranet (1)'), findsOneWidget);
      expect(find.text('Deutsch (DE24a)'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Two separate LocalCacheStore instances on same directory survive concurrent saveExtranetSnapshot and remove without PathNotFoundException', () async {
      final sharedDir = Directory.systemTemp.createTempSync('bbc_cross_isolate_race_');
      addTearDown(() {
        if (sharedDir.existsSync()) {
          sharedDir.deleteSync(recursive: true);
        }
      });

      final storeA = LocalCacheStore(
        directory: sharedDir,
        enablePlatformChannels: false,
      );
      final storeB = LocalCacheStore(
        directory: sharedDir,
        enablePlatformChannels: false,
      );

      final futures = <Future<void>>[];
      for (var i = 0; i < 24; i++) {
        final target = i.isEven ? storeA : storeB;
        futures.add(
          target.saveExtranetSnapshot(
            ExtranetDashboardSnapshot(
              profile: ExtranetPersonProfile(
                id: '1',
                forename: 'Alex',
                surname: 'Run$i',
              ),
            ),
          ),
        );
        if (i % 5 == 4) {
          futures.add((i.isOdd ? storeA : storeB).remove(AppCacheKey.extranetSnapshot));
        }
      }

      await Future.wait(futures);

      final finalSnapshot = ExtranetDashboardSnapshot(
        profile: ExtranetPersonProfile(id: '1', forename: 'Alex', surname: 'Final'),
      );
      await storeA.saveExtranetSnapshot(finalSnapshot);
      final loaded = await storeB.loadExtranetSnapshot();
      expect(loaded, isNotNull);
      expect(loaded!.payload.profile?.surname, 'Final');
    });

    testWidgets('TamAutoTransferDisclaimerPage gates enabling TAM -> Extranet auto-transfer in SettingsView', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _createTestStore();
      addTearDown(store.dispose);

      expect(store.preferences.enableTamToExtranetAutoTransfer, isFalse);

      await tester.pumpWidget(_wrapWithApp(SettingsView(store: store)));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('TAM -> Extranet Auto-Übertragung'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('TAM -> Extranet Auto-Übertragung'));
      await tester.pumpAndSettle();

      // Disclaimer page opens with explicit developer disclaimer
      expect(find.text('Haftungsausschluss: Auto-Übertragung'), findsOneWidget);
      expect(find.textContaining('billigt'), findsAtLeastNWidgets(1));
      expect(find.textContaining('kaputtgeht'), findsAtLeastNWidgets(1));

      // Enable button must stay disabled until checkbox is checked
      final disabledBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Auf eigene Gefahr aktivieren'),
      );
      expect(disabledBtn.onPressed, isNull);

      // Canceling keeps preference false
      await tester.tap(find.widgetWithText(OutlinedButton, 'Abbrechen'));
      await tester.pumpAndSettle();
      expect(store.preferences.enableTamToExtranetAutoTransfer, isFalse);

      // Re-open, acknowledge checkbox, and enable
      await tester.tap(find.text('TAM -> Extranet Auto-Übertragung'));
      await tester.pumpAndSettle();

      final ackFinder = find.textContaining('Ich verstehe, dass der Entwickler nichts billigt');
      await tester.ensureVisible(ackFinder);
      await tester.pumpAndSettle();
      await tester.tap(ackFinder);
      await tester.pumpAndSettle();

      final enabledBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Auf eigene Gefahr aktivieren'),
      );
      expect(enabledBtn.onPressed, isNotNull);

      await tester.tap(find.widgetWithText(FilledButton, 'Auf eigene Gefahr aktivieren'));
      await tester.pumpAndSettle();

      expect(store.preferences.enableTamToExtranetAutoTransfer, isTrue);
      expect(tester.takeException(), isNull);
    });

    test('TamToExtranetMatcher applies manual overrides and lists availableTargets sorted alphabetically', () {
      const books = [
        ExtranetGradeBook(id: 'gb-voc', name: 'Berufsschule'),
        ExtranetGradeBook(id: 'gb-bms', name: 'BMS'),
      ];
      final extranetGrades = [
        ExtranetGrade(
          id: 'ex-m241',
          moduleID: '241',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 241: Betriebssysteme',
          institutionName: 'Berufsschule',
          grade: 4.5,
          weight: 1.0,
        ),
        ExtranetGrade(
          id: 'ex-bio',
          moduleID: '900',
          gradeBookID: 'gb-bms',
          moduleName: 'Chemie',
          institutionName: 'BMS',
          grade: 5.0,
          weight: 1.0,
        ),
      ];
      final tamUncertain = ExtranetGrade(
        id: 'tam-u1',
        moduleName: 'Naturwissenschaften',
        institutionName: 'BMS · BMZ',
        grade: 5.25,
        weight: null,
        comment: 'Probe',
      );

      final beforeFix = TamToExtranetMatcher.analyze(
        tamGrades: [tamUncertain],
        extranetGrades: extranetGrades,
        gradeBooks: books,
      );
      expect(beforeFix.availableTargets.map((t) => t.moduleName).toList(), [
        'Chemie',
        'Modul 241: Betriebssysteme',
      ]);
      expect(beforeFix.ready, isEmpty);
      expect(beforeFix.needsManual, hasLength(1));

      final chemieTarget = beforeFix.availableTargets.first;
      final afterFix = TamToExtranetMatcher.analyze(
        tamGrades: [tamUncertain],
        extranetGrades: extranetGrades,
        gradeBooks: books,
        manualOverrides: {
          'tam-u1': TamGradeManualOverride(
            target: chemieTarget,
            weightDisplay: '0.5',
            grade: 5.5,
            comment: 'Chemie Probe 1',
          ),
        },
      );

      expect(afterFix.needsManual, isEmpty);
      expect(afterFix.ready, hasLength(1));
      expect(afterFix.ready.single.target?.moduleId, '900');
      expect(afterFix.ready.single.resolvedWeight, 0.5);
      expect(afterFix.ready.single.tamGrade.grade, 5.5);
      expect(afterFix.ready.single.tamGrade.comment, 'Chemie Probe 1');
    });

    testWidgets('TamExtranetSyncSheet Fix editor fixes uncertain exam in-app and promotes it to Ready', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final tamNoWeight = ExtranetGrade(
        id: 'tam-fix-1',
        moduleName: 'M241 Betriebssysteme',
        institutionName: 'Berufsschule · TBZ',
        grade: 5.25,
        weight: null,
        comment: 'LB1',
      );
      final extranetGrades = [
        ExtranetGrade(
          id: 'ex-241',
          moduleID: '241',
          gradeBookID: 'gb-voc',
          moduleName: 'Modul 241: Betriebssysteme',
          institutionName: 'Berufsschule',
          grade: 4.5,
          weight: 1.0,
        ),
      ];
      const books = [
        ExtranetGradeBook(id: 'gb-voc', name: 'Berufsschule'),
      ];

      final cache = LocalCacheStore(
        directory: Directory.systemTemp.createTempSync('bbc_tam_fix_ui_'),
        enablePlatformChannels: false,
      );
      final store = _createTestStore(cacheStore: cache);
      addTearDown(store.dispose);
      await tester.runAsync(() async {
        await cache.saveExtranetSnapshot(
          ExtranetDashboardSnapshot(grades: extranetGrades, gradeBooks: books),
        );
        await cache.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          [tamNoWeight],
          (l) => l.map((e) => e.toJson()).toList(),
        );
        await store.bootstrap();
      });

      await tester.pumpWidget(_wrapWithApp(TamExtranetSyncSheet(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('Gewichtung fehlt'), findsOneWidget);
      expect(find.text('Korrigieren'), findsOneWidget);

      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();

      expect(find.text('Prüfung zuordnen'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, '0.5'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Übernehmen'));
      await tester.pumpAndSettle();

      // Fixed item should promote into Ready with updated WebView transfer button count
      expect(find.text('Gewichtung fehlt'), findsNothing);
      expect(find.text('1 Noten per WebView eintragen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('ExtranetWebViewAutomation builds normalized payloads and parses JS fill results cleanly', () {
      final candidate = TamSyncCandidate(
        tamGrade: ExtranetGrade(
          id: 'tam-web-1',
          moduleName: 'M162 - Daten',
          grade: 5.5,
          weight: 0.5,
          semester: 'S2',
          comment: 'Prüfung SQL',
          createdAt: DateTime.utc(2026, 11, 20, 12, 0),
        ),
        subjectName: 'M162 - Daten',
        target: const ExtranetModuleTarget(
          moduleId: '162',
          moduleName: 'Modul 162: Daten analysieren',
          moduleNumber: '162',
          gradeBookId: 'gb-voc',
          gradeBookName: 'Berufsschule',
        ),
        resolvedWeight: 0.5,
        uncertainties: const [],
      );

      final payload = ExtranetWebViewAutomation.buildPayload(
        candidate,
        autoSubmit: true,
      );
      expect(payload['moduleNumber'], '162');
      expect(payload['grade'], '5.5');
      expect(payload['weightDisplay'], '0.5');
      expect(payload['dateIso'], '2026-11-20');
      expect(payload['dateSwiss'], '20.11.2026');
      expect(payload['autoSubmit'], isTrue);

      final submitted = ExtranetWebFillResult.fromJsResult({
        'status': 'submitted',
        'filledFields': ['grade', 'weight', 'comment'],
      });
      expect(submitted.status, ExtranetWebFillStatus.submitted);
      expect(submitted.filledFields, ['grade', 'weight', 'comment']);

      final manualSave = ExtranetWebFillResult.fromJsResult({
        'status': 'filledNeedsSave',
        'filledFields': ['grade'],
      });
      expect(manualSave.status, ExtranetWebFillStatus.filledNeedsSave);

      final login = ExtranetWebFillResult.fromJsResult({'status': 'needsLogin'});
      expect(login.status, ExtranetWebFillStatus.needsLogin);

      expect(
        ExtranetWebViewAutomation.parsePageState({'state': 'gradeBookReady'}),
        ExtranetWebPageState.gradeBookReady,
      );
      expect(
        ExtranetWebViewAutomation.parsePageState({'state': 'needsLogin'}),
        ExtranetWebPageState.needsLogin,
      );

      final iframeProbe = ExtranetWebPageProbe.fromJsResult({
        'state': 'legacyIframe',
        'url': 'https://extranet.bbcag.ch/gradebook/show/my',
        'iframeUrl': 'https://legacy.extranet.bbcag.ch/gradebook/show/my',
      });
      expect(iframeProbe.state, ExtranetWebPageState.legacyIframe);
      expect(
        iframeProbe.iframeUrl,
        'https://legacy.extranet.bbcag.ch/gradebook/show/my',
      );

      final navRes = ExtranetWebFillResult.fromJsResult({
        'status': 'navigateTo',
        'nextUrl': 'https://legacy.extranet.bbcag.ch/gradebook/grade/add/162',
      });
      expect(navRes.status, ExtranetWebFillStatus.navigateTo);
      expect(
        navRes.nextUrl,
        'https://legacy.extranet.bbcag.ch/gradebook/grade/add/162',
      );
    });

    testWidgets('AppStore.setTamSyncManualOverride persists module, weight, grade, comment, date, and semester across TamExtranetSyncSheet rebuilds', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final tamUncertain = ExtranetGrade(
        id: 'tam-persist-1',
        moduleName: 'Unbekanntes Fach',
        institutionName: 'BMS · BMZ',
        grade: 5.0,
        weight: null,
        comment: 'Alte Probe',
      );
      final extranetGrades = [
        ExtranetGrade(
          id: 'ex-math',
          moduleID: '555',
          gradeBookID: 'gb-bms',
          moduleName: 'Mathematik',
          institutionName: 'BMS',
          grade: 4.5,
          weight: 1.0,
        ),
      ];
      const books = [ExtranetGradeBook(id: 'gb-bms', name: 'BMS')];

      final cache = LocalCacheStore(
        directory: Directory.systemTemp.createTempSync('bbc_tam_override_persist_'),
        enablePlatformChannels: false,
      );
      final store = _createTestStore(cacheStore: cache);
      addTearDown(store.dispose);

      await tester.runAsync(() async {
        await cache.saveExtranetSnapshot(
          ExtranetDashboardSnapshot(grades: extranetGrades, gradeBooks: books),
        );
        await cache.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          [tamUncertain],
          (l) => l.map((e) => e.toJson()).toList(),
        );
        await store.bootstrap();
      });

      final initialPlan = store.analyzeTamToExtranetGrades();
      expect(initialPlan.ready, isEmpty);
      expect(initialPlan.needsManual, hasLength(1));

      final mathTarget = initialPlan.availableTargets.single;
      store.setTamSyncManualOverride(
        'tam-persist-1',
        TamGradeManualOverride(
          target: mathTarget,
          weight: 0.5,
          weightDisplay: '0.5',
          grade: 5.75,
          comment: 'Lineare Gleichungen',
          createdAt: ZurichTime.wallClockToUtc(2026, 11, 25, 12, 0),
          semester: '3',
        ),
      );

      // Rebuild TamExtranetSyncSheet fresh from store and confirm override persisted cleanly
      await tester.pumpWidget(_wrapWithApp(TamExtranetSyncSheet(store: store)));
      await tester.pumpAndSettle();

      expect(find.text('1 Noten per WebView eintragen'), findsOneWidget);
      expect(find.text('5.75'), findsOneWidget);
      expect(find.textContaining('Mathematik'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeInstallBridge extends NativeSystemBridge {
  _FakeInstallBridge(this.installedPaths) : super(enablePlatformChannels: false);

  final List<String> installedPaths;

  @override
  Future<String> installApk(String path) async {
    installedPaths.add(path);
    return 'launched';
  }
}
