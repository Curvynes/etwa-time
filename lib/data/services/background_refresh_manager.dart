import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../persistence/local_cache_store.dart';
import '../persistence/preferences_store.dart';
import 'extranet_auth_service.dart';
import 'extranet_service.dart';
import 'ics_feed_service.dart';
import 'native_system_bridge.dart';
import 'notification_manager.dart';
import 'sbb_transport_service.dart';
import 'tam_intranet_service.dart';
import 'widget_snapshot_builder.dart';

class BackgroundRefreshExecutionResult {
  const BackgroundRefreshExecutionResult({
    required this.plan,
    required this.fetchedExtranet,
    required this.fetchedICS,
    required this.fetchedTAMICS,
    required this.fetchedSBB,
    this.fetchedTAM = false,
    required this.scheduledPayloads,
    required this.completedWithoutError,
    this.didCancel = false,
  });

  final BackgroundRefreshPlan plan;
  final bool fetchedExtranet;
  final bool fetchedICS;
  final bool fetchedTAMICS;
  final bool fetchedSBB;
  final bool fetchedTAM;
  final List<LocalNotificationPayload> scheduledPayloads;
  final bool completedWithoutError;
  final bool didCancel;
}

class _FetchOutcome {
  const _FetchOutcome({
    this.fetched = false,
    this.payloads = const [],
    this.hadError = false,
  });

  final bool fetched;
  final List<LocalNotificationPayload> payloads;
  final bool hadError;
}

class _LessonsOutcome {
  const _LessonsOutcome({
    this.fetchedICS = false,
    this.fetchedTAMICS = false,
    this.icsPayloads = const [],
    this.tamPayloads = const [],
    this.hadError = false,
  });

  final bool fetchedICS;
  final bool fetchedTAMICS;
  final List<LocalNotificationPayload> icsPayloads;
  final List<LocalNotificationPayload> tamPayloads;
  final bool hadError;
}

/// Schedules and executes selective background alert checks for notification-enabled sources
/// via `BackgroundRefreshPolicy` and `NativeSystemBridge`.
class BackgroundRefreshManager {
  BackgroundRefreshManager({
    required LocalCacheStore cacheStore,
    required PreferencesStoring preferencesStore,
    required ExtranetAuthService extranetAuthService,
    required ExtranetService extranetService,
    required ICSFeedService icsFeedService,
    required TAMIntranetService tamIntranetService,
    required SBBTransportService sbbTransportService,
    required NotificationManager notificationManager,
    required NativeSystemBridge systemBridge,
    this.enablePlatformChannels = true,
    int? Function()? callbackHandleResolver,
  })  : _cacheStore = cacheStore,
        _preferencesStore = preferencesStore,
        _extranetAuthService = extranetAuthService,
        _extranetService = extranetService,
        _icsFeedService = icsFeedService,
        _tamIntranetService = tamIntranetService,
        _sbbTransportService = sbbTransportService,
        _notificationManager = notificationManager,
        _systemBridge = systemBridge,
        _callbackHandleResolver = callbackHandleResolver;

  static const String _lastExtranetKey =
      'ch.bbcag.student.bgRefresh.lastExtranetAt';
  static const String _lastTAMKey = 'ch.bbcag.student.bgRefresh.lastTAMAt';
  static const String _lastLessonsKey =
      'ch.bbcag.student.bgRefresh.lastLessonsAt';
  static const String _lastSBBKey = 'ch.bbcag.student.bgRefresh.lastSBBAt';

  final LocalCacheStore _cacheStore;
  final PreferencesStoring _preferencesStore;
  final ExtranetAuthService _extranetAuthService;
  final ExtranetService _extranetService;
  final ICSFeedService _icsFeedService;
  final TAMIntranetService _tamIntranetService;
  final SBBTransportService _sbbTransportService;
  final NotificationManager _notificationManager;
  final NativeSystemBridge _systemBridge;
  final bool enablePlatformChannels;
  final int? Function()? _callbackHandleResolver;

  Future<void> scheduleNextRefresh({
    required DisplayPreferences preferences,
    required bool notificationAuthGranted,
    DateTime? now,
  }) async {
    if (!notificationAuthGranted) {
      await cancelScheduledRefresh();
      return;
    }

    final lowPower = await _systemBridge.isLowPowerMode();
    if (lowPower) {
      await cancelScheduledRefresh();
      return;
    }

    final referenceNow = (now ?? DateTime.now()).toUtc();
    final earliestBeginDate = BackgroundRefreshPolicy.nextEarliestBeginDate(
      from: referenceNow,
      preferences: preferences,
    );
    if (earliestBeginDate == null) {
      await cancelScheduledRefresh();
      return;
    }

    final delayMinutes = earliestBeginDate.difference(referenceNow).inMinutes;
    final callbackHandle =
        enablePlatformChannels ? _callbackHandleResolver?.call() : null;
    await _systemBridge.scheduleBackgroundRefresh(
      earliestDelayMinutes: delayMinutes < 15 ? 15 : delayMinutes,
      periodicIntervalMinutes: preferences.tamBackgroundSyncIntervalMinutes,
      callbackHandle: callbackHandle,
    );
  }

  Future<void> cancelScheduledRefresh() async {
    await _systemBridge.cancelBackgroundRefresh();
  }

  Future<BackgroundRefreshExecutionResult> performBackgroundRefresh({
    DisplayPreferences? preferences,
    DateTime? now,
    String timeZoneId = 'Europe/Zurich',
    bool? isLowPowerModeEnabled,
    bool? isOffline,
    bool? notificationAuthGranted,
    bool deliverNotifications = true,
  }) async {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final effectivePrefs =
        preferences ?? await _preferencesStore.loadDisplayPreferences();
    final lowPower =
        isLowPowerModeEnabled ?? await _systemBridge.isLowPowerMode();
    final offline = isOffline ?? await _checkOffline();
    final authGranted = notificationAuthGranted ??
        await _notificationManager.checkAuthorizationStatus();
    final hasExtranetToken = await _extranetAuthService.currentToken() != null;

    final cachedTAMGrades = await _loadCachedTAMGrades();
    final tamImportedGradesCachePresent = cachedTAMGrades.isNotEmpty;
    final hasTAMSession = effectivePrefs.tam.isConnected ||
        effectivePrefs.tam.vocationalIsConnected ||
        tamImportedGradesCachePresent;

    final context = BackgroundRefreshContext(
      now: referenceNow,
      timeZoneId: timeZoneId,
      isLowPowerModeEnabled: lowPower,
      isOffline: offline,
      notificationAuthGranted: authGranted,
      hasExtranetToken: hasExtranetToken,
      hasTAMSession: hasTAMSession,
      preferences: effectivePrefs,
      lastExtranetCheckAt:
          await _preferencesStore.readDateTime(_lastExtranetKey),
      lastTAMCheckAt: await _preferencesStore.readDateTime(_lastTAMKey),
      lastLessonsCheckAt: await _preferencesStore.readDateTime(_lastLessonsKey),
      lastSBBCheckAt: await _preferencesStore.readDateTime(_lastSBBKey),
    );

    final plan = BackgroundRefreshPolicy.evaluate(context);
    if (!plan.shouldRun) {
      return BackgroundRefreshExecutionResult(
        plan: plan,
        fetchedExtranet: false,
        fetchedICS: false,
        fetchedTAMICS: false,
        fetchedSBB: false,
        fetchedTAM: false,
        scheduledPayloads: const [],
        completedWithoutError: true,
      );
    }

    // Run lessons before TAM sync sequentially so AppCacheKey.tamEvents is never raced.
    final lessonsAndTamFuture = _runLessonsIfDue(
      plan: plan,
      preferences: effectivePrefs,
      now: referenceNow,
    ).then((lessonsOutcome) async {
      final tamOutcome = await _runTAMIfDue(
        plan: plan,
        preferences: effectivePrefs,
        previousGrades: cachedTAMGrades,
        now: referenceNow,
      );
      return (lessonsOutcome, tamOutcome);
    });

    final results = await Future.wait([
      _runExtranetIfDue(
        plan: plan,
        preferences: effectivePrefs,
        now: referenceNow,
      ),
      _runSBBIfDue(
        plan: plan,
        preferences: effectivePrefs,
        now: referenceNow,
      ),
      lessonsAndTamFuture,
    ]);

    final extranetOutcome = results[0] as _FetchOutcome;
    final sbbOutcome = results[1] as _FetchOutcome;
    final (lessonsOutcome, tamOutcome) =
        results[2] as (_LessonsOutcome, _FetchOutcome);

    final allPayloads = <LocalNotificationPayload>[
      ...extranetOutcome.payloads,
      ...lessonsOutcome.icsPayloads,
      ...lessonsOutcome.tamPayloads,
      ...tamOutcome.payloads,
      ...sbbOutcome.payloads,
    ];

    final completedWithoutError = !extranetOutcome.hadError &&
        !lessonsOutcome.hadError &&
        !tamOutcome.hadError &&
        !sbbOutcome.hadError;

    if (deliverNotifications && allPayloads.isNotEmpty) {
      await _notificationManager.scheduleImmediateNotifications(allPayloads);
    }

    final anyDataFetched = extranetOutcome.fetched ||
        lessonsOutcome.fetchedICS ||
        lessonsOutcome.fetchedTAMICS ||
        tamOutcome.fetched ||
        sbbOutcome.fetched;
    if (enablePlatformChannels &&
        (anyDataFetched || effectivePrefs.notifications.showLockScreenLiveCard)) {
      await _syncWidgetsFromCache(preferences: effectivePrefs, now: referenceNow);
    }

    return BackgroundRefreshExecutionResult(
      plan: plan,
      fetchedExtranet: extranetOutcome.fetched,
      fetchedICS: lessonsOutcome.fetchedICS,
      fetchedTAMICS: lessonsOutcome.fetchedTAMICS,
      fetchedSBB: sbbOutcome.fetched,
      fetchedTAM: tamOutcome.fetched,
      scheduledPayloads: allPayloads,
      completedWithoutError: completedWithoutError,
    );
  }

  Future<List<ExtranetGrade>> _loadCachedTAMGrades() async {
    final envelope = await _cacheStore.load<List<ExtranetGrade>>(
      AppCacheKey.tamImportedGrades,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => ExtranetGrade.fromJson(g, fromExtranetApi: false))
          .toList(),
    );
    return envelope?.payload ?? const [];
  }

  Future<_FetchOutcome> _runTAMIfDue({
    required BackgroundRefreshPlan plan,
    required DisplayPreferences preferences,
    required List<ExtranetGrade> previousGrades,
    required DateTime now,
  }) async {
    if (!plan.fetchTAMGrades) return const _FetchOutcome();

    final accounts = <({
      bool vocational,
      String slug,
      String gradePageUrl,
      String icsUrl,
    })>[];
    if (preferences.tam.isConnected) {
      accounts.add((
        vocational: false,
        slug: TAMIntranetService.normalizeSlug(preferences.tam.schoolSlug),
        gradePageUrl: preferences.tam.bmsGradePageURL,
        icsUrl: preferences.tam.stundenplanICSURL,
      ));
    }
    if (preferences.tam.vocationalIsConnected) {
      accounts.add((
        vocational: true,
        slug: TAMIntranetService.normalizeSlug(
          preferences.tam.vocationalSchoolSlug,
        ),
        gradePageUrl: preferences.tam.vocationalGradePageURL,
        icsUrl: preferences.tam.vocationalICSURL,
      ));
    }
    if (accounts.isEmpty) return const _FetchOutcome();

    final prevEventsEnvelope = await _cacheStore.load<List<ICSEvent>>(
      AppCacheKey.tamEvents,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ICSEvent.fromJson)
          .toList(),
    );
    final previousEvents = prevEventsEnvelope?.payload ?? const <ICSEvent>[];

    final mergedGrades = List<ExtranetGrade>.from(previousGrades);
    final mergedEvents = List<ICSEvent>.from(previousEvents);
    var anyFetched = false;
    var hadError = false;
    var gradesUpdated = false;
    var eventsUpdated = false;

    for (final acct in accounts) {
      try {
        final cookieHeader = await _systemBridge.getIsolatedWebViewCookies(
          profileName:
              TAMIntranetService.webProfileName(vocational: acct.vocational),
          url: 'https://intranet.tam.ch/${acct.slug}/',
        );
        if (cookieHeader == null || cookieHeader.trim().isEmpty) continue;

        final payload =
            await _tamIntranetService.fetchBackgroundGradesAndTimetable(
          schoolSlug: acct.slug,
          vocational: acct.vocational,
          cookieHeader: cookieHeader,
          gradePageUrl: acct.gradePageUrl,
          icsUrl: acct.icsUrl,
          now: now,
        );
        anyFetched = true;

        final accountTag =
            '${acct.vocational ? 'vocational' : 'bms'}-${acct.slug}';
        final prefix = 'tam-$accountTag-';

        if (payload.events.isNotEmpty) {
          mergedEvents.removeWhere(
            (e) =>
                e.id.startsWith(prefix) || e.id.startsWith('tam-${acct.slug}-'),
          );
          mergedEvents.addAll(
            TAMIntranetService.scopedEvents(
              payload.events,
              slug: acct.slug,
              vocational: acct.vocational,
            ),
          );
          eventsUpdated = true;
        }

        if (payload.grades.isNotEmpty) {
          mergedGrades.removeWhere(
            (g) =>
                g.personID == 'tam-$accountTag' ||
                g.personID == 'tam-${acct.slug}',
          );
          for (final grade in payload.grades) {
            mergedGrades.add(
              ExtranetGrade(
                id: 'tam-$accountTag-${grade.id}',
                personID: 'tam-$accountTag',
                moduleID: grade.moduleID,
                gradeBookID: 'tam-$accountTag',
                grade: grade.grade,
                weight: grade.weight,
                weightDisplay: grade.weightDisplay,
                semester: grade.semester,
                comment: grade.comment,
                createdAt: grade.createdAt,
                moduleName: grade.moduleName,
                institutionName:
                    '${acct.vocational ? 'Berufsschule' : 'BMS'} · ${acct.slug.toUpperCase()}',
              ),
            );
          }
          gradesUpdated = true;
        }
      } catch (_) {
        hadError = true;
      }
    }

    if (!anyFetched) {
      return _FetchOutcome(fetched: false, hadError: hadError);
    }

    if (gradesUpdated) {
      await _cacheStore.save<List<ExtranetGrade>>(
        AppCacheKey.tamImportedGrades,
        mergedGrades,
        (list) => list.map((g) => g.toJson()).toList(),
        syncedAt: now,
      );
    }

    if (eventsUpdated) {
      await _cacheStore.save<List<ICSEvent>>(
        AppCacheKey.tamEvents,
        mergedEvents,
        (list) => list.map((e) => e.toJson()).toList(),
        syncedAt: now,
      );
    }

    await _preferencesStore.writeDateTime(_lastTAMKey, now);

    final payloads = <LocalNotificationPayload>[
      if (gradesUpdated)
        ...SyncChangeDetector.detectNewTAMGrades(
          previous: previousGrades,
          current: mergedGrades,
          preferences: preferences.notifications,
          language: preferences.language,
        ),
      if (eventsUpdated)
        ...SyncChangeDetector.detectCancelledLessons(
          previous: previousEvents,
          current: mergedEvents,
          schoolWeekdays: preferences.schoolWeekdays,
          preferences: preferences.notifications,
          language: preferences.language,
          minDate: ZurichTime.startOfDayUtc(now),
        ),
    ];

    return _FetchOutcome(
      fetched: true,
      payloads: payloads,
      hadError: hadError,
    );
  }

  Future<_FetchOutcome> _runExtranetIfDue({
    required BackgroundRefreshPlan plan,
    required DisplayPreferences preferences,
    required DateTime now,
  }) async {
    if (!plan.fetchExtranet) return const _FetchOutcome();

    final previous = (await _cacheStore.loadExtranetSnapshot())?.payload;

    try {
      final current = await _extranetService.fetchBackgroundAlertSnapshot(
        includeGrades: plan.fetchExtranetGrades,
        includeApprovals: plan.fetchExtranetApprovals,
        existing: previous,
      );
      await _cacheStore.saveExtranetSnapshot(current, syncedAt: now);
      await _preferencesStore.writeDateTime(_lastExtranetKey, now);

      final payloads = SyncChangeDetector.detectExtranetChanges(
        previous: previous,
        current: current,
        preferences: preferences.notifications,
        language: preferences.language,
      );
      return _FetchOutcome(fetched: true, payloads: payloads);
    } catch (_) {
      return const _FetchOutcome(hadError: true);
    }
  }

  Future<_LessonsOutcome> _runLessonsIfDue({
    required BackgroundRefreshPlan plan,
    required DisplayPreferences preferences,
    required DateTime now,
  }) async {
    if (!plan.fetchLessonICS) return const _LessonsOutcome();

    final minDate = ZurichTime.startOfDayUtc(now);
    final tamFeeds = <(String slug, String url, bool vocational)>[
      (preferences.tam.schoolSlug, preferences.tam.stundenplanICSURL, false),
      (
        preferences.tam.vocationalSchoolSlug,
        preferences.tam.vocationalICSURL,
        true
      ),
    ].where((entry) => entry.$2.trim().isNotEmpty).toList();

    final icsFuture = _refreshLessonFeed(
      urlString: preferences.icsTimetableURL,
      cacheKey: AppCacheKey.icsEvents,
      minDate: minDate,
      preferences: preferences,
      now: now,
      fetch: _icsFeedService.fetchEvents,
    );

    final Future<_FetchOutcome> tamFuture;
    if (tamFeeds.isEmpty) {
      tamFuture = Future.value(const _FetchOutcome());
    } else {
      tamFuture = _refreshLessonFeed(
        urlString: tamFeeds.first.$2,
        cacheKey: AppCacheKey.tamEvents,
        minDate: minDate,
        preferences: preferences,
        now: now,
        fetch: (_) async {
          final cachedEnvelope = await _cacheStore.load<List<ICSEvent>>(
            AppCacheKey.tamEvents,
            (raw) => (raw as List<dynamic>)
                .whereType<Map<String, dynamic>>()
                .map(ICSEvent.fromJson)
                .toList(),
          );
          final events = List<ICSEvent>.from(cachedEnvelope?.payload ?? const []);
          for (final (slug, url, vocational) in tamFeeds) {
            try {
              final fetched = await _tamIntranetService.fetchStundenplan(url);
              final prefix =
                  'tam-${vocational ? 'vocational' : 'bms'}-$slug-';
              events.removeWhere(
                (e) => e.id.startsWith(prefix) || e.id.startsWith('tam-$slug-'),
              );
              events.addAll(
                TAMIntranetService.scopedEvents(
                  fetched,
                  slug: slug,
                  vocational: vocational,
                ),
              );
            } catch (_) {
              // Keep remaining TAM feeds & cached events if one feed fails.
            }
          }
          return events;
        },
      );
    }

    final results = await Future.wait([icsFuture, tamFuture]);
    final icsResult = results[0];
    final tamResult = results[1];

    final hadError = icsResult.hadError || tamResult.hadError;
    final anyFetched = icsResult.fetched || tamResult.fetched;
    if (anyFetched && !hadError) {
      await _preferencesStore.writeDateTime(_lastLessonsKey, now);
    }

    return _LessonsOutcome(
      fetchedICS: icsResult.fetched,
      fetchedTAMICS: tamResult.fetched,
      icsPayloads: icsResult.payloads,
      tamPayloads: tamResult.payloads,
      hadError: hadError,
    );
  }

  Future<_FetchOutcome> _refreshLessonFeed({
    required String urlString,
    required String cacheKey,
    required DateTime minDate,
    required DisplayPreferences preferences,
    required DateTime now,
    required Future<List<ICSEvent>> Function(String url) fetch,
  }) async {
    final trimmed = urlString.trim();
    if (trimmed.isEmpty) return const _FetchOutcome();

    final prevEnvelope = await _cacheStore.load<List<ICSEvent>>(
      cacheKey,
      (raw) => (raw as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(ICSEvent.fromJson)
          .toList(),
    );
    final previous = prevEnvelope?.payload ?? const <ICSEvent>[];

    try {
      final events = await fetch(trimmed);
      await _cacheStore.save<List<ICSEvent>>(
        cacheKey,
        events,
        (list) => list.map((e) => e.toJson()).toList(),
        syncedAt: now,
      );
      final payloads = SyncChangeDetector.detectCancelledLessons(
        previous: previous,
        current: events,
        schoolWeekdays: preferences.schoolWeekdays,
        preferences: preferences.notifications,
        language: preferences.language,
        minDate: minDate,
      );
      return _FetchOutcome(fetched: true, payloads: payloads);
    } catch (_) {
      return const _FetchOutcome(hadError: true);
    }
  }

  Future<_FetchOutcome> _runSBBIfDue({
    required BackgroundRefreshPlan plan,
    required DisplayPreferences preferences,
    required DateTime now,
  }) async {
    final period = plan.sbbCommutePeriod;
    if (!plan.fetchSBBCommute || period == null) {
      return const _FetchOutcome();
    }

    final commute = preferences.commute;
    final String fromStation;
    final String toStation;
    final String queryTime;
    final bool isArrivalTime;

    switch (period) {
      case CommuteLegPeriod.morning:
        fromStation = commute.homeStation;
        toStation = commute.workplaceStation;
        queryTime = BackgroundRefreshPolicy.normalizedHHmm(
          commute.morningArrivalTime,
          fallback: '07:39',
        );
        isArrivalTime = true;
      case CommuteLegPeriod.evening:
        fromStation = commute.workplaceStation;
        toStation = commute.homeStation;
        queryTime = BackgroundRefreshPolicy.normalizedHHmm(
          commute.eveningDepartureTime,
          fallback: '17:05',
        );
        isArrivalTime = false;
    }

    final prevEnvelope = await _cacheStore.load<List<SBBConnection>>(
      AppCacheKey.sbbConnections,
      (raw) => (raw as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(SBBConnection.fromJson)
          .toList(),
    );
    final previous = prevEnvelope?.payload ?? const <SBBConnection>[];

    try {
      final connections = await _sbbTransportService.fetchConnections(
        from: fromStation,
        to: toStation,
        time: queryTime,
        isArrivalTime: isArrivalTime,
        limit: 5,
        now: now,
      );
      await _cacheStore.save<List<SBBConnection>>(
        AppCacheKey.sbbConnections,
        connections,
        (list) => list.map((c) => c.toJson()).toList(),
        syncedAt: now,
      );
      await _preferencesStore.writeDateTime(_lastSBBKey, now);

      final payloads = SyncChangeDetector.detectSBBDisruptions(
        previous: previous,
        current: connections,
        preferences: preferences.notifications,
        language: preferences.language,
      );
      return _FetchOutcome(fetched: true, payloads: payloads);
    } catch (_) {
      return const _FetchOutcome(hadError: true);
    }
  }

  Future<void> _syncWidgetsFromCache({
    required DisplayPreferences preferences,
    required DateTime now,
  }) async {
    try {
      final extranet = (await _cacheStore.loadExtranetSnapshot())?.payload;
      final moodle = (await _cacheStore.load<MoodleSnapshot>(
        AppCacheKey.moodleSnapshot,
        (raw) => MoodleSnapshot.fromJson(raw as Map<String, dynamic>?),
      ))
          ?.payload;
      final ics = (await _cacheStore.load<List<ICSEvent>>(
            AppCacheKey.icsEvents,
            (raw) => (raw as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(ICSEvent.fromJson)
                .toList(),
          ))
              ?.payload ??
          const <ICSEvent>[];
      final tamEvents = (await _cacheStore.load<List<ICSEvent>>(
            AppCacheKey.tamEvents,
            (raw) => (raw as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(ICSEvent.fromJson)
                .toList(),
          ))
              ?.payload ??
          const <ICSEvent>[];
      final sbb = (await _cacheStore.load<List<SBBConnection>>(
            AppCacheKey.sbbConnections,
            (raw) => (raw as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>()
                .map(SBBConnection.fromJson)
                .toList(),
          ))
              ?.payload ??
          const <SBBConnection>[];
      final weather = (await _cacheStore.load<WeatherSnapshot>(
                AppCacheKey.homeWeather,
                (raw) => WeatherSnapshot.fromJson(raw as Map<String, dynamic>),
              ))
                  ?.payload ??
          (await _cacheStore.load<WeatherSnapshot>(
                AppCacheKey.workplaceWeather,
                (raw) => WeatherSnapshot.fromJson(raw as Map<String, dynamic>),
              ))
                  ?.payload;
      final tamGrades = await _loadCachedTAMGrades();

      final calendarEvents = CalendarAggregator.buildUnifiedEvents(
        extranet: extranet,
        moodle: moodle,
        icsEvents: ics,
        includeExtranetSchoolDays: preferences.showExtranetSchoolDays,
        tamEvents: tamEvents,
      );
      final workingHours = extranet != null
          ? ExtranetService.summarizeWorkingHours(extranet, now: now)
          : null;
      final allGrades = <ExtranetGrade>[
        ...?extranet?.grades,
        ...tamGrades,
        ...preferences.manualGrades.map((g) => g.toExtranetGrade()),
      ];
      final payload = WidgetSnapshotBuilder.build(
        preferences: preferences,
        calendarEvents: calendarEvents,
        sbbConnections: sbb,
        workingHours: workingHours,
        grades: allGrades,
        weather: weather,
        now: now,
      );
      await _systemBridge.updateHomeWidgets(jsonEncode(payload));
    } catch (_) {
      // Best-effort background widget sync.
    }
  }

  Future<bool> _checkOffline() async {
    if (!enablePlatformChannels) return false;
    try {
      final results = await Connectivity().checkConnectivity();
      return results.isEmpty || results.contains(ConnectivityResult.none);
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
