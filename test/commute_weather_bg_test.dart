import 'dart:convert';
import 'dart:typed_data';

import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUpAll(() {
    ZurichTime.ensureInitialized();
  });

  group('PKCE S256 & MD5 + MoodleAuthService.parseSSOCallback', () {
    test('matches RFC 7636 Appendix B S256 vector and computes MD5 hex', () {
      const verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
      const expectedChallenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
      expect(PKCEPair.sha256Base64URL(verifier), expectedChallenge);

      final generated = PKCEPair.generate();
      expect(generated.method, 'S256');
      expect(generated.codeVerifier, isNotEmpty);
      expect(generated.codeChallenge, PKCEPair.sha256Base64URL(generated.codeVerifier));
      expect(PKCEPair.md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
    });

    test('parses valid Moodle SSO callback and rejects tampered signature or malformed URI', () {
      const passport = '123456789';
      const site = 'https://moodle.bbcag.ch';
      final sig = PKCEPair.md5Hex('$site$passport');
      final payload = '$sig:::ws-token-abc:::priv-xyz';
      final encoded = base64UrlEncode(utf8.encode(payload)).replaceAll('=', '');
      final callback = 'bbcstudent://token=$encoded';

      final parsed = MoodleAuthService.parseSSOCallback(
        callback,
        expectedPassport: passport,
        siteURL: site,
      );
      expect(parsed.token, 'ws-token-abc');
      expect(parsed.privateToken, 'priv-xyz');

      // Also accepts site + '/' + passport signature
      final sigSlash = PKCEPair.md5Hex('$site/$passport');
      final encodedSlash = base64UrlEncode(utf8.encode('$sigSlash:::ws-only')).replaceAll('=', '');
      final parsedSlash = MoodleAuthService.parseSSOCallbackUrl(
        'bbcstudent://token=$encodedSlash',
        expectedPassport: passport,
        siteURL: site,
      );
      expect(parsedSlash.token, 'ws-only');
      expect(parsedSlash.privateToken, isNull);

      expect(
        () => MoodleAuthService.parseSSOCallback(
          callback,
          expectedPassport: '999999999',
          siteURL: site,
        ),
        throwsA(isA<MoodleAuthError>().having((e) => e.kind, 'kind', MoodleAuthErrorKind.signatureMismatch)),
      );

      expect(
        () => MoodleAuthService.parseSSOCallback(
          Uri.parse('bbcstudent://empty'),
          expectedPassport: passport,
        ),
        throwsA(isA<MoodleAuthError>().having((e) => e.kind, 'kind', MoodleAuthErrorKind.invalidCallbackURL)),
      );
    });
  });

  group('SBBConnection internal run-number stripping & filtering', () {
    test('strips internal run numbers like RE 004511 -> RE 11 and S 018512 -> S12', () {
      final reConn = SBBConnection(
        from: const SBBCheckpoint(station: SBBStation(name: 'Bern')),
        to: const SBBCheckpoint(station: SBBStation(name: 'Biel/Bienne')),
        products: const ['RE 11'],
        sections: const [
          SBBSection(
            journey: SBBJourney(name: 'RE 004511', category: 'RE', number: '004511'),
            departure: SBBCheckpoint(station: SBBStation(name: 'Bern')),
            arrival: SBBCheckpoint(station: SBBStation(name: 'Biel/Bienne')),
          ),
        ],
      );
      expect(reConn.primaryProduct, 'RE 11');

      final sConn = SBBConnection(
        from: const SBBCheckpoint(station: SBBStation(name: 'Zürich HB')),
        to: const SBBCheckpoint(station: SBBStation(name: 'Stettbach')),
        products: const ['S12'],
        sections: const [
          SBBSection(
            journey: SBBJourney(name: '018512', category: 'S', number: '018512'),
            departure: SBBCheckpoint(station: SBBStation(name: 'Zürich HB')),
            arrival: SBBCheckpoint(station: SBBStation(name: 'Stettbach')),
          ),
        ],
      );
      expect(sConn.primaryProduct, 'S12');

      // Direct journey without fallback strips internal run number cleanly
      const internalOnly = SBBJourney(name: '004511', category: 'RE', number: '004511');
      expect(internalOnly.displayLine, 'RE');

      const ic8 = SBBJourney(name: 'IC 8', category: 'IC', number: '8');
      expect(ic8.displayLine, 'IC 8');
    });

    test('Zurich target date rollover & arrivingBy / departingFrom sorting', () {
      final before = ZurichTime.wallClockToUtc(2026, 11, 23, 7, 0);
      final withinGrace = ZurichTime.wallClockToUtc(2026, 11, 23, 7, 54);
      final pastGrace = ZurichTime.wallClockToUtc(2026, 11, 23, 7, 55);
      expect(SBBTransportService.targetZurichDateString(targetHHmm: '07:39', now: before), '2026-11-23');
      expect(SBBTransportService.targetZurichDateString(targetHHmm: '07:39', now: withinGrace), '2026-11-23');
      expect(SBBTransportService.targetZurichDateString(targetHHmm: '07:39', now: pastGrace), '2026-11-24');

      SBBConnection mk(String prod, int depH, int depM, int arrH, int arrM) {
        final dep = ZurichTime.wallClockToUtc(2026, 11, 23, depH, depM);
        final arr = ZurichTime.wallClockToUtc(2026, 11, 23, arrH, arrM);
        return SBBConnection(
          from: SBBCheckpoint(
            station: const SBBStation(name: 'Bern'),
            departureTimestamp: dep.millisecondsSinceEpoch ~/ 1000,
          ),
          to: SBBCheckpoint(
            station: const SBBStation(name: 'Zürich'),
            arrivalTimestamp: arr.millisecondsSinceEpoch ~/ 1000,
          ),
          products: [prod],
        );
      }

      final arriving = SBBTransportService.filterArrivingBy(
        [mk('0715', 6, 45, 7, 15), mk('0741', 7, 10, 7, 41), mk('0739', 7, 8, 7, 39)],
        targetHHmm: '07:39',
      );
      expect(arriving.map((c) => c.primaryProduct), ['0739', '0715']);

      final departing = SBBTransportService.filterDepartingFrom(
        [mk('1704', 17, 4, 17, 30), mk('1721', 17, 21, 17, 48), mk('1705', 17, 5, 17, 32)],
        targetHHmm: '17:05',
      );
      expect(departing.map((c) => c.primaryProduct), ['1705', '1721']);
    });
  });

  group('MeteoSwiss & Open-Meteo decoding & routing', () {
    test('decodes MeteoSwiss plzDetail and falls back to Open-Meteo meteoswiss_icon_seamless', () async {
      expect(WeatherConditionMapper.wmoCodeFromMeteoSwissIcon(1), 0);
      expect(WeatherConditionMapper.wmoCodeFromMeteoSwissIcon(101), 0);
      expect(WeatherConditionMapper.wmoCodeFromMeteoSwissIcon(17), 61);
      expect(WeatherConditionMapper.wmoCodeFromMeteoSwissIcon(124), 95);

      const plzJson = '''
      {
        "currentWeather": {"time": 1795436400000, "icon": 5, "iconV2": 17, "temperature": 4.2},
        "forecast": [{"dayDate": "2026-11-23", "temperatureMin": 1.0, "temperatureMax": 6.5, "precipitation": 0.0, "iconDayV2": 17}]
      }
      ''';
      final decoded = WeatherService.decodeMeteoSwissPLZDetail(
        Uint8List.fromList(utf8.encode(plzJson)),
        place: BBCCampus.zurich.weatherPlace,
      );
      expect(decoded.temperatureC, closeTo(4.2, 0.01));
      expect(decoded.weatherCode, 61);
      expect(decoded.lowC, closeTo(1.0, 0.01));
      expect(decoded.highC, closeTo(6.5, 0.01));
      expect(decoded.precipitationProbability, 0);
      expect(decoded.sourceLabel, 'MeteoSwiss');

      final requested = <Uri>[];
      final mockClient = MockClient((request) async {
        requested.add(request.url);
        if (request.url.host == 'app-prod-ws.meteoswiss-app.ch') {
          if (request.url.queryParameters['plz'] == '804800') {
            return http.Response(plzJson, 200);
          }
          return http.Response('', 503);
        }
        return http.Response(
          jsonEncode({
            'current': {
              'temperature_2m': 2.1,
              'apparent_temperature': 0.4,
              'weather_code': 3,
              'wind_speed_10m': 12.0,
              'precipitation': 0.0,
            },
            'daily': {
              'weather_code': [3],
              'temperature_2m_max': [5.0],
              'temperature_2m_min': [-1.0],
              'precipitation_probability_max': [15],
            },
          }),
          200,
        );
      });

      final service = WeatherService(httpClient: HttpClient(client: mockClient));
      final zh = await service.fetchWeather(BBCCampus.zurich.weatherPlace);
      expect(zh.sourceLabel, 'MeteoSwiss');
      expect(zh.temperatureC, closeTo(4.2, 0.01));

      final sg = await service.fetchWeather(BBCCampus.stGallen.weatherPlace);
      expect(sg.sourceLabel, 'MeteoSwiss');
      expect(sg.temperatureC, closeTo(2.1, 0.01));
      final fallback = requested.firstWhere((u) => u.host == 'api.open-meteo.com');
      expect(fallback.queryParameters['models'], 'meteoswiss_icon_seamless');
    });
  });

  group('BackgroundRefreshPolicy', () {
    DisplayPreferences configuredPrefs({NotificationPreferences? notifications}) {
      return DisplayPreferences(
        icsTimetableURL: 'https://school.example.ch/timetable.ics',
        schoolWeekdays: [2, 3],
        commute: CommutePreferences(
          mode: CommuteMode.sbbAPI,
          homeStation: 'Bern',
          workplaceStation: 'Zürich Altstetten',
          morningArrivalTime: '07:39',
          eveningDepartureTime: '17:05',
        ),
        notifications: notifications ??
            NotificationPreferences(
              isEnabled: true,
              notifyNewGrades: true,
              notifyCancelledSchoolLessons: true,
              notifyCancelledTrains: true,
              notifyExtranetApprovals: true,
            ),
      );
    }

    test('bails out for Low Power, offline, disabled notifications, and denied auth', () {
      final now = ZurichTime.wallClockToUtc(2026, 11, 23, 7, 10);
      final prefs = configuredPrefs();

      expect(
        BackgroundRefreshPolicy.evaluate(
          BackgroundRefreshContext(
            now: now,
            isLowPowerModeEnabled: true,
            isOffline: true,
            notificationAuthGranted: false,
            hasExtranetToken: true,
            preferences: prefs,
          ),
        ).bailoutReason,
        BackgroundRefreshBailoutReason.lowPowerMode,
      );

      expect(
        BackgroundRefreshPolicy.evaluate(
          BackgroundRefreshContext(
            now: now,
            isLowPowerModeEnabled: false,
            isOffline: true,
            notificationAuthGranted: true,
            hasExtranetToken: true,
            preferences: prefs,
          ),
        ).bailoutReason,
        BackgroundRefreshBailoutReason.offline,
      );

      final disabledPrefs = prefs.copyWith(
        notifications: prefs.notifications.copyWith(isEnabled: false),
      );
      expect(
        BackgroundRefreshPolicy.evaluate(
          BackgroundRefreshContext(
            now: now,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: true,
            hasExtranetToken: true,
            preferences: disabledPrefs,
          ),
        ).bailoutReason,
        BackgroundRefreshBailoutReason.notificationsDisabled,
      );

      expect(
        BackgroundRefreshPolicy.evaluate(
          BackgroundRefreshContext(
            now: now,
            isLowPowerModeEnabled: false,
            isOffline: false,
            notificationAuthGranted: false,
            hasExtranetToken: true,
            preferences: prefs,
          ),
        ).bailoutReason,
        BackgroundRefreshBailoutReason.notificationPermissionDenied,
      );
    });

    test('handles midnight crossover, morning-first overlap, and DST 06:00 target', () {
      // Midnight crossover: morning target 00:30 -> rangeStart = -60 (23:30 previous evening)
      final earlyMorning = CommutePreferences(
        mode: CommuteMode.sbbAPI,
        homeStation: 'Bern',
        workplaceStation: 'Zürich',
        morningArrivalTime: '00:30',
        eveningDepartureTime: '17:00',
      );
      final sundayNight = ZurichTime.wallClockToUtc(2026, 11, 22, 23, 45);
      expect(
        BackgroundRefreshPolicy.activeCommuteWindow(now: sundayNight, commute: earlyMorning),
        CommuteLegPeriod.morning,
      );

      // Evening target 23:30 -> rangeEnd = 1455 (00:15 next day)
      final lateEvening = CommutePreferences(
        mode: CommuteMode.sbbAPI,
        homeStation: 'Bern',
        workplaceStation: 'Zürich',
        morningArrivalTime: '07:39',
        eveningDepartureTime: '23:30',
      );
      final tuesdayAfterMidnight = ZurichTime.wallClockToUtc(2026, 11, 24, 0, 10);
      expect(
        BackgroundRefreshPolicy.activeCommuteWindow(now: tuesdayAfterMidnight, commute: lateEvening),
        CommuteLegPeriod.evening,
      );

      // Morning-first tie-breaker when morning and evening windows overlap
      final overlapping = CommutePreferences(
        mode: CommuteMode.sbbAPI,
        homeStation: 'Bern',
        workplaceStation: 'Zürich',
        morningArrivalTime: '08:00',
        eveningDepartureTime: '08:30',
      );
      final overlapTime = ZurichTime.wallClockToUtc(2026, 11, 23, 8, 10);
      expect(
        BackgroundRefreshPolicy.activeCommuteWindow(now: overlapTime, commute: overlapping),
        CommuteLegPeriod.morning,
      );

      // DST spring-forward night (2026-03-28 23:00 CET -> 2026-03-29 06:00 CEST)
      final prefs = configuredPrefs();
      final springNight = ZurichTime.wallClockToUtc(2026, 3, 28, 23, 15);
      final springTarget = BackgroundRefreshPolicy.nextEarliestBeginDate(
        from: springNight,
        preferences: prefs,
      )!;
      final zSpring = ZurichTime.toZurich(springTarget);
      expect([zSpring.year, zSpring.month, zSpring.day, zSpring.hour, zSpring.minute], [2026, 3, 29, 6, 0]);

      // DST fall-back night (2026-10-24 23:00 CEST -> 2026-10-25 06:00 CET)
      final fallNight = ZurichTime.wallClockToUtc(2026, 10, 24, 23, 15);
      final fallTarget = BackgroundRefreshPolicy.nextEarliestBeginDate(
        from: fallNight,
        preferences: prefs,
      )!;
      final zFall = ZurichTime.toZurich(fallTarget);
      expect([zFall.year, zFall.month, zFall.day, zFall.hour, zFall.minute], [2026, 10, 25, 6, 0]);
    });
  });

  group('SyncChangeDetector', () {
    test('detects new grades, approvals, cancelled school lessons, severe SBB disruptions & monthly schedules', () {
      final notifPrefs = NotificationPreferences(
        isEnabled: true,
        notifyNewGrades: true,
        notifyCancelledSchoolLessons: true,
        notifyCancelledTrains: true,
        notifyExtranetApprovals: true,
        notifyMonthlyTimeSubmission: true,
        notifyPersonalReminders: true,
      );

      final prevExtranet = ExtranetDashboardSnapshot(
        grades: [ExtranetGrade(id: 'g1', grade: 5.0, moduleName: 'Mathematik')],
        monthlyCompletions: [
          MonthlyCompletion(
            id: 'c1',
            affectingDate: ZurichTime.wallClockToUtc(2026, 10, 1),
            state: MonthlyCompletionState.completed,
          ),
        ],
      );
      final currExtranet = ExtranetDashboardSnapshot(
        grades: [
          ExtranetGrade(id: 'g1', grade: 5.0, moduleName: 'Mathematik'),
          ExtranetGrade(id: 'g2', grade: 5.5, moduleName: 'M187'),
        ],
        monthlyCompletions: [
          MonthlyCompletion(
            id: 'c1',
            affectingDate: ZurichTime.wallClockToUtc(2026, 10, 1),
            state: MonthlyCompletionState.released,
          ),
        ],
        notifications: [
          const ExtranetNotification(
            id: 'n1',
            title: 'Notenauszug freigegeben',
            message: 'Dein Notenauszug ist bereit.',
            seen: false,
          ),
        ],
      );

      final extPayloads = SyncChangeDetector.detectExtranetChanges(
        previous: prevExtranet,
        current: currExtranet,
        preferences: notifPrefs,
        language: AppLanguage.german,
      );
      expect(extPayloads.map((p) => p.id), ['grade-g2', 'completion-released-c1', 'extranet-notif-n1']);

      final mondayLesson = ICSEvent(
        id: 'l-mon',
        title: 'Physik',
        location: '302',
        startDate: ZurichTime.wallClockToUtc(2026, 11, 23, 8, 15),
        endDate: ZurichTime.wallClockToUtc(2026, 11, 23, 9, 45),
        isAllDay: false,
        isCancelled: true,
      );
      final lessonPayloads = SyncChangeDetector.detectCancelledLessons(
        previous: const [],
        current: [mondayLesson],
        schoolWeekdays: const [2, 3],
        preferences: notifPrefs,
        language: AppLanguage.english,
      );
      expect(lessonPayloads.single.category, NotificationCategory.cancelledSchoolLesson);

      const prevTrain = SBBConnection(
        from: SBBCheckpoint(station: SBBStation(name: 'Bern'), departureTimestamp: 1795413900, delay: 0),
        to: SBBCheckpoint(station: SBBStation(name: 'Zürich'), arrivalTimestamp: 1795417500),
        products: ['IC 8'],
      );
      const delayedTrain = SBBConnection(
        from: SBBCheckpoint(station: SBBStation(name: 'Bern'), departureTimestamp: 1795413900, delay: 8),
        to: SBBCheckpoint(station: SBBStation(name: 'Zürich'), arrivalTimestamp: 1795417500),
        products: ['IC 8'],
      );
      final sbbPayloads = SyncChangeDetector.detectSBBDisruptions(
        previous: const [prevTrain],
        current: const [delayedTrain],
        preferences: notifPrefs,
        language: AppLanguage.german,
      );
      expect(sbbPayloads.single.id, startsWith('sbb-delay-'));

      // October 2026 ends on Saturday Oct 31 -> submission date shifts to Friday Oct 30 at 16:00 Zurich
      final dates = SyncChangeDetector.upcomingMonthlySubmissionDates(
        from: ZurichTime.wallClockToUtc(2026, 10, 15, 10, 0),
        count: 1,
      );
      final zDate = ZurichTime.toZurich(dates.single);
      expect([zDate.year, zDate.month, zDate.day, zDate.hour], [2026, 10, 30, 16]);
    });
  });
}
