import 'dart:convert';

import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:bbc_student/ui/features/calendar/calendar_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUpAll(() {
    ZurichTime.ensureInitialized();
  });

  group('Dual TAM BMS + Berufsschule isolation', () {
    test('separates bmz/tbz grades with the same subject name and scopes same-slug lessons', () {
      final grades = [
        ExtranetGrade(
          id: 'tam-bmz-math',
          personID: 'tam-bmz',
          moduleID: 'math',
          gradeBookID: 'tam-bmz',
          grade: 5.0,
          weight: 1.0,
          moduleName: 'Mathematik',
          institutionName: 'BMS · BMZ',
        ),
        ExtranetGrade(
          id: 'tam-tbz-math',
          personID: 'tam-tbz',
          moduleID: 'math',
          gradeBookID: 'tam-tbz',
          grade: 3.0,
          weight: 1.0,
          moduleName: 'Mathematik',
          institutionName: 'Berufsschule · TBZ',
        ),
      ];

      final bms = BMSPromotionEvaluator.evaluate(
        grades: grades,
        roundSubjectsToHalfGrade: false,
      );
      final voc = BerufsschuleGradeEvaluator.evaluate(grades: grades);
      expect(bms.subjects.single.grades.map((g) => g.id), ['tam-bmz-math']);
      expect(voc.subjects.single.grades.map((g) => g.id), ['tam-tbz-math']);

      final date = DateTime.utc(2026, 11, 23, 7, 0);
      final rawEvent = ICSEvent(
        id: '1',
        title: 'Mathematik',
        startDate: date,
        endDate: date.add(const Duration(minutes: 45)),
        isAllDay: false,
      );
      final bmsScoped = TAMIntranetService.scopedEvents([rawEvent], slug: 'tbz', vocational: false);
      final vocScoped = TAMIntranetService.scopedEvents([rawEvent], slug: 'tbz', vocational: true);
      expect(bmsScoped.single.id, 'tam-bms-tbz-1');
      expect(vocScoped.single.id, 'tam-vocational-tbz-1');
      expect(bmsScoped.single.id, isNot(vocScoped.single.id));

      final legacyTamPrefs = TAMPreferences.fromJson(const {
        'schoolSlug': 'bmz',
        'isConnected': true,
      });
      expect(legacyTamPrefs.schoolSlug, 'bmz');
      expect(legacyTamPrefs.vocationalSchoolSlug, 'tbz');
      expect(legacyTamPrefs.vocationalIsConnected, isFalse);
    });
  });

  group('TAM subject normalization, strict parseSwissGrade, Kendo filtering & multi-day IDs', () {
    test('canonicalSubject normalizes aliases and strips trailing course codes', () {
      expect(TAMIntranetService.canonicalSubject('MA'), 'Mathematik');
      expect(TAMIntranetService.canonicalSubject('Mathematik (BIN26a)'), 'Mathematik');
      expect(TAMIntranetService.canonicalSubject('FR'), 'Französisch');
      expect(TAMIntranetService.canonicalSubject('Franzoesisch (FR2)'), 'Französisch');
      expect(TAMIntranetService.canonicalSubject('Naturwissenschaften (Chemie)'), 'Chemie');
      expect(TAMIntranetService.canonicalSubject('GP'), 'Geschichte und Politik');
      expect(TAMIntranetService.canonicalSubject('WR'), 'Wirtschaft und Recht');
      expect(TAMIntranetService.canonicalSubject('DE'), 'Deutsch');
      expect(TAMIntranetService.canonicalSubject('EN'), 'Englisch');
    });

    test('parseSwissGrade strictly accepts 1.0..6.0 and rejects bogus strings', () {
      expect(TAMIntranetService.parseSwissGrade(5.5), 5.5);
      expect(TAMIntranetService.parseSwissGrade('5,25'), 5.25);
      expect(TAMIntranetService.parseSwissGrade('4 *'), 4.0);
      expect(TAMIntranetService.parseSwissGrade('1.0'), 1.0);
      expect(TAMIntranetService.parseSwissGrade('6.0'), 6.0);

      expect(TAMIntranetService.parseSwissGrade('Prüfung 4'), isNull);
      expect(TAMIntranetService.parseSwissGrade(0.9), isNull);
      expect(TAMIntranetService.parseSwissGrade(6.1), isNull);
      expect(TAMIntranetService.parseSwissGrade(''), isNull);
    });

    test('filters Kendo summary rows and preserves multi-day lessons sharing the same lesson ID', () {
      final rawGrades = jsonEncode([
        {'id': '1', 'subject': 'MA', 'title': 'Algebra', 'grade': '5,5', 'weight': '50%', 'date': '2026-11-23'},
        {'id': '2', 'subject': 'Mathematik', 'title': 'Algebra', 'grade': '5,5', 'weight': '50%', 'date': '2026-11-23'},
        {'subject': 'Notenübersicht', 'grade': 5.0},
        {'subject': 'Durchschnitt', 'grade': 5.1},
        {'subject': 'Total', 'grade': 5.2},
        {'subject': 'Deutsch', 'grade': 'Prüfung 4'},
      ]);

      final bmsGrades = TAMIntranetService.parseExtractedGradesJSON(rawGrades, schoolSlug: 'bmz');
      expect(bmsGrades.length, 1);
      expect(bmsGrades.single.moduleName, 'Mathematik');
      expect(bmsGrades.single.weight, closeTo(0.5, 1e-6));
      expect(bmsGrades.single.institutionName, 'BMS · BMZ');

      final vocGrades = TAMIntranetService.parseExtractedGradesJSON(rawGrades, schoolSlug: 'tbz');
      expect(vocGrades.single.institutionName, 'Berufsschule · TBZ');

      // Extractor JS must filter Kendo master-detail summary rows
      expect(TAMPageExtractor.javaScript, contains('.k-master-row'));
      expect(TAMPageExtractor.javaScript, contains('durchschnitt|schnitt|average|total'));

      // Multi-day timetable entries with the same lesson ID get distinct timestamped IDs
      final ttJson = jsonEncode([
        {'id': 'math', 'subject': 'Mathematik', 'date': '2026-11-23', 'startTime': '08:15'},
        {'id': 'math', 'subject': 'Mathematik', 'date': '2026-11-24', 'startTime': '08:15'},
      ]);
      final events = TAMIntranetService.parseAjaxTimetableResponse(ttJson, schoolSlug: 'bmz');
      expect(events.length, 2);
      expect(events.map((e) => e.id).toSet().length, 2);
      expect(events[0].id, startsWith('tam-bmz-math-'));
      expect(events[1].id, startsWith('tam-bmz-math-'));
    });
  });

  group('ICSParser RRULE + CANCELLED & CalendarAggregator', () {
    test('expands weekly RRULE respecting EXDATE and detects CANCELLED statuses and keywords', () {
      const ics = '''BEGIN:VCALENDAR\r
VERSION:2.0\r
BEGIN:VEVENT\r
UID:lesson-1\r
SUMMARY:Modul 187\\, Praxis\r
LOCATION:Bern Room 204\r
DTSTART;TZID=Europe/Zurich:20261123T081500\r
DTEND;TZID=Europe/Zurich:20261123T114500\r
RRULE:FREQ=WEEKLY;COUNT=3\r
EXDATE;TZID=Europe/Zurich:20261130T081500\r
END:VEVENT\r
BEGIN:VEVENT\r
UID:cancel-status-1\r
SUMMARY:Mathematik BMS\r
STATUS:CANCELLED\r
DTSTART;TZID=Europe/Zurich:20261123T133000\r
DTEND;TZID=Europe/Zurich:20261123T150000\r
END:VEVENT\r
BEGIN:VEVENT\r
UID:cancel-kw-1\r
SUMMARY:Deutsch - Fällt aus\r
DTSTART;TZID=Europe/Zurich:20261124T100000\r
DTEND;TZID=Europe/Zurich:20261124T113000\r
END:VEVENT\r
END:VCALENDAR\r
''';
      final start = ZurichTime.wallClockToUtc(2026, 11, 20);
      final end = ZurichTime.wallClockToUtc(2026, 12, 20);
      final events = ICSParser.parseEvents(ics, windowStart: start, windowEnd: end);

      // 3 weekly occurrences minus 1 EXDATE = 2 + 2 single events = 4
      expect(events.length, 4);
      final lessons = events.where((e) => e.id.startsWith('lesson-1_')).toList();
      expect(lessons.length, 2);
      expect(lessons.first.title, 'Modul 187, Praxis');
      expect(lessons.first.location, 'Bern Room 204');
      expect(events.firstWhere((e) => e.id == 'cancel-status-1').isCancelled, isTrue);
      expect(events.firstWhere((e) => e.id == 'cancel-kw-1').isCancelled, isTrue);
    });

    test('suppresses Extranet school-day placeholders when timetable lessons exist and deduplicates lessons', () {
      final monLessonStart = ZurichTime.wallClockToUtc(2026, 11, 23, 8, 15);
      final monLessonEnd = ZurichTime.wallClockToUtc(2026, 11, 23, 9, 45);
      final tueLessonStart = ZurichTime.wallClockToUtc(2026, 11, 24, 8, 15);
      final tueLessonEnd = ZurichTime.wallClockToUtc(2026, 11, 24, 9, 45);

      final tamEvents = [
        ICSEvent(
          id: 'tam-1',
          title: 'Mathematik',
          location: '101',
          startDate: monLessonStart,
          endDate: monLessonEnd,
          isAllDay: false,
        ),
        // Duplicate with different ID on same day/time/location
        ICSEvent(
          id: 'tam-1-dup',
          title: 'Mathematik',
          location: '101',
          startDate: monLessonStart,
          endDate: monLessonEnd,
          isAllDay: false,
        ),
        // Next day kept
        ICSEvent(
          id: 'tam-next',
          title: 'Mathematik',
          location: '101',
          startDate: tueLessonStart,
          endDate: tueLessonEnd,
          isAllDay: false,
        ),
      ];

      final extranet = ExtranetDashboardSnapshot(
        profile: const ExtranetPersonProfile(
          id: '4298',
          bbcLocation: 'Zürich',
          schoolDay: ExtranetSchoolDay(technicalName: 'MON_TUE'),
        ),
      );

      final unified = CalendarAggregator.buildUnifiedEvents(
        extranet: extranet,
        tamEvents: tamEvents,
        includeExtranetSchoolDays: true,
        now: monLessonStart,
      );

      final lessons = unified.where((e) => e.category == CalendarEventCategory.lesson).toList();
      expect(lessons.length, 2);

      // No schoolDay placeholder should exist on 2026-11-23 or 2026-11-24 because TAM lessons exist
      final schoolDaysOnLessonDays = unified.where((e) =>
          e.category == CalendarEventCategory.schoolDay &&
          (ZurichTime.isSameZurichDay(e.startDate, monLessonStart) ||
              ZurichTime.isSameZurichDay(e.startDate, tueLessonStart)));
      expect(schoolDaysOnLessonDays, isEmpty);

      // Next Monday (2026-11-30) has no lessons, so Extranet schoolDay placeholder IS emitted
      final nextMon = ZurichTime.wallClockToUtc(2026, 11, 30, 8, 0);
      expect(
        unified.any((e) =>
            e.category == CalendarEventCategory.schoolDay &&
            ZurichTime.isSameZurichDay(e.startDate, nextMon)),
        isTrue,
      );
    });
  });

  group('QuarterlyTimetable & SchoolQuarterCalendar', () {
    test('groups Mon/Tue across New Year and uses 3-month default quarters', () {
      UnifiedCalendarEvent lesson(String id, String iso, {String title = 'Mathematik', bool cancelled = false}) {
        final start = FlexibleDateParser.parse(iso)!;
        return UnifiedCalendarEvent(
          id: id,
          title: title,
          location: '101',
          startDate: start,
          endDate: start.add(const Duration(minutes: 45)),
          isAllDay: false,
          source: DataSourceKind.tamIntranet,
          category: CalendarEventCategory.lesson,
          isCancelled: cancelled,
        );
      }

      final events = [
        lesson('m1', '2026-11-23T08:00:00+01:00'),
        lesson('t1', '2026-11-24T08:00:00+01:00', title: 'M431'),
        lesson('m2', '2027-01-04T08:00:00+01:00'),
        lesson('t2', '2027-01-05T08:00:00+01:00', title: 'M431'),
        lesson('new', '2027-02-22T08:00:00+01:00', title: 'Physik'),
        lesson('cancelled', '2026-11-30T08:00:00+01:00', cancelled: true),
      ];
      final starts = [
        FlexibleDateParser.parse('2026-10-19T00:00:00+01:00')!,
        FlexibleDateParser.parse('2027-02-22T00:00:00+01:00')!,
        FlexibleDateParser.parse('2027-05-10T00:00:00+01:00')!,
      ];

      final quarters = QuarterlyTimetable.build(events, quarterStarts: starts);
      expect(quarters.length, 2);
      expect(quarters[0].days.map((d) => d.weekday), [2, 3]);
      expect(quarters[0].days.map((d) => d.lessons.length), [1, 1]);
      expect(quarters[1].days.single.lessons.single.title, 'Physik');
      expect(QuarterlyTimetable.isRegularSchoolLesson(events.last), isFalse);

      final dec = FlexibleDateParser.parse('2026-12-28T08:00:00+01:00')!;
      final jan = FlexibleDateParser.parse('2027-01-04T08:00:00+01:00')!;
      final before = SchoolQuarterCalendar.interval(
        containing: dec,
        starts: SchoolQuarterCalendar.defaultStarts,
      )!;
      final after = SchoolQuarterCalendar.interval(
        containing: jan,
        starts: SchoolQuarterCalendar.defaultStarts,
      )!;
      expect(before.start, isNot(after.start));
      expect(before.end, after.start);
    });
  });

  group('Extranet Working Hours: pagination, interval credits, today merge, completions & flextime', () {
    test('paginates /records across multiple pages and deduplicates overlapping IDs', () async {
      final requestedPages = <String>[];
      final mockClient = MockClient((request) async {
        final page = request.url.queryParameters['page'] ?? '1';
        requestedPages.add(page);
        if (page == '1') {
          return http.Response(
            jsonEncode([
              {'id': 'r1', 'date': '2026-11-02', 'type': 'days', 'amount': 1},
              {'id': 'r2', 'date': '2026-11-03', 'type': 'hours', 'amount': 4},
            ]),
            200,
          );
        }
        if (page == '2') {
          return http.Response(
            jsonEncode([
              {'id': 'r2', 'date': '2026-11-03', 'type': 'hours', 'amount': 4},
              {'id': 'r3', 'date': '2026-11-04', 'type': 'minutes', 'amount': 90},
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });

      final tokenStore = InMemorySecureTokenStore();
      await tokenStore.saveJson(
        'extranet.oauth.token',
        ExtranetToken(
          accessToken: 'header.${PKCEPair.base64URLEncode(utf8.encode('{"extra_person":"4298"}'))}.sig',
          refreshToken: 'ref',
          tokenType: 'Bearer',
          scope: 'openid',
          expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
        ),
        (t) => t.toJson(),
      );
      final httpClient = HttpClient(client: mockClient);
      final authService = ExtranetAuthService(httpClient: httpClient, tokenStore: tokenStore);
      final apiClient = ExtranetAPIClient(httpClient: httpClient, authService: authService);
      final service = ExtranetService(apiClient: apiClient, authService: authService);

      final records = await service.fetchCurrentMonthAndWeekRecords(
        '4298',
        now: ZurichTime.wallClockToUtc(2026, 11, 10, 12),
      );
      expect(requestedPages, ['1', '2', '3']);
      expect(records.map((r) => r.id), ['r1', 'r2', 'r3']);
    });

    test('computes day/hour/minute credits, merges today periodRecords, filters future completions & computes current-month flextime', () {
      final now = ZurichTime.wallClockToUtc(2026, 11, 3, 12, 0); // Tuesday (2nd weekday of Nov 2026)

      // Credit interval modes
      const dayRec = TimesheetRecord(
        id: 'd1',
        interval: TimesheetInterval(type: 'days', amount: 1.0),
      );
      const hourRec = TimesheetRecord(
        id: 'h1',
        interval: TimesheetInterval(type: 'hours', amount: 2.5),
      );
      const minRec = TimesheetRecord(
        id: 'm1',
        interval: TimesheetInterval(type: 'minutes', amount: 45),
      );
      expect(dayRec.durationMinutes(dailyTargetMinutes: 492), 492);
      expect(hourRec.durationMinutes(dailyTargetMinutes: 492), 150);
      expect(minRec.durationMinutes(dailyTargetMinutes: 492), 45);

      // Merge todayRecords + today's periodRecords without double-counting duplicate ID
      final todayPunch = TimesheetRecord(
        id: 'today-1',
        date: ZurichTime.wallClockToUtc(2026, 11, 3, 8, 0),
        interval: const TimesheetInterval(from: '08:00', to: '10:00'),
      );
      final todaySchoolCredit = TimesheetRecord(
        id: 'school-today',
        date: ZurichTime.wallClockToUtc(2026, 11, 3, 0, 0),
        interval: const TimesheetInterval(type: 'days', amount: 1.0),
      );
      final yesterdayRecord = TimesheetRecord(
        id: 'mon-1',
        date: ZurichTime.wallClockToUtc(2026, 11, 2, 8, 0),
        interval: const TimesheetInterval(from: '08:00', to: '16:12'),
      );

      final octCompletion = MonthlyCompletion(
        id: 'comp-oct',
        affectingDate: ZurichTime.wallClockToUtc(2026, 10, 1),
        state: MonthlyCompletionState.released,
        accounts: const [
          TimesheetAccount(type: TimesheetAccountType.worktime, computedSeconds: 3600), // +1h
        ],
      );
      final novCompletion = MonthlyCompletion(
        id: 'comp-nov',
        affectingDate: ZurichTime.wallClockToUtc(2026, 11, 1),
        state: MonthlyCompletionState.open,
      );
      final decFutureCompletion = MonthlyCompletion(
        id: 'comp-dec',
        affectingDate: ZurichTime.wallClockToUtc(2026, 12, 1),
        state: MonthlyCompletionState.open,
      );

      final visible = ExtranetService.visibleMonthlyCompletions(
        [decFutureCompletion, octCompletion, novCompletion],
        now: now,
      );
      expect(visible.map((c) => c.id), ['comp-nov', 'comp-oct']);

      final snapshot = ExtranetDashboardSnapshot(
        todayRecords: [todayPunch],
        periodRecords: [todayPunch, todaySchoolCredit, yesterdayRecord],
        monthlyCompletions: [decFutureCompletion, octCompletion, novCompletion],
        calculationBases: [
          CalculationBase(
            id: 'cb1',
            timebaseInMinutes: 492,
            validFrom: ZurichTime.wallClockToUtc(2026, 1, 1),
          ),
        ],
      );

      final summary = ExtranetService.summarizeWorkingHours(snapshot, now: now);
      // Today = 120 (punch) + 492 (school credit from periodRecords) = 612 min
      expect(summary.todayMinutes, 612);
      // Yesterday = 492 min -> Week & Month = 492 + 612 = 1104 min
      expect(summary.weekMinutes, 1104);
      expect(summary.monthMinutes, 1104);
      // Target for Mon Nov 2 + Tue Nov 3 = 2 * 492 = 984 min
      // Opening balance = 3600s; delta = (1104 - 984) * 60 = +7200s -> 10800s
      expect(summary.currentMonthFlextimeSeconds, closeTo(10800.0, 1e-6));
      expect(summary.flextimeSeconds, closeTo(10800.0, 1e-6));
    });
  });
}
