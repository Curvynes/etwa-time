import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/core.dart';
import '../data/data.dart';
import '../domain/domain.dart';
import 'app_container.dart';

enum AppTab {
  dashboard('Dashboard'),
  grades('Grades'),
  hours('Hours'),
  calendar('Calendar'),
  courses('Courses');

  const AppTab(this.title);
  final String title;
}

/// Top-level sections inside the unified Editorial Settings sheet.
enum SettingsTab {
  connections,
  notifications,
  general;

  String get id => name;
}

/// Deferred action executed once Settings finishes dismissing so modals never collide.
enum PendingPostSettingsAction {
  beginExtranetSignIn,
  openConnectionSheet,
  resetAllLocalData,
}

/// Central observable store coordinating platform sessions, offline caching, reachability, and synchronization.
class AppStore extends ChangeNotifier {
  AppStore({
    AppContainer? container,
    bool enablePlatformChannels = true,
  }) : container = container ??
            AppContainer(enablePlatformChannels: enablePlatformChannels) {
    _preferences = DisplayPreferences();
    _isShowingOnboarding = !_preferences.hasCompletedOnboarding;
    _startNetworkMonitor();
  }

  final AppContainer container;

  AppTab _selectedTab = AppTab.dashboard;
  AppTab get selectedTab => _selectedTab;
  set selectedTab(AppTab value) {
    if (_selectedTab == value) return;
    _selectedTab = value;
    _notify();
    if (value == AppTab.hours && _extranetConnection.isConnected && !_isOffline) {
      unawaited(refreshExtranetIfStale(maxAge: const Duration(seconds: 45)));
    }
  }

  late DisplayPreferences _preferences;
  DisplayPreferences get preferences => _preferences;

  PlatformConnectionState _extranetConnection =
      const PlatformConnectionState.disconnected();
  PlatformConnectionState get extranetConnection => _extranetConnection;

  PlatformConnectionState _moodleConnection =
      const PlatformConnectionState.disconnected();
  PlatformConnectionState get moodleConnection => _moodleConnection;

  ExtranetDashboardSnapshot? _extranetSnapshot;
  ExtranetDashboardSnapshot? get extranetSnapshot => _extranetSnapshot;

  MoodleSnapshot? _moodleSnapshot;
  MoodleSnapshot? get moodleSnapshot => _moodleSnapshot;

  List<ICSEvent> _icsEvents = const [];
  List<ICSEvent> get icsEvents => _icsEvents;

  List<ICSEvent> _tamStundenplanEvents = const [];
  List<ICSEvent> get tamStundenplanEvents => _tamStundenplanEvents;

  List<ExtranetGrade> _tamImportedGrades = const [];
  List<ExtranetGrade> get tamImportedGrades => _tamImportedGrades;

  DeviceCalendarAuthStatus _deviceCalendarAuthStatus =
      DeviceCalendarAuthStatus.notDetermined;
  DeviceCalendarAuthStatus get deviceCalendarAuthStatus =>
      _deviceCalendarAuthStatus;

  List<DeviceCalendarSummary> _availableDeviceCalendars = const [];
  List<DeviceCalendarSummary> get availableDeviceCalendars =>
      _availableDeviceCalendars;

  List<DeviceCalendarEvent> _deviceCalendarEvents = const [];
  List<DeviceCalendarEvent> get deviceCalendarEvents => _deviceCalendarEvents;

  static const String _outlookWebEventsCacheKey = 'outlook_web_events_v1';

  Map<String, List<ICSEvent>> _outlookFeedEventsByID = const {};
  Map<String, List<ICSEvent>> get outlookFeedEventsByID =>
      _outlookFeedEventsByID;

  Map<String, List<ICSEvent>> _outlookCalendarEventsByID = const {};
  Map<String, List<ICSEvent>> get outlookCalendarEventsByID =>
      _outlookCalendarEventsByID;

  Set<LoginServiceKind> _savedLoginServices = const {};
  Set<LoginServiceKind> get savedLoginServices => _savedLoginServices;

  List<SBBConnection> _sbbConnections = const [];
  List<SBBConnection> get sbbConnections => _sbbConnections;

  WeatherSnapshot? _homeWeather;
  WeatherSnapshot? get homeWeather => _homeWeather;

  WeatherSnapshot? _workplaceWeather;
  WeatherSnapshot? get workplaceWeather => _workplaceWeather;

  SyncStatus _extranetSync = const SyncStatus();
  SyncStatus get extranetSync => _extranetSync;

  SyncStatus _moodleSync = const SyncStatus();
  SyncStatus get moodleSync => _moodleSync;

  SyncStatus _icsSync = const SyncStatus();
  SyncStatus get icsSync => _icsSync;

  SyncStatus _tamSync = const SyncStatus();
  SyncStatus get tamSync => _tamSync;

  SyncStatus _outlookSync = const SyncStatus();
  SyncStatus get outlookSync => _outlookSync;

  SyncStatus _sbbSync = const SyncStatus();
  SyncStatus get sbbSync => _sbbSync;

  SyncStatus _weatherSync = const SyncStatus();
  SyncStatus get weatherSync => _weatherSync;

  bool _notificationAuthGranted = false;
  bool get notificationAuthGranted => _notificationAuthGranted;

  bool _isOffline = false;
  bool get isOffline => _isOffline;

  // In-app APK updater state
  AppUpdateRelease? _availableAppUpdate;
  AppUpdateRelease? get availableAppUpdate => _availableAppUpdate;

  bool _isCheckingAppUpdate = false;
  bool get isCheckingAppUpdate => _isCheckingAppUpdate;

  bool _isDownloadingAppUpdate = false;
  bool get isDownloadingAppUpdate => _isDownloadingAppUpdate;

  double _appUpdateDownloadProgress = 0.0;
  double get appUpdateDownloadProgress => _appUpdateDownloadProgress;

  String? _appUpdateStatusMessage;
  String? get appUpdateStatusMessage => _appUpdateStatusMessage;

  bool _dismissedUpdateBanner = false;
  bool get dismissedUpdateBanner => _dismissedUpdateBanner;

  DateTime? _lastUpdateCheckAt;

  bool get isAppUpdaterConfigured =>
      AppVersion.defaultGithubRepo.isNotEmpty ||
      AppVersion.defaultUpdateManifestUrl.isNotEmpty;

  // Presentation / Modal flags
  ExtranetAuthorizationRequest? _activeExtranetAuthRequest;
  ExtranetAuthorizationRequest? get activeExtranetAuthRequest =>
      _activeExtranetAuthRequest;
  set activeExtranetAuthRequest(ExtranetAuthorizationRequest? value) {
    _activeExtranetAuthRequest = value;
    _notify();
  }

  MoodleLaunchRequest? _activeMoodleLaunchRequest;
  MoodleLaunchRequest? get activeMoodleLaunchRequest =>
      _activeMoodleLaunchRequest;

  bool _isShowingMoodleSSOSheet = false;
  bool get isShowingMoodleSSOSheet => _isShowingMoodleSSOSheet;

  bool _isShowingOnboarding = true;
  bool get isShowingOnboarding => _isShowingOnboarding;
  set isShowingOnboarding(bool value) {
    if (_isShowingOnboarding == value) return;
    _isShowingOnboarding = value;
    _notify();
  }

  bool _isShowingConnectionSheet = false;
  bool get isShowingConnectionSheet => _isShowingConnectionSheet;
  set isShowingConnectionSheet(bool value) {
    if (_isShowingConnectionSheet == value) return;
    _isShowingConnectionSheet = value;
    _notify();
  }

  bool _isShowingSettingsSheet = false;
  bool get isShowingSettingsSheet => _isShowingSettingsSheet;
  set isShowingSettingsSheet(bool value) {
    if (_isShowingSettingsSheet == value) return;
    _isShowingSettingsSheet = value;
    _notify();
  }

  bool _isShowingTAMSyncSheet = false;
  bool get isShowingTAMSyncSheet => _isShowingTAMSyncSheet;
  set isShowingTAMSyncSheet(bool value) {
    if (_isShowingTAMSyncSheet == value) return;
    _isShowingTAMSyncSheet = value;
    _notify();
  }

  bool _isShowingOutlookSheet = false;
  bool get isShowingOutlookSheet => _isShowingOutlookSheet;
  set isShowingOutlookSheet(bool value) {
    if (_isShowingOutlookSheet == value) return;
    _isShowingOutlookSheet = value;
    _notify();
  }

  bool _outlookAutoSyncSelected = false;
  bool get outlookAutoSyncSelected => _outlookAutoSyncSelected;

  bool _tamLoginIsVocational = false;
  bool get tamLoginIsVocational => _tamLoginIsVocational;
  set tamLoginIsVocational(bool value) {
    if (_tamLoginIsVocational == value) return;
    _tamLoginIsVocational = value;
    _notify();
  }

  SettingsTab _selectedSettingsTab = SettingsTab.connections;
  SettingsTab get selectedSettingsTab => _selectedSettingsTab;
  set selectedSettingsTab(SettingsTab value) {
    if (_selectedSettingsTab == value) return;
    _selectedSettingsTab = value;
    _notify();
  }

  DateTime? _pendingCalendarFocusDate;
  String? _pendingCalendarFocusEventId;
  int _calendarFocusNonce = 0;
  int get calendarFocusNonce => _calendarFocusNonce;

  void openCalendarOnEvent(UnifiedCalendarEvent event) {
    _pendingCalendarFocusDate = ZurichTime.startOfDayUtc(event.startDate);
    _pendingCalendarFocusEventId = event.id;
    _calendarFocusNonce++;
    _selectedTab = AppTab.calendar;
    _notify();
  }

  ({DateTime date, String? eventId})? consumePendingCalendarFocus() {
    final date = _pendingCalendarFocusDate;
    if (date == null) return null;
    final eventId = _pendingCalendarFocusEventId;
    _pendingCalendarFocusDate = null;
    _pendingCalendarFocusEventId = null;
    return (date: date, eventId: eventId);
  }

  WebFallbackDestination? _activeWebDestination;
  WebFallbackDestination? get activeWebDestination => _activeWebDestination;
  set activeWebDestination(WebFallbackDestination? value) {
    _activeWebDestination = value;
    _notify();
  }

  PendingPostSettingsAction? _pendingPostSettingsAction;
  PendingPostSettingsAction? get pendingPostSettingsAction =>
      _pendingPostSettingsAction;

  int _cacheByteCount = 0;
  int get cacheByteCount => _cacheByteCount;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _tamForegroundTimer;
  Timer? _widgetSyncTimer;
  bool _isRefreshingTAMInBackground = false;
  DateTime? _tamBackoffUntil;
  int _tamRateLimitCount = 0;
  DateTime? _lastTamTimetableBackgroundSyncAt;
  Future<void>? _extranetRefreshFuture;
  Future<void> _prefsSaveQueue = Future<void>.value();
  Future<void>? _moodleRefreshFuture;
  Future<void>? _icsRefreshFuture;
  Future<void>? _tamStundenplanRefreshFuture;
  Future<void>? _sbbRefreshFuture;
  Future<void>? _weatherRefreshFuture;
  bool _hasBootstrapped = false;
  bool _disposed = false;
  bool _isExchangingExtranetCode = false;
  int _extranetAuthEpoch = 0;
  int _moodleAuthEpoch = 0;
  int _tamSyncEpoch = 0;
  int _icsSyncEpoch = 0;
  int _outlookSyncEpoch = 0;
  int _sbbSyncEpoch = 0;
  int _weatherSyncEpoch = 0;

  // MARK: - Derived Domain Views

  Brightness? get preferredBrightness {
    switch (_preferences.appearance) {
      case AppearancePreference.system:
        return null;
      case AppearancePreference.light:
        return Brightness.light;
      case AppearancePreference.dark:
        return Brightness.dark;
    }
  }

  bool get hasAnyConnection =>
      _extranetConnection.isConnected || _moodleConnection.isConnected;

  bool get hasAnyData =>
      _extranetSnapshot != null ||
      _moodleSnapshot != null ||
      _icsEvents.isNotEmpty ||
      _tamStundenplanEvents.isNotEmpty ||
      _tamImportedGrades.isNotEmpty ||
      _preferences.manualGrades.isNotEmpty ||
      _preferences.manualExams.isNotEmpty ||
      _preferences.reminders.isNotEmpty;

  bool get isAnySyncing =>
      _extranetSync.isSyncing ||
      _moodleSync.isSyncing ||
      _icsSync.isSyncing ||
      _tamSync.isSyncing;

  DateTime? get lastOverallSyncDate {
    final dates = [
      _extranetSync.lastSyncedAt,
      _moodleSync.lastSyncedAt,
      _icsSync.lastSyncedAt,
      _tamSync.lastSyncedAt,
    ].whereType<DateTime>().toList();
    if (dates.isEmpty) return null;
    dates.sort();
    return dates.last;
  }

  bool get isDisplayingAnyCachedData =>
      (_extranetSnapshot != null && _extranetSync.freshness.isCached) ||
      (_moodleSnapshot != null && _moodleSync.freshness.isCached) ||
      (_icsEvents.isNotEmpty && _icsSync.freshness.isCached) ||
      (_tamStundenplanEvents.isNotEmpty && _tamSync.freshness.isCached) ||
      (_tamImportedGrades.isNotEmpty && _tamSync.freshness.isCached);

  WorkingHoursSummary? get workingHoursSummary {
    final snap = _extranetSnapshot;
    if (snap == null) return null;
    return ExtranetService.summarizeWorkingHours(snap);
  }

  List<UnifiedCalendarEvent>? _cachedUnifiedCalendarEvents;

  List<UnifiedCalendarEvent> get unifiedCalendarEvents {
    final cached = _cachedUnifiedCalendarEvents;
    if (cached != null) return cached;

    final activeFeeds = <OutlookFeedEvents>[];
    for (final feed in _preferences.outlookCalendarFeeds) {
      if (!feed.isEnabled) continue;
      final events = _outlookFeedEventsByID[feed.id];
      if (events == null) continue;
      activeFeeds.add(
        OutlookFeedEvents(
          feedName: feed.name,
          isOutlook: feed.isOutlook,
          events: events,
        ),
      );
    }

    for (final cal in _preferences.outlookCalendars) {
      if (!cal.isSelected) continue;
      final events = _outlookCalendarEventsByID[cal.id];
      if (events == null || events.isEmpty) continue;
      final calName =
          cal.name.trim().isNotEmpty ? cal.name.trim() : 'Outlook Calendar';
      activeFeeds.add(
        OutlookFeedEvents(
          feedName: calName,
          isOutlook: true,
          events: events,
        ),
      );
    }

    return _cachedUnifiedCalendarEvents = CalendarAggregator.buildUnifiedEvents(
      extranet: _extranetSnapshot,
      moodle: _moodleSnapshot,
      icsEvents: _icsEvents,
      includeExtranetSchoolDays: _preferences.showExtranetSchoolDays,
      deviceEvents: _deviceCalendarEvents,
      outlookFeedEvents: activeFeeds,
      manualExams: _preferences.manualExams,
      tamEvents: _tamStundenplanEvents,
    );
  }

  SchoolGradeCategory _classifyExtranetGrade(ExtranetGrade grade) {
    final subjectName = GradeAggregationHelper.subjectName(grade);
    final inst = grade.institutionName;
    if ((_preferences.bbcIncludedSubjects.contains(subjectName) ||
            BBCGradeEvaluator.isLikelyBBCSubject(
              subjectName,
              institutionName: inst,
            )) &&
        !_preferences.bbcExcludedSubjects.contains(subjectName)) {
      return SchoolGradeCategory.bbc;
    }
    if (_preferences.berufsschuleIncludedSubjects.contains(subjectName) &&
        !_preferences.bmsIncludedSubjects.contains(subjectName)) {
      return SchoolGradeCategory.berufsschule;
    }
    if (_preferences.bmsIncludedSubjects.contains(subjectName) &&
        !_preferences.bmsExcludedSubjects.contains(subjectName)) {
      return SchoolGradeCategory.bms;
    }
    if (BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(
          subjectName,
          institutionName: inst,
        ) &&
        !_preferences.berufsschuleExcludedSubjects.contains(subjectName)) {
      return SchoolGradeCategory.berufsschule;
    }
    if (BMSPromotionEvaluator.isLikelyBMSSubject(
          subjectName,
          institutionName: inst,
        ) &&
        !_preferences.bmsExcludedSubjects.contains(subjectName)) {
      return SchoolGradeCategory.bms;
    }
    return SchoolGradeCategory.berufsschule;
  }

  static bool _isTamBmsGrade(ExtranetGrade grade) =>
      grade.personID.startsWith('tam-bms-') ||
      grade.personID == 'tam-bmz' ||
      (grade.institutionName ?? '').startsWith('BMS');

  /// Combines synced Extranet grades, TAM imported grades, and user-entered manual grades, newest first.
  List<ExtranetGrade> get combinedGrades {
    final rawExtranet = ExtranetService.enrichGrades(
      _extranetSnapshot?.grades ?? const [],
      _extranetSnapshot?.gradeBooks ?? const [],
    );
    final extranet = rawExtranet.where((grade) {
      switch (_classifyExtranetGrade(grade)) {
        case SchoolGradeCategory.bbc:
          return true;
        case SchoolGradeCategory.bms:
          return !_preferences.useTamGradesForBms;
        case SchoolGradeCategory.berufsschule:
          return !_preferences.useTamGradesForBerufsschule;
      }
    }).toList();

    final seenTAM = <String>{};
    final tam = <ExtranetGrade>[];
    for (final rawGrade in _tamImportedGrades) {
      final isBms = _isTamBmsGrade(rawGrade);
      if (isBms && !_preferences.useTamGradesForBms) continue;
      if (!isBms && !_preferences.useTamGradesForBerufsschule) continue;

      final canonical = TAMIntranetService.canonicalSubject(
        rawGrade.moduleName ?? rawGrade.moduleID,
      );
      final lower = canonical.toLowerCase();
      if (lower.contains('titelwertdatumgewichtung')) continue;
      if (const {
        'noten',
        'notenübersicht',
        'übersicht',
        'durchschnitt',
        'total',
      }.contains(lower)) {
        continue;
      }

      final ts = rawGrade.createdAt != null
          ? rawGrade.createdAt!.millisecondsSinceEpoch / 1000.0
          : 0.0;
      final key =
          '${rawGrade.personID}|$lower|${rawGrade.comment?.toLowerCase() ?? ''}|${rawGrade.grade}|$ts|${rawGrade.weight ?? -1}';
      if (!seenTAM.add(key)) continue;

      var institution = rawGrade.institutionName;
      if (rawGrade.personID == 'tam-${_preferences.tam.vocationalSchoolSlug}' &&
          _preferences.tam.vocationalSchoolSlug != _preferences.tam.schoolSlug) {
        institution =
            'Berufsschule · ${_preferences.tam.vocationalSchoolSlug.toUpperCase()}';
      }

      tam.add(
        rawGrade.copyWith(
          moduleName: canonical,
          institutionName: institution,
        ),
      );
    }

    final manual =
        _preferences.manualGrades.map((g) => g.toExtranetGrade()).toList();
    final reconciled = GradeImportReconciler.merge(
      extranet: extranet,
      tam: tam,
      manual: manual,
    );

    final resolved = ImportedGradeWeights.resolved(
      reconciled,
      customWeights: _preferences.customWeightsByGradeID,
    );

    DateTime? firstExtranetDate;
    for (final g in extranet) {
      final d = g.createdAt;
      if (d != null && (firstExtranetDate == null || d.isBefore(firstExtranetDate))) {
        firstExtranetDate = d;
      }
    }

    final apprenticeshipYear = _extranetSnapshot?.profile?.apprenticeshipYear;
    final now = DateTime.now().toUtc();

    final mapped = resolved.map((grade) {
      if (ExtranetGrade.semesterLabel(grade.semester) != null) return grade;
      final String? inferred;
      if (apprenticeshipYear != null) {
        inferred = _inferredSemester(
          gradeDate: grade.createdAt,
          apprenticeshipYear: apprenticeshipYear,
          now: now,
        );
      } else {
        inferred = _semesterSinceFirstGrade(
          gradeDate: grade.createdAt,
          firstGradeDate: firstExtranetDate,
        );
      }
      return inferred != null ? grade.copyWith(semester: inferred) : grade;
    }).toList();

    mapped.sort((a, b) {
      final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return mapped;
  }

  List<SubjectAverageSummary> get displayedGradeSubjects {
    return BerufsschuleGradeEvaluator.summarizeBySubject(
      grades: combinedGrades,
      bmsIncludedSubjects: _preferences.bmsIncludedSubjects.toSet(),
      bmsExcludedSubjects: _preferences.bmsExcludedSubjects.toSet(),
      berufsschuleIncludedSubjects:
          _preferences.berufsschuleIncludedSubjects.toSet(),
      berufsschuleExcludedSubjects:
          _preferences.berufsschuleExcludedSubjects.toSet(),
      bbcIncludedSubjects: _preferences.bbcIncludedSubjects.toSet(),
      bbcExcludedSubjects: _preferences.bbcExcludedSubjects.toSet(),
      customWeightsByGradeID: _preferences.customWeightsByGradeID,
    );
  }

  List<SchoolGradeSummary> get displayedGradeSchools {
    return BerufsschuleGradeEvaluator.summarizeBySchool(
      grades: combinedGrades,
      language: _preferences.language,
      bmsIncludedSubjects: _preferences.bmsIncludedSubjects.toSet(),
      bmsExcludedSubjects: _preferences.bmsExcludedSubjects.toSet(),
      berufsschuleIncludedSubjects:
          _preferences.berufsschuleIncludedSubjects.toSet(),
      berufsschuleExcludedSubjects:
          _preferences.berufsschuleExcludedSubjects.toSet(),
      bbcIncludedSubjects: _preferences.bbcIncludedSubjects.toSet(),
      bbcExcludedSubjects: _preferences.bbcExcludedSubjects.toSet(),
      customWeightsByGradeID: _preferences.customWeightsByGradeID,
    );
  }

  BMSPromotionResult get bmsPromotionResult {
    return BMSPromotionEvaluator.evaluate(
      grades: combinedGrades,
      includedSubjects: _preferences.bmsIncludedSubjects.toSet(),
      excludedSubjects: _preferences.bmsExcludedSubjects.toSet(),
      customWeightsByGradeID: _preferences.customWeightsByGradeID,
      roundSubjectsToHalfGrade: _preferences.bmsRoundToHalfGrade,
    );
  }

  // MARK: - Lifecycle & Bootstrap

  Future<void> bootstrap() async {
    if (_hasBootstrapped) return;
    _hasBootstrapped = true;

    _preferences = await container.preferencesStore.loadDisplayPreferences();
    if (_preferences.weather.workplacePlace == null &&
        _preferences.commute.selectedCampus != null) {
      _preferences.weather.workplacePlace =
          _preferences.commute.selectedCampus!.weatherPlace;
      unawaited(container.preferencesStore.saveDisplayPreferences(_preferences));
    }
    _isShowingOnboarding = !_preferences.hasCompletedOnboarding;
    _savedLoginServices = await container.localCredentialStore.savedServices();
    _notify();

    await _loadCachedSnapshots();
    await _restoreSessionStates();
    await _startDeepLinkListener();
    await refreshDeviceCalendars();
    _notificationAuthGranted =
        await container.notificationManager.checkAuthorizationStatus();
    await refreshCacheByteCount();
    _notify();
    await syncHomeWidgets();

    unawaited(scheduleBackgroundRefreshIfNeeded());
    syncNotificationSchedules();
    _rescheduleForegroundTAMTimer();

    if (!_isOffline) {
      await refreshAll(manual: false);
      if (container.enablePlatformChannels) {
        unawaited(checkForAppUpdate(manual: false));
      }
    }
  }

  Future<int> refreshCacheByteCount() async {
    _cacheByteCount = await container.cacheStore.totalByteCount();
    _notify();
    return _cacheByteCount;
  }

  Future<void> _loadCachedSnapshots() async {
    if (_preferences.weather.workplacePlace == null &&
        _preferences.commute.selectedCampus != null) {
      _preferences.weather.workplacePlace =
          _preferences.commute.selectedCampus!.weatherPlace;
    }

    final cachedExtranet = await container.cacheStore.loadExtranetSnapshot();
    if (cachedExtranet != null) {
      _extranetSnapshot = cachedExtranet.payload;
      _extranetSync = _extranetSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedExtranet.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedMoodle = await container.cacheStore.load<MoodleSnapshot>(
      AppCacheKey.moodleSnapshot,
      (raw) => MoodleSnapshot.fromJson(raw as Map<String, dynamic>?),
    );
    if (cachedMoodle != null) {
      _moodleSnapshot = cachedMoodle.payload;
      _moodleSync = _moodleSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedMoodle.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedICS = await container.cacheStore.load<List<ICSEvent>>(
      AppCacheKey.icsEvents,
      _decodeICSEvents,
    );
    if (cachedICS != null) {
      _icsEvents = cachedICS.payload;
      _icsSync = _icsSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedICS.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedTAM = await container.cacheStore.load<List<ICSEvent>>(
      AppCacheKey.tamEvents,
      _decodeICSEvents,
    );
    if (cachedTAM != null) {
      _tamStundenplanEvents = cachedTAM.payload;
      _tamSync = _tamSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedTAM.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedTAMGrades =
        await container.cacheStore.load<List<ExtranetGrade>>(
      AppCacheKey.tamImportedGrades,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => ExtranetGrade.fromJson(g, fromExtranetApi: false))
          .toList(),
    );
    if (cachedTAMGrades != null) {
      _tamImportedGrades = cachedTAMGrades.payload;
      if (_tamSync.lastSyncedAt == null) {
        _tamSync = _tamSync.copyWith(
          freshness: SyncStatus.evaluateFreshness(
            syncedAt: cachedTAMGrades.syncedAt,
            isFromCache: true,
          ),
        );
      }
    }

    final cachedFeeds =
        await container.cacheStore.load<Map<String, List<ICSEvent>>>(
      AppCacheKey.outlookFeedEvents,
      (raw) {
        final map = raw as Map<String, dynamic>? ?? const {};
        return map.map(
          (key, value) => MapEntry(key, _decodeICSEvents(value)),
        );
      },
    );
    if (cachedFeeds != null) {
      _outlookFeedEventsByID = cachedFeeds.payload;
      _outlookSync = _outlookSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedFeeds.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedOutlookWeb =
        await container.cacheStore.load<Map<String, List<ICSEvent>>>(
      _outlookWebEventsCacheKey,
      (raw) {
        final map = raw as Map<String, dynamic>? ?? const {};
        return map.map(
          (key, value) => MapEntry(key, _decodeICSEvents(value)),
        );
      },
    );
    if (cachedOutlookWeb != null) {
      _outlookCalendarEventsByID = cachedOutlookWeb.payload;
      if (_outlookSync.lastSyncedAt == null) {
        _outlookSync = _outlookSync.copyWith(
          freshness: SyncStatus.evaluateFreshness(
            syncedAt: cachedOutlookWeb.syncedAt,
            isFromCache: true,
          ),
        );
      }
    }

    final cachedSBB = await container.cacheStore.load<List<SBBConnection>>(
      AppCacheKey.sbbConnections,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SBBConnection.fromJson)
          .toList(),
    );
    if (cachedSBB != null) {
      _sbbConnections = cachedSBB.payload;
      _sbbSync = _sbbSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedSBB.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedHomeWeather =
        await container.cacheStore.load<WeatherSnapshot>(
      AppCacheKey.homeWeather,
      (raw) => WeatherSnapshot.fromJson(raw as Map<String, dynamic>),
    );
    if (cachedHomeWeather != null) {
      _homeWeather = cachedHomeWeather.payload;
      _weatherSync = _weatherSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedHomeWeather.syncedAt,
          isFromCache: true,
        ),
      );
    }

    final cachedWorkWeather =
        await container.cacheStore.load<WeatherSnapshot>(
      AppCacheKey.workplaceWeather,
      (raw) => WeatherSnapshot.fromJson(raw as Map<String, dynamic>),
    );
    if (cachedWorkWeather != null) {
      _workplaceWeather = cachedWorkWeather.payload;
    }
    _notify();
  }

  Future<void> handleAppBecameActive() async {
    await reloadCachedSnapshotsFromBackground();
    if (!_hasBootstrapped) return;
    await refreshSystemPermissionsOnForeground();
    if (_extranetConnection.isConnected && !_isOffline) {
      final maxAge = _selectedTab == AppTab.hours
          ? const Duration(seconds: 45)
          : const Duration(minutes: 2);
      unawaited(refreshExtranetIfStale(maxAge: maxAge));
    }
  }

  Future<void> refreshSystemPermissionsOnForeground() async {
    await refreshDeviceCalendars();
    final wasGranted = _notificationAuthGranted;
    final granted =
        await container.notificationManager.checkAuthorizationStatus();
    _notificationAuthGranted = granted;
    _notify();
    if (wasGranted != granted) {
      syncNotificationSchedules();
    }
  }

  Future<void> reloadCachedSnapshotsFromBackground() async {
    final now = DateTime.now().toUtc();
    const staleThreshold = Duration(hours: 6);

    final cachedExtranet = await _loadNewerEnvelope<ExtranetDashboardSnapshot>(
      AppCacheKey.extranetSnapshot,
      (raw) => ExtranetDashboardSnapshot.fromJson(
        raw as Map<String, dynamic>?,
        fromExtranetApi: true,
      ),
      existingSync: _extranetSync,
    );
    if (cachedExtranet != null) {
      _extranetSnapshot = cachedExtranet.payload;
      _extranetSync = _extranetSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedExtranet.syncedAt,
          isFromCache: now.difference(cachedExtranet.syncedAt) > staleThreshold,
        ),
        clearLastError: true,
      );
    }

    final cachedICS = await _loadNewerEnvelope<List<ICSEvent>>(
      AppCacheKey.icsEvents,
      _decodeICSEvents,
      existingSync: _icsSync,
    );
    if (cachedICS != null) {
      _icsEvents = cachedICS.payload;
      _icsSync = _icsSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedICS.syncedAt,
          isFromCache: now.difference(cachedICS.syncedAt) > staleThreshold,
        ),
        clearLastError: true,
      );
    }

    final cachedTAM = await _loadNewerEnvelope<List<ICSEvent>>(
      AppCacheKey.tamEvents,
      _decodeICSEvents,
      existingSync: _tamSync,
    );
    if (cachedTAM != null) {
      _tamStundenplanEvents = cachedTAM.payload;
      _tamSync = _tamSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedTAM.syncedAt,
          isFromCache: now.difference(cachedTAM.syncedAt) > staleThreshold,
        ),
        clearLastError: true,
      );
    }

    final cachedTAMGrades = await _loadNewerEnvelope<List<ExtranetGrade>>(
      AppCacheKey.tamImportedGrades,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => ExtranetGrade.fromJson(g, fromExtranetApi: false))
          .toList(),
      existingSync: _tamSync,
    );
    if (cachedTAMGrades != null) {
      _tamImportedGrades = cachedTAMGrades.payload;
      _tamSync = _tamSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedTAMGrades.syncedAt,
          isFromCache:
              now.difference(cachedTAMGrades.syncedAt) > staleThreshold,
        ),
        clearLastError: true,
      );
    }

    final cachedSBB = await _loadNewerEnvelope<List<SBBConnection>>(
      AppCacheKey.sbbConnections,
      (raw) => (raw as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SBBConnection.fromJson)
          .toList(),
      existingSync: _sbbSync,
    );
    if (cachedSBB != null) {
      _sbbConnections = cachedSBB.payload;
      _sbbSync = _sbbSync.copyWith(
        freshness: SyncStatus.evaluateFreshness(
          syncedAt: cachedSBB.syncedAt,
          isFromCache: now.difference(cachedSBB.syncedAt) > staleThreshold,
        ),
        clearLastError: true,
      );
    }
    _notify();
  }

  Future<CachedEnvelope<T>?> _loadNewerEnvelope<T>(
    String key,
    T Function(dynamic) fromJson, {
    required SyncStatus existingSync,
  }) async {
    final envelope = await container.cacheStore.load<T>(key, fromJson);
    if (envelope == null) return null;
    final lastSyncedAt = existingSync.freshness.lastSyncedAt;
    if (lastSyncedAt != null && !envelope.syncedAt.isAfter(lastSyncedAt)) {
      return null;
    }
    return envelope;
  }

  Future<void> _restoreSessionStates() async {
    final token = await container.extranetAuthService.currentToken();
    if (token != null) {
      final profileName = _extranetSnapshot?.profile?.fullName;
      final label = (profileName != null && profileName.isNotEmpty)
          ? profileName
          : (token.claims?.name ??
              token.claims?.email ??
              'Extranet Account');
      _extranetConnection = PlatformConnectionState.connected(label);
    } else {
      _extranetConnection = const PlatformConnectionState.disconnected();
    }

    final session = await container.moodleAuthService.currentSession();
    if (session != null) {
      _moodleConnection = PlatformConnectionState.connected(session.displayLabel);
    } else {
      _moodleConnection = const PlatformConnectionState.disconnected();
    }
    _notify();
  }

  // MARK: - Authentication

  Future<void> beginExtranetSignIn() async {
    if (_extranetConnection.kind == PlatformConnectionKind.connecting ||
        _activeExtranetAuthRequest != null) {
      return;
    }
    final epoch = _extranetAuthEpoch;
    _extranetConnection = const PlatformConnectionState.connecting();
    _notify();

    await container.extranetAuthService.refreshRuntimeConfigIfPossible();
    if (epoch != _extranetAuthEpoch) return;

    try {
      final request = container.extranetAuthService.buildAuthorizationRequest();
      if (epoch != _extranetAuthEpoch) return;
      _activeExtranetAuthRequest = request;
      _notify();
    } catch (e) {
      if (epoch != _extranetAuthEpoch) return;
      _extranetConnection = PlatformConnectionState.error(_describeError(e));
      _notify();
    }
  }

  Future<void> handleExtranetOAuthCallback({
    String? code,
    String? state,
    Object? error,
    required ExtranetAuthorizationRequest request,
  }) async {
    _activeExtranetAuthRequest = null;

    if (error != null) {
      _isExchangingExtranetCode = false;
      _extranetConnection = PlatformConnectionState.error(_describeError(error));
      _notify();
      return;
    }

    if (code == null || code.isEmpty) {
      _isExchangingExtranetCode = false;
      _extranetConnection = PlatformConnectionState.error(
        const ExtranetAuthError.missingAuthorizationCode().errorDescription,
      );
      _notify();
      return;
    }

    _isExchangingExtranetCode = true;
    final epoch = _extranetAuthEpoch;
    _extranetConnection = const PlatformConnectionState.connecting();
    _notify();

    try {
      final token =
          await container.extranetAuthService.exchangeAuthorizationCode(
        code,
        receivedState: state,
        request: request,
      );
      if (epoch != _extranetAuthEpoch) return;
      final label =
          token.claims?.name ?? token.claims?.email ?? 'Extranet Account';
      _extranetConnection = PlatformConnectionState.connected(label);
      _notify();
      await refreshExtranet();
    } catch (e) {
      if (epoch != _extranetAuthEpoch) return;
      _extranetConnection = PlatformConnectionState.error(_describeError(e));
      _notify();
    } finally {
      _isExchangingExtranetCode = false;
    }
  }

  Future<void> cancelExtranetSignIn() async {
    _activeExtranetAuthRequest = null;
    if (!_isExchangingExtranetCode) {
      await _restoreSessionStates();
    } else {
      _notify();
    }
  }

  Future<void> handleExtranetOAuthSheetDismissed() async {
    if (_activeExtranetAuthRequest != null ||
        _isExchangingExtranetCode ||
        _extranetConnection.kind != PlatformConnectionKind.connecting) {
      return;
    }
    await _restoreSessionStates();
  }

  void beginMoodleSSOSignIn() {
    if (_isShowingMoodleSSOSheet) return;
    if (_moodleConnection.kind == PlatformConnectionKind.connecting &&
        _activeMoodleLaunchRequest == null) {
      return;
    }
    try {
      final req = container.moodleAuthService.buildLaunchUrl();
      _activeMoodleLaunchRequest = req;
      _moodleConnection = const PlatformConnectionState.connecting();
      _isShowingMoodleSSOSheet = true;
      _notify();
    } catch (e) {
      _moodleConnection = PlatformConnectionState.error(_describeError(e));
      _notify();
    }
  }

  /// Launches the active (or a fresh) Moodle SSO request in the device's
  /// default external browser so system password managers can autofill.
  Future<bool> openMoodleSSOInExternalBrowser({
    MoodleLaunchRequest? request,
  }) async {
    try {
      final req = request ??
          _activeMoodleLaunchRequest ??
          container.moodleAuthService.buildLaunchUrl();
      _activeMoodleLaunchRequest = req;
      if (!container.enablePlatformChannels) return false;
      return await launchUrl(
        req.url,
        mode: LaunchMode.externalApplication,
      );
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _startDeepLinkListener() async {
    if (!container.enablePlatformChannels) return;
    container.systemBridge.listenDeepLinks(_handleIncomingDeepLink);
    final initialLink = await container.systemBridge.getInitialDeepLink();
    if (_disposed || initialLink == null || initialLink.isEmpty) return;
    _handleIncomingDeepLink(initialLink);
  }

  void _handleIncomingDeepLink(String rawUrl) {
    handleAppDeepLink(rawUrl);
  }

  /// Routes `bbcstudent://tab/<tab>` navigation links or delegates Moodle SSO callbacks.
  bool handleAppDeepLink(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final parsed = Uri.tryParse(trimmed);
    final scheme = parsed?.scheme.toLowerCase();
    if (scheme != MoodleAuthService.urlScheme) return false;

    final host = parsed?.host.toLowerCase() ?? '';
    if (host == 'tab') {
      final seg = parsed!.pathSegments.isNotEmpty
          ? parsed.pathSegments.first.toLowerCase()
          : '';
      for (final tab in AppTab.values) {
        if (tab.name.toLowerCase() == seg) {
          _isShowingSettingsSheet = false;
          selectedTab = tab;
          return true;
        }
      }
    }

    _isShowingMoodleSSOSheet = false;
    _notify();
    unawaited(completeMoodleSSOCallbackUrl(trimmed));
    return true;
  }

  Future<void> completeMoodleSSOCallback(Object callbackUrl) async {
    final launch = _activeMoodleLaunchRequest;
    _isShowingMoodleSSOSheet = false;
    _activeMoodleLaunchRequest = null;

    if (launch == null) {
      await _restoreSessionStates();
      return;
    }

    final epoch = _moodleAuthEpoch;
    _moodleConnection = const PlatformConnectionState.connecting();
    _notify();

    try {
      final session = await container.moodleAuthService.completeSSOCallback(
        callbackUrl,
        expectedPassport: launch.passport,
      );
      if (epoch != _moodleAuthEpoch) return;
      _moodleConnection = PlatformConnectionState.connected(session.displayLabel);
      _notify();
      await refreshMoodle();
    } catch (e) {
      if (epoch != _moodleAuthEpoch) return;
      _moodleConnection = PlatformConnectionState.error(_describeError(e));
      _notify();
    }
  }

  Future<void> completeMoodleSSOCallbackUrl(String rawCallbackUrl) {
    return completeMoodleSSOCallback(rawCallbackUrl);
  }

  Future<void> cancelMoodleSSOSignIn() async {
    _isShowingMoodleSSOSheet = false;
    _activeMoodleLaunchRequest = null;
    await _restoreSessionStates();
  }

  Future<void> signInMoodleWithCredentials({
    required String username,
    required String password,
  }) async {
    if (_moodleConnection.kind == PlatformConnectionKind.connecting) return;
    final epoch = _moodleAuthEpoch;
    _moodleConnection = const PlatformConnectionState.connecting();
    _notify();

    try {
      final session = await container.moodleAuthService.signInWithCredentials(
        username: username,
        password: password,
      );
      if (epoch != _moodleAuthEpoch) return;
      _moodleConnection = PlatformConnectionState.connected(session.displayLabel);
      _notify();
      await saveLocalLoginCredential(
        LoginServiceKind.moodle,
        username: username,
        password: password,
      );
      await refreshMoodle();
    } catch (e) {
      if (epoch != _moodleAuthEpoch) return;
      _moodleConnection = PlatformConnectionState.error(_describeError(e));
      _notify();
    }
  }

  Future<void> logoutExtranet() async {
    _extranetAuthEpoch++;
    _isExchangingExtranetCode = false;
    _activeExtranetAuthRequest = null;
    await container.extranetAuthService.logout();
    await deleteLocalLoginCredential(LoginServiceKind.extranet);
    _extranetConnection = const PlatformConnectionState.disconnected();
    _extranetSnapshot = null;
    _extranetSync = const SyncStatus();
    await container.cacheStore.remove(AppCacheKey.extranetSnapshot);
    await refreshCacheByteCount();
  }

  Future<void> logoutMoodle() async {
    _moodleAuthEpoch++;
    _isShowingMoodleSSOSheet = false;
    _activeMoodleLaunchRequest = null;
    await container.moodleAuthService.logout();
    await deleteLocalLoginCredential(LoginServiceKind.moodle);
    _moodleConnection = const PlatformConnectionState.disconnected();
    _moodleSnapshot = null;
    _moodleSync = const SyncStatus();
    await container.cacheStore.remove(AppCacheKey.moodleSnapshot);
    await refreshCacheByteCount();
  }

  Future<void> logoutAll() async {
    await logoutExtranet();
    await logoutMoodle();
    await clearLocalCache();
  }

  // MARK: - Synchronization

  static bool _isWithinCooldown(SyncStatus status, Duration cooldown) {
    final last = status.lastSyncedAt;
    if (last == null) return false;
    final age = DateTime.now().toUtc().difference(last.toUtc());
    return !age.isNegative && age < cooldown;
  }

  Future<void> refreshAll({bool manual = false}) async {
    await refreshDeviceCalendars();

    final tasks = <Future<void>>[];
    if (_extranetConnection.isConnected &&
        (manual ||
            !_isWithinCooldown(_extranetSync, const Duration(seconds: 60)))) {
      tasks.add(refreshExtranet());
    }
    if (_moodleConnection.isConnected &&
        (manual ||
            !_isWithinCooldown(_moodleSync, const Duration(minutes: 3)))) {
      tasks.add(refreshMoodle());
    }
    if (_preferences.icsTimetableURL.trim().isNotEmpty &&
        (manual ||
            !_isWithinCooldown(_icsSync, const Duration(minutes: 3)))) {
      tasks.add(refreshICS());
    }
    if ((_preferences.tam.stundenplanICSURL.isNotEmpty ||
            _preferences.tam.vocationalICSURL.isNotEmpty) &&
        (manual ||
            !_isWithinCooldown(_tamSync, const Duration(minutes: 3)))) {
      tasks.add(refreshTAMStundenplan());
    }
    if (_preferences.outlookCalendarFeeds.any(
          (f) => f.isEnabled && f.url.trim().isNotEmpty,
        ) &&
        (manual ||
            !_isWithinCooldown(_outlookSync, const Duration(minutes: 3)))) {
      tasks.add(refreshOutlookFeeds());
    }
    if (_preferences.commute.mode == CommuteMode.sbbAPI &&
        _preferences.commute.hasConfiguredRoute &&
        (manual ||
            !_isWithinCooldown(_sbbSync, const Duration(seconds: 60)))) {
      tasks.add(refreshSBBConnections());
    }
    if ((_preferences.weather.homePlace != null ||
            _preferences.weather.workplacePlace != null) &&
        (manual ||
            !_isWithinCooldown(_weatherSync, const Duration(minutes: 5)))) {
      tasks.add(refreshWeather());
    }

    await Future.wait(tasks);
    syncNotificationSchedules();
    await syncHomeWidgets();
  }

  Future<void> refreshExtranetIfStale({
    Duration maxAge = const Duration(minutes: 2),
  }) async {
    if (_disposed || !_extranetConnection.isConnected || _isOffline) return;
    if (_isWithinCooldown(_extranetSync, maxAge)) return;
    await refreshExtranet();
  }

  Future<void> refreshExtranet() {
    final active = _extranetRefreshFuture;
    if (active != null) return active;
    final future = _refreshExtranetImpl().whenComplete(() {
      _extranetRefreshFuture = null;
    });
    _extranetRefreshFuture = future;
    return future;
  }

  Future<void> _refreshExtranetImpl() async {
    final epoch = _extranetAuthEpoch;
    if (await container.extranetAuthService.currentToken() == null) {
      if (epoch != _extranetAuthEpoch) return;
      _extranetConnection = const PlatformConnectionState.disconnected();
      _notify();
      return;
    }
    if (epoch != _extranetAuthEpoch) return;
    if (_isOffline) {
      _extranetSync = _extranetSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    _extranetSync = _extranetSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    try {
      final previousSnapshot = _extranetSnapshot;
      final snapshot = await container.extranetService.fetchSnapshot();
      if (epoch != _extranetAuthEpoch ||
          await container.extranetAuthService.currentToken() == null) {
        return;
      }

      final now = DateTime.now().toUtc();
      _extranetSnapshot = snapshot;
      _extranetSync = _extranetSync.copyWith(
        freshness: DataFreshness.fresh(now),
        isSyncing: false,
      );

      final fullName = snapshot.profile?.fullName;
      if (fullName != null && fullName.isNotEmpty) {
        _extranetConnection = PlatformConnectionState.connected(fullName);
      }
      _notify();

      try {
        await container.cacheStore.saveExtranetSnapshot(snapshot, syncedAt: now);
        await refreshCacheByteCount();
      } catch (_) {
        // Local disk cache is best-effort; never fail live Extranet UI refresh.
      }

      final payloads = SyncChangeDetector.detectExtranetChanges(
        previous: previousSnapshot,
        current: snapshot,
        preferences: _preferences.notifications,
        language: _preferences.language,
      );
      await _scheduleDetectedNotificationsIfEnabled(payloads);
    } on HttpError catch (e) {
      if (epoch != _extranetAuthEpoch) return;
      if (e.kind == HttpErrorKind.unauthorized) {
        _extranetConnection = const PlatformConnectionState.sessionExpired();
        _extranetSync = _extranetSync.copyWith(
          isSyncing: false,
          lastError: 'Extranet session expired. Please sign in again.',
        );
      } else {
        _extranetSync = _extranetSync.copyWith(
          isSyncing: false,
          lastError: e.errorDescription,
        );
      }
      _notify();
    } on ExtranetAuthError catch (e) {
      if (epoch != _extranetAuthEpoch) return;
      if (e.kind == ExtranetAuthErrorKind.missingRefreshToken) {
        _extranetConnection = const PlatformConnectionState.sessionExpired();
      }
      _extranetSync = _extranetSync.copyWith(
        isSyncing: false,
        lastError: e.errorDescription,
      );
      _notify();
    } catch (e) {
      if (epoch != _extranetAuthEpoch) return;
      _extranetSync = _extranetSync.copyWith(
        isSyncing: false,
        lastError: _describeError(e),
      );
      _notify();
    }
  }

  Future<void> refreshMoodle() {
    final active = _moodleRefreshFuture;
    if (active != null) return active;
    final future = _refreshMoodleImpl().whenComplete(() {
      _moodleRefreshFuture = null;
    });
    _moodleRefreshFuture = future;
    return future;
  }

  Future<void> _refreshMoodleImpl() async {
    final epoch = _moodleAuthEpoch;
    if (await container.moodleAuthService.currentSession() == null) {
      _moodleConnection = const PlatformConnectionState.disconnected();
      _notify();
      return;
    }
    if (_isOffline) {
      _moodleSync = _moodleSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    _moodleSync = _moodleSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    try {
      final existingContents =
          _moodleSnapshot?.courseContentsByID ?? const <int, List<MoodleCourseSection>>{};
      final snapshot = await container.moodleService.fetchSnapshot(
        existingContents: existingContents,
      );
      if (epoch != _moodleAuthEpoch ||
          await container.moodleAuthService.currentSession() == null) {
        return;
      }

      final now = DateTime.now().toUtc();
      _moodleSnapshot = snapshot;
      _moodleSync = _moodleSync.copyWith(
        freshness: DataFreshness.fresh(now),
        isSyncing: false,
      );

      final fullName = snapshot.siteInfo?.fullName;
      if (fullName != null && fullName.isNotEmpty) {
        _moodleConnection = PlatformConnectionState.connected(fullName);
      }
      _notify();

      await container.cacheStore.save<MoodleSnapshot>(
        AppCacheKey.moodleSnapshot,
        snapshot,
        (s) => s.toJson(),
        syncedAt: now,
      );
      await refreshCacheByteCount();
    } on HttpError catch (e) {
      if (epoch != _moodleAuthEpoch) return;
      if (e.kind == HttpErrorKind.unauthorized) {
        _moodleConnection = const PlatformConnectionState.sessionExpired();
        _moodleSync = _moodleSync.copyWith(
          isSyncing: false,
          lastError: 'Moodle session expired. Please sign in again.',
        );
      } else {
        _moodleSync = _moodleSync.copyWith(
          isSyncing: false,
          lastError: e.errorDescription,
        );
      }
      _notify();
    } catch (e) {
      if (epoch != _moodleAuthEpoch) return;
      _moodleSync = _moodleSync.copyWith(
        isSyncing: false,
        lastError: _describeError(e),
      );
      _notify();
    }
  }

  Future<void> refreshICS() {
    final active = _icsRefreshFuture;
    if (active != null) return active;
    final future = _refreshICSImpl().whenComplete(() {
      _icsRefreshFuture = null;
    });
    _icsRefreshFuture = future;
    return future;
  }

  Future<void> _refreshICSImpl() async {
    final urlText = _preferences.icsTimetableURL.trim();
    if (urlText.isEmpty) {
      _icsSyncEpoch++;
      _icsEvents = const [];
      _icsSync = const SyncStatus();
      _notify();
      await container.cacheStore.remove(AppCacheKey.icsEvents);
      await refreshCacheByteCount();
      return;
    }
    if (_isOffline) {
      _icsSync = _icsSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    final epoch = _icsSyncEpoch;
    _icsSync = _icsSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    try {
      final previousEvents = _icsEvents;
      final events = await container.icsFeedService.fetchEvents(urlText);
      if (epoch != _icsSyncEpoch) return;

      final now = DateTime.now().toUtc();
      _icsEvents = events;
      _icsSync = _icsSync.copyWith(
        freshness: DataFreshness.fresh(now),
        isSyncing: false,
      );
      _notify();

      await container.cacheStore.save<List<ICSEvent>>(
        AppCacheKey.icsEvents,
        events,
        (list) => list.map((e) => e.toJson()).toList(),
        syncedAt: now,
      );
      await refreshCacheByteCount();

      final payloads = SyncChangeDetector.detectCancelledLessons(
        previous: previousEvents,
        current: events,
        schoolWeekdays: _preferences.schoolWeekdays,
        preferences: _preferences.notifications,
        language: _preferences.language,
        minDate: ZurichTime.startOfDayUtc(now),
      );
      await _scheduleDetectedNotificationsIfEnabled(payloads);
    } catch (e) {
      if (epoch != _icsSyncEpoch) return;
      _icsSync = _icsSync.copyWith(
        isSyncing: false,
        lastError: _describeError(e),
      );
      _notify();
    }
  }

  Future<void> refreshTAMStundenplan() {
    final active = _tamStundenplanRefreshFuture;
    if (active != null) return active;
    final future = _refreshTAMStundenplanImpl().whenComplete(() {
      _tamStundenplanRefreshFuture = null;
    });
    _tamStundenplanRefreshFuture = future;
    return future;
  }

  Future<void> _refreshTAMStundenplanImpl() async {
    final feeds = <(String slug, String url, bool vocational)>[
      (_preferences.tam.schoolSlug, _preferences.tam.stundenplanICSURL, false),
      (
        _preferences.tam.vocationalSchoolSlug,
        _preferences.tam.vocationalICSURL,
        true
      ),
    ].where((f) => f.$2.trim().isNotEmpty).toList();

    if (feeds.isEmpty) return;
    if (_isOffline) {
      _tamSync = _tamSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    final epoch = _tamSyncEpoch;
    _tamSync = _tamSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    try {
      final previousEvents = _tamStundenplanEvents;
      final events = List<ICSEvent>.from(_tamStundenplanEvents);
      for (final (slug, url, vocational) in feeds) {
        final fetched = await container.tamIntranetService.fetchStundenplan(url);
        final prefix = 'tam-${vocational ? 'vocational' : 'bms'}-$slug-';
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
      }
      if (epoch != _tamSyncEpoch) return;

      final now = DateTime.now().toUtc();
      _tamStundenplanEvents = events;
      _tamSync = _tamSync.copyWith(
        freshness: DataFreshness.fresh(now),
        isSyncing: false,
      );
      _notify();

      await container.cacheStore.save<List<ICSEvent>>(
        AppCacheKey.tamEvents,
        events,
        (list) => list.map((e) => e.toJson()).toList(),
        syncedAt: now,
      );
      await refreshCacheByteCount();

      final payloads = SyncChangeDetector.detectCancelledLessons(
        previous: previousEvents,
        current: events,
        schoolWeekdays: _preferences.schoolWeekdays,
        preferences: _preferences.notifications,
        language: _preferences.language,
        minDate: ZurichTime.startOfDayUtc(now),
      );
      await _scheduleDetectedNotificationsIfEnabled(payloads);
    } catch (e) {
      if (epoch != _tamSyncEpoch) return;
      _tamSync = _tamSync.copyWith(
        isSyncing: false,
        lastError: _describeError(e),
      );
      _notify();
    }
  }

  Future<List<MoodleCourseSection>> loadCourseContents(
    int courseID, {
    bool forceRefresh = false,
  }) async {
    final cached = _moodleSnapshot?.courseContentsByID[courseID];
    if (!forceRefresh && cached != null && cached.isNotEmpty) {
      return cached;
    }

    final epoch = _moodleAuthEpoch;
    final sections = await container.moodleService.fetchCourseContents(courseID);
    if (epoch != _moodleAuthEpoch ||
        await container.moodleAuthService.currentSession() == null) {
      return sections;
    }

    final current = _moodleSnapshot;
    if (current != null) {
      final updatedContents =
          Map<int, List<MoodleCourseSection>>.from(current.courseContentsByID);
      updatedContents[courseID] = sections;
      final updatedSnapshot = MoodleSnapshot(
        siteInfo: current.siteInfo,
        courses: current.courses,
        assignments: current.assignments,
        announcements: current.announcements,
        calendarEvents: current.calendarEvents,
        courseGrades: current.courseGrades,
        courseContentsByID: updatedContents,
        partialWarnings: current.partialWarnings,
      );
      _moodleSnapshot = updatedSnapshot;
      _notify();

      await container.cacheStore.save<MoodleSnapshot>(
        AppCacheKey.moodleSnapshot,
        updatedSnapshot,
        (s) => s.toJson(),
        syncedAt: _moodleSync.lastSyncedAt ?? DateTime.now().toUtc(),
      );
    }
    return sections;
  }

  Future<File> downloadMoodleResource(
    MoodleModuleContent content, {
    bool openAfterDownload = true,
  }) async {
    final file = await container.moodleService.downloadResource(content);
    if (openAfterDownload) {
      await container.systemBridge.openFile(
        path: file.path,
        mimeType: content.mimeType,
      );
    }
    return file;
  }

  // MARK: - Preferences & Cache Management

  void updatePreferences(void Function(DisplayPreferences prefs) update) {
    final copy = _preferences.copyWith();
    update(copy);
    _preferences = copy;
    _notify();
    _prefsSaveQueue = _prefsSaveQueue
        .catchError((_) {})
        .then((_) => container.preferencesStore.saveDisplayPreferences(copy))
        .catchError((_) {});
  }

  void setSurfaceStyle(AppSurfaceStyle style) {
    if (_preferences.surfaceStyle == style) return;
    updatePreferences((prefs) {
      prefs.surfaceStyle = style;
    });
  }

  String buildLocalDataExportJson() {
    final payload = <String, dynamic>{
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'appVersion': AppVersion.versionName,
      'preferences': _preferences.toJson(),
      'extranetSnapshot': _extranetSnapshot?.toJson(),
      'moodleSnapshot': _moodleSnapshot?.toJson(),
      'icsEvents': _icsEvents.map((e) => e.toJson()).toList(),
      'tamStundenplanEvents':
          _tamStundenplanEvents.map((e) => e.toJson()).toList(),
      'tamImportedGrades': _tamImportedGrades.map((g) => g.toJson()).toList(),
      'outlookFeedEvents': _outlookFeedEventsByID.map(
        (key, events) => MapEntry(
          key,
          events.map((e) => e.toJson()).toList(),
        ),
      ),
      'outlookCalendarEvents': _outlookCalendarEventsByID.map(
        (key, events) => MapEntry(
          key,
          events.map((e) => e.toJson()).toList(),
        ),
      ),
      'sbbConnections': _sbbConnections.map((c) => c.toJson()).toList(),
      'homeWeather': _homeWeather?.toJson(),
      'workplaceWeather': _workplaceWeather?.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<String> exportAllLocalDataAsJson() async {
    final z = ZurichTime.toZurich(DateTime.now());
    String two(int value) => value.toString().padLeft(2, '0');
    final fileName =
        'bbcstudent-data-${z.year}${two(z.month)}${two(z.day)}-${two(z.hour)}${two(z.minute)}.json';
    final jsonText = buildLocalDataExportJson();

    final nativePath = await container.systemBridge.saveJsonExport(
      fileName: fileName,
      content: jsonText,
    );
    if (nativePath != null && nativePath.trim().isNotEmpty) {
      return nativePath.trim();
    }

    if (container.enablePlatformChannels) {
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        final file = File('${docsDir.path}${Platform.pathSeparator}$fileName');
        await file.writeAsString(jsonText, flush: true);
        return file.path;
      } on MissingPluginException {
        // Fall through to temp/filename fallback.
      } on PlatformException {
        // Fall through to temp/filename fallback.
      } catch (_) {
        // Fall through to temp/filename fallback.
      }

      try {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}${Platform.pathSeparator}$fileName');
        await file.writeAsString(jsonText, flush: true);
        return file.path;
      } on MissingPluginException {
        // Fall through to system temp/filename fallback.
      } on PlatformException {
        // Fall through to system temp/filename fallback.
      } catch (_) {
        // Fall through to system temp/filename fallback.
      }
    }

    try {
      final file =
          File('${Directory.systemTemp.path}${Platform.pathSeparator}$fileName');
      await file.writeAsString(jsonText, flush: true);
      return file.path;
    } catch (_) {
      return fileName;
    }
  }

  Future<void> clearLocalCache() async {
    await container.cacheStore.clearAll();
    if (!_extranetConnection.isConnected) {
      _extranetSnapshot = null;
      _extranetSync = const SyncStatus();
    }
    if (!_moodleConnection.isConnected) {
      _moodleSnapshot = null;
      _moodleSync = const SyncStatus();
    }
    _icsEvents = const [];
    _icsSync = const SyncStatus();
    _tamStundenplanEvents = const [];
    _tamImportedGrades = const [];
    _tamSync = const SyncStatus();
    _outlookFeedEventsByID = const {};
    _outlookCalendarEventsByID = const {};
    _outlookSync = const SyncStatus();
    _sbbConnections = const [];
    _sbbSync = const SyncStatus();
    _homeWeather = null;
    _workplaceWeather = null;
    _weatherSync = const SyncStatus();
    _cacheByteCount = 0;
    _notify();
  }

  // MARK: - Device & Outlook Calendars

  Future<void> requestDeviceCalendarAccess() async {
    try {
      await container.deviceCalendarService.requestAccess();
    } catch (e) {
      _outlookSync = _outlookSync.copyWith(lastError: _describeError(e));
      _notify();
    }
    await refreshDeviceCalendars();
  }

  Future<void> refreshDeviceCalendars() async {
    final status =
        await container.deviceCalendarService.getAuthorizationStatus();
    _deviceCalendarAuthStatus = status;

    if (status != DeviceCalendarAuthStatus.granted) {
      _availableDeviceCalendars = const [];
      _deviceCalendarEvents = const [];
      _notify();
      return;
    }

    final calendars =
        await container.deviceCalendarService.availableCalendars();
    _availableDeviceCalendars = calendars;

    if (!_preferences.hasConfiguredDeviceCalendars) {
      updatePreferences((prefs) {
        prefs.hasConfiguredDeviceCalendars = true;
      });
    }

    final selectedIDs = _preferences.selectedDeviceCalendarIDs.toSet();
    _deviceCalendarEvents = await container.deviceCalendarService.fetchEvents(
      calendarIDs: selectedIDs,
    );
    _notify();
  }

  Future<void> toggleDeviceCalendar(String id) async {
    updatePreferences((prefs) {
      prefs.hasConfiguredDeviceCalendars = true;
      if (prefs.selectedDeviceCalendarIDs.contains(id)) {
        prefs.selectedDeviceCalendarIDs.removeWhere((e) => e == id);
      } else {
        prefs.selectedDeviceCalendarIDs.add(id);
      }
    });
    await refreshDeviceCalendars();
  }

  Future<void> refreshOutlookFeeds() async {
    final enabledFeeds = _preferences.outlookCalendarFeeds
        .where((f) => f.isEnabled && f.url.trim().isNotEmpty)
        .toList();
    if (enabledFeeds.isEmpty) {
      _outlookSyncEpoch++;
      _outlookFeedEventsByID = const {};
      _outlookSync = const SyncStatus();
      _notify();
      await container.cacheStore.remove(AppCacheKey.outlookFeedEvents);
      await refreshCacheByteCount();
      return;
    }
    if (_isOffline) {
      _outlookSync = _outlookSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    final epoch = _outlookSyncEpoch;
    _outlookSync = _outlookSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    final updated = <String, List<ICSEvent>>{};
    String? firstError;
    for (final feed in enabledFeeds) {
      try {
        updated[feed.id] =
            await container.icsFeedService.fetchEvents(feed.url);
      } catch (e) {
        firstError ??= '${feed.name}: ${_describeError(e)}';
      }
    }

    if (epoch != _outlookSyncEpoch) return;
    _outlookFeedEventsByID = updated;
    final now = DateTime.now().toUtc();
    _outlookSync = _outlookSync.copyWith(
      isSyncing: false,
      lastError: firstError,
      clearLastError: firstError == null,
      freshness: updated.isNotEmpty ? DataFreshness.fresh(now) : null,
    );
    _notify();

    if (updated.isNotEmpty) {
      await container.cacheStore.save<Map<String, List<ICSEvent>>>(
        AppCacheKey.outlookFeedEvents,
        updated,
        (map) => map.map(
          (k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()),
        ),
        syncedAt: now,
      );
      await refreshCacheByteCount();
    }
  }

  void openOutlookLoginSheet({bool autoSyncSelected = false}) {
    _outlookAutoSyncSelected = autoSyncSelected;
    _isShowingOutlookSheet = true;
    _notify();
  }

  void dismissOutlookLoginSheet() {
    if (!_isShowingOutlookSheet && !_outlookAutoSyncSelected) return;
    _outlookAutoSyncSelected = false;
    _isShowingOutlookSheet = false;
    _notify();
  }

  Future<void> applyOutlookSelection({
    required String accountEmail,
    required List<OutlookCalendarChoice> calendars,
    required Map<String, List<ICSEvent>> eventsByCalendarId,
  }) async {
    final now = DateTime.now().toUtc();
    final selectedIds =
        calendars.where((c) => c.isSelected).map((c) => c.id).toSet();
    final filteredEvents = <String, List<ICSEvent>>{};
    eventsByCalendarId.forEach((id, events) {
      if (selectedIds.contains(id)) {
        filteredEvents[id] = events;
      }
    });

    _outlookCalendarEventsByID = filteredEvents;
    updatePreferences((prefs) {
      prefs.isOutlookConnected = true;
      prefs.outlookAccountEmail = accountEmail.trim();
      prefs.outlookCalendars =
          calendars.map((c) => c.copyWith()).toList();
    });

    if (filteredEvents.isNotEmpty) {
      await container.cacheStore.save<Map<String, List<ICSEvent>>>(
        _outlookWebEventsCacheKey,
        filteredEvents,
        (map) => map.map(
          (k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()),
        ),
        syncedAt: now,
      );
    } else {
      await container.cacheStore.remove(_outlookWebEventsCacheKey);
    }

    _outlookSync = _outlookSync.copyWith(
      freshness: DataFreshness.fresh(now),
      clearLastError: true,
    );
    _notify();
    await refreshCacheByteCount();
  }

  Future<void> toggleOutlookCalendarChoice(String id) async {
    final now = DateTime.now().toUtc();
    var becameSelected = false;
    updatePreferences((prefs) {
      final idx = prefs.outlookCalendars.indexWhere((c) => c.id == id);
      if (idx < 0) return;
      final next = !prefs.outlookCalendars[idx].isSelected;
      prefs.outlookCalendars[idx].isSelected = next;
      becameSelected = next;
    });

    if (!becameSelected) {
      final updated = Map<String, List<ICSEvent>>.from(_outlookCalendarEventsByID)
        ..remove(id);
      _outlookCalendarEventsByID = updated;
      if (updated.isNotEmpty) {
        await container.cacheStore.save<Map<String, List<ICSEvent>>>(
          _outlookWebEventsCacheKey,
          updated,
          (map) => map.map(
            (k, v) => MapEntry(k, v.map((e) => e.toJson()).toList()),
          ),
          syncedAt: now,
        );
      } else {
        await container.cacheStore.remove(_outlookWebEventsCacheKey);
      }
      _notify();
      await refreshCacheByteCount();
    } else if ((_outlookCalendarEventsByID[id] ?? const []).isEmpty &&
        _preferences.isOutlookConnected) {
      openOutlookLoginSheet(autoSyncSelected: true);
    }
  }

  Future<void> refreshOutlookCalendars({bool interactive = false}) async {
    await refreshOutlookFeeds();
    final selectedIds = _preferences.outlookCalendars
        .where((c) => c.isSelected)
        .map((c) => c.id)
        .toSet();
    final pruned = <String, List<ICSEvent>>{};
    _outlookCalendarEventsByID.forEach((id, events) {
      if (selectedIds.contains(id)) {
        pruned[id] = events;
      }
    });
    _outlookCalendarEventsByID = pruned;
    _notify();

    if (interactive &&
        _preferences.isOutlookConnected &&
        selectedIds.isNotEmpty) {
      openOutlookLoginSheet(autoSyncSelected: true);
    }
  }

  Future<void> disconnectOutlook() async {
    _outlookSyncEpoch++;
    _outlookAutoSyncSelected = false;
    _isShowingOutlookSheet = false;
    await container.systemBridge.clearIsolatedWebViewProfile(
      profileName: OutlookCalendarService.webProfileName,
      domains: const [
        'office.com',
        'microsoftonline.com',
        'live.com',
        'outlook.com',
      ],
    );
    await deleteLocalLoginCredential(LoginServiceKind.outlook);
    _outlookCalendarEventsByID = const {};
    await container.cacheStore.remove(_outlookWebEventsCacheKey);
    updatePreferences((prefs) {
      prefs.isOutlookConnected = false;
      prefs.outlookAccountEmail = '';
      prefs.outlookCalendars = [];
    });
    _outlookSync = const SyncStatus();
    _notify();
    await refreshCacheByteCount();
  }

  // MARK: - Local Encrypted Credential Store & Grade Source Settings

  Future<SavedLoginCredential?> loadLocalLoginCredential(
    LoginServiceKind kind,
  ) {
    return container.localCredentialStore.load(kind);
  }

  Future<void> saveLocalLoginCredential(
    LoginServiceKind kind, {
    required String username,
    required String password,
  }) async {
    final trimmedUser = username.trim();
    if (trimmedUser.isEmpty || password.isEmpty) return;
    await container.localCredentialStore.save(
      kind,
      SavedLoginCredential(username: trimmedUser, password: password),
    );
    _savedLoginServices = await container.localCredentialStore.savedServices();
    _notify();
  }

  Future<void> deleteLocalLoginCredential(LoginServiceKind kind) async {
    await container.localCredentialStore.delete(kind);
    _savedLoginServices = await container.localCredentialStore.savedServices();
    _notify();
  }

  Future<void> clearAllSavedLogins() async {
    await container.localCredentialStore.clearAll();
    _savedLoginServices = const {};
    _notify();
  }

  void setUseTamGradesForBms(bool enabled) {
    if (_preferences.useTamGradesForBms == enabled) return;
    updatePreferences((prefs) {
      prefs.useTamGradesForBms = enabled;
    });
  }

  void setUseTamGradesForBerufsschule(bool enabled) {
    if (_preferences.useTamGradesForBerufsschule == enabled) return;
    updatePreferences((prefs) {
      prefs.useTamGradesForBerufsschule = enabled;
    });
  }

  void setEnableTamToExtranetAutoTransfer(bool enabled) {
    if (_preferences.enableTamToExtranetAutoTransfer == enabled) return;
    updatePreferences((prefs) {
      prefs.enableTamToExtranetAutoTransfer = enabled;
    });
  }

  void setTamBackgroundSyncIntervalMinutes(int minutes) {
    final normalized = DisplayPreferences.normalizeTamSyncInterval(minutes);
    if (_preferences.tamBackgroundSyncIntervalMinutes == normalized) return;
    updatePreferences((prefs) {
      prefs.tamBackgroundSyncIntervalMinutes = normalized;
    });
    syncNotificationSchedules();
    _rescheduleForegroundTAMTimer();
  }

  // MARK: - SBB Public Transport

  Future<List<SBBStation>> searchSBBStations(String query) async {
    if (_isOffline) return const [];
    try {
      return await container.sbbTransportService.searchStations(query);
    } catch (_) {
      return const [];
    }
  }

  Future<void> refreshSBBConnections() {
    final active = _sbbRefreshFuture;
    if (active != null) return active;
    final future = _refreshSBBConnectionsImpl().whenComplete(() {
      _sbbRefreshFuture = null;
    });
    _sbbRefreshFuture = future;
    return future;
  }

  Future<void> _refreshSBBConnectionsImpl() async {
    final commute = _preferences.commute;
    if (commute.mode != CommuteMode.sbbAPI ||
        !commute.hasConfiguredRoute ||
        !commute.hasAnyPeriodEnabled) {
      _sbbSyncEpoch++;
      _sbbConnections = const [];
      _notify();
      return;
    }
    if (_isOffline) {
      _sbbSync = _sbbSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    final epoch = _sbbSyncEpoch;
    _sbbSync = _sbbSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    try {
      final previousConnections = _sbbConnections;
      final connections = await container.sbbTransportService.fetchConnections(
        from: commute.activeFromStation,
        to: commute.activeToStation,
        time: commute.activeQueryTime,
        isArrivalTime: commute.activeQueryIsArrival,
        limit: 5,
      );
      if (epoch != _sbbSyncEpoch) return;

      final now = DateTime.now().toUtc();
      _sbbConnections = connections;
      _sbbSync = _sbbSync.copyWith(
        freshness: DataFreshness.fresh(now),
        isSyncing: false,
      );
      _notify();

      await container.cacheStore.save<List<SBBConnection>>(
        AppCacheKey.sbbConnections,
        connections,
        (list) => list.map((c) => c.toJson()).toList(),
        syncedAt: now,
      );
      await refreshCacheByteCount();

      final payloads = SyncChangeDetector.detectSBBDisruptions(
        previous: previousConnections,
        current: connections,
        preferences: _preferences.notifications,
        language: _preferences.language,
      );
      await _scheduleDetectedNotificationsIfEnabled(payloads);
    } catch (e) {
      if (epoch != _sbbSyncEpoch) return;
      _sbbSync = _sbbSync.copyWith(
        isSyncing: false,
        lastError: _describeError(e),
      );
      _notify();
    }
  }

  void swapCommuteDirection() {
    if (!_preferences.commute.hasBothPeriodsEnabled) return;
    updatePreferences((prefs) {
      prefs.commute.reverseDirection = !prefs.commute.reverseDirection;
    });
    unawaited(refreshSBBConnections());
  }

  void setCommutePeriod(CommuteLegPeriod period) {
    final commute = _preferences.commute;
    if (period == CommuteLegPeriod.evening &&
        !commute.useEveningDepartureTime &&
        commute.useMorningArrivalTime) {
      return;
    }
    if (period == CommuteLegPeriod.morning &&
        !commute.useMorningArrivalTime &&
        commute.useEveningDepartureTime) {
      return;
    }
    if (commute.effectiveActivePeriod == period) return;
    updatePreferences((prefs) {
      prefs.commute.activePeriod = period;
    });
    unawaited(refreshSBBConnections());
  }

  void selectBBCCampus(BBCCampus campus) {
    updatePreferences((prefs) {
      prefs.commute.selectedCampus = campus;
      prefs.commute.workplaceStation = campus.nearestSBBStation;
      prefs.weather.workplacePlace = campus.weatherPlace;
    });
    unawaited(Future.wait([refreshSBBConnections(), refreshWeather()]));
  }

  // MARK: - Weather (MeteoSwiss + Open-Meteo)

  Future<List<SavedWeatherPlace>> searchWeatherLocations(String query) async {
    if (_isOffline) return const [];
    try {
      return await container.weatherService.searchLocations(
        query,
        language: _preferences.language,
      );
    } catch (_) {
      return const [];
    }
  }

  Future<void> refreshWeather() {
    final active = _weatherRefreshFuture;
    if (active != null) return active;
    final future = _refreshWeatherImpl().whenComplete(() {
      _weatherRefreshFuture = null;
    });
    _weatherRefreshFuture = future;
    return future;
  }

  Future<void> _refreshWeatherImpl() async {
    final home = _preferences.weather.homePlace;
    final work = _preferences.weather.workplacePlace;
    if (home == null && work == null) {
      _weatherSyncEpoch++;
      _homeWeather = null;
      _workplaceWeather = null;
      _weatherSync = const SyncStatus();
      _notify();
      await container.cacheStore.remove(AppCacheKey.homeWeather);
      await container.cacheStore.remove(AppCacheKey.workplaceWeather);
      await refreshCacheByteCount();
      return;
    }
    if (_isOffline) {
      _weatherSync = _weatherSync.copyWith(
        lastError: const HttpError.networkUnavailable().errorDescription,
      );
      _notify();
      return;
    }

    final epoch = _weatherSyncEpoch;
    _weatherSync = _weatherSync.copyWith(isSyncing: true, clearLastError: true);
    _notify();

    final now = DateTime.now().toUtc();
    Object? firstError;

    if (home != null) {
      try {
        final resolvedHome = await _resolveCustomWeatherPlaceIfNeeded(
          home,
          isHome: true,
          epoch: epoch,
        );
        final snap = await container.weatherService.fetchWeather(resolvedHome);
        if (epoch != _weatherSyncEpoch) return;
        _homeWeather = snap;
        await container.cacheStore.save<WeatherSnapshot>(
          AppCacheKey.homeWeather,
          snap,
          (s) => s.toJson(),
          syncedAt: now,
        );
      } catch (e) {
        firstError = e;
      }
    } else {
      _homeWeather = null;
      await container.cacheStore.remove(AppCacheKey.homeWeather);
    }

    if (work != null) {
      try {
        final resolvedWork = await _resolveCustomWeatherPlaceIfNeeded(
          work,
          isHome: false,
          epoch: epoch,
        );
        final snap = await container.weatherService.fetchWeather(resolvedWork);
        if (epoch != _weatherSyncEpoch) return;
        _workplaceWeather = snap;
        await container.cacheStore.save<WeatherSnapshot>(
          AppCacheKey.workplaceWeather,
          snap,
          (s) => s.toJson(),
          syncedAt: now,
        );
      } catch (e) {
        firstError ??= e;
      }
    } else {
      _workplaceWeather = null;
      await container.cacheStore.remove(AppCacheKey.workplaceWeather);
    }

    if (epoch != _weatherSyncEpoch) return;
    _weatherSync = _weatherSync.copyWith(
      isSyncing: false,
      lastError: firstError != null ? _describeError(firstError) : null,
      clearLastError: firstError == null,
      freshness: (_homeWeather != null || _workplaceWeather != null || firstError == null)
          ? DataFreshness.fresh(now)
          : null,
    );
    _notify();
    await refreshCacheByteCount();
  }

  Future<SavedWeatherPlace> _resolveCustomWeatherPlaceIfNeeded(
    SavedWeatherPlace place, {
    required bool isHome,
    required int epoch,
  }) async {
    for (final campus in BBCCampus.values) {
      if (campus.weatherPlace.id == place.id &&
          (place.postalCode != campus.postalCode ||
              place.name != campus.workplaceLabel)) {
        final upgraded = campus.weatherPlace;
        if (epoch == _weatherSyncEpoch) {
          updatePreferences((prefs) {
            if (isHome) {
              prefs.weather.homePlace = upgraded;
            } else {
              prefs.weather.workplacePlace = upgraded;
            }
          });
        }
        return upgraded;
      }
    }

    if (!place.id.startsWith('custom-')) return place;
    try {
      final matches = await container.weatherService.searchLocations(
        place.name,
        language: _preferences.language,
      );
      if (epoch != _weatherSyncEpoch || matches.isEmpty) return place;
      final resolved = matches.first;
      if (resolved.name.toLowerCase() != place.name.toLowerCase()) {
        resolved.name = place.name;
      }
      updatePreferences((prefs) {
        if (isHome) {
          prefs.weather.homePlace = resolved;
        } else {
          prefs.weather.workplacePlace = resolved;
        }
      });
      return resolved;
    } catch (_) {
      return place;
    }
  }

  // MARK: - Web Fallbacks

  final Map<String, TamGradeManualOverride> _tamSyncManualOverrides =
      <String, TamGradeManualOverride>{};
  Map<String, TamGradeManualOverride> get tamSyncManualOverrides =>
      Map.unmodifiable(_tamSyncManualOverrides);

  void setTamSyncManualOverride(
    String gradeId,
    TamGradeManualOverride override,
  ) {
    _tamSyncManualOverrides[gradeId] = override;
    final weightStr = (override.weightDisplay ?? '').trim();
    if (weightStr.isNotEmpty && GradeWeight.parse(weightStr) != null) {
      updatePreferences((prefs) {
        prefs.customWeightsByGradeID[gradeId] = weightStr;
      });
      return;
    }
    _notify();
  }

  void clearTamSyncManualOverride(String gradeId) {
    if (_tamSyncManualOverrides.remove(gradeId) != null) {
      _notify();
    }
  }

  TamToExtranetPlan analyzeTamToExtranetGrades({
    Map<String, TamGradeManualOverride>? manualOverrides,
  }) {
    return TamToExtranetMatcher.analyze(
      tamGrades: _tamImportedGrades,
      extranetGrades: _extranetSnapshot?.grades ?? const [],
      gradeBooks: _extranetSnapshot?.gradeBooks ?? const [],
      customWeights: _preferences.customWeightsByGradeID,
      manualOverrides: manualOverrides ?? _tamSyncManualOverrides,
    );
  }

  /// Refreshes Extranet grades live and returns only the selected candidates that do not
  /// yet exist in Extranet so WebView automation never re-enters duplicates.
  Future<({List<TamSyncCandidate> toSubmit, List<TamSyncCandidate> skippedExisting})>
      filterNewTamCandidatesForWebSync(
    List<TamSyncCandidate> candidates, {
    Map<String, TamGradeManualOverride>? manualOverrides,
  }) async {
    await refreshExtranetGradesForSync();
    final currentSnapshotGrades = List<ExtranetGrade>.from(
      _extranetSnapshot?.grades ?? const [],
    );
    final currentGradeBooks = _extranetSnapshot?.gradeBooks ?? const [];
    final preflightPlan = TamToExtranetMatcher.analyze(
      tamGrades: _tamImportedGrades,
      extranetGrades: currentSnapshotGrades,
      gradeBooks: currentGradeBooks,
      customWeights: _preferences.customWeightsByGradeID,
      manualOverrides: manualOverrides ?? _tamSyncManualOverrides,
    );
    final alreadyPresentIds = preflightPlan.alreadySynced
        .map((m) => m.tamGrade.id)
        .toSet();
    final trackedTamIds = _tamImportedGrades.map((g) => g.id).toSet();
    final seenQueuedIds = <String>{};

    final toSubmit = <TamSyncCandidate>[];
    final skippedExisting = <TamSyncCandidate>[];
    for (final c in candidates) {
      final isAlreadyInExtranet = alreadyPresentIds.contains(c.tamGrade.id) ||
          (!trackedTamIds.contains(c.tamGrade.id) &&
              TamToExtranetMatcher.existsInExtranet(
                tam: c.tamGrade,
                extranetGrades: currentSnapshotGrades,
                gradeBooks: currentGradeBooks,
                customWeights: _preferences.customWeightsByGradeID,
              ));
      if (isAlreadyInExtranet || !seenQueuedIds.add(c.tamGrade.id)) {
        skippedExisting.add(c);
      } else {
        toSubmit.add(c);
      }
    }
    return (toSubmit: toSubmit, skippedExisting: skippedExisting);
  }

  /// Refreshes gradebooks and grades directly from Extranet before checking or writing TAM grades.
  /// Returns true when fresh server data was loaded; keeps existing cached data if unavailable.
  Future<bool> refreshExtranetGradesForSync() async {
    if (_disposed || _isOffline) return false;
    final token = await container.extranetAuthService.currentToken();
    final personID = token?.personID;
    if (personID == null || personID.isEmpty) return false;

    try {
      final gradeBooks = await container.extranetService.fetchGradeBooks(personID);
      final grades = await container.extranetService.fetchGradesWithModules(personID);
      final prev = _extranetSnapshot ?? const ExtranetDashboardSnapshot();
      _extranetSnapshot = ExtranetDashboardSnapshot(
        profile: prev.profile,
        grades: grades,
        gradeBooks: gradeBooks,
        todayRecords: prev.todayRecords,
        periodRecords: prev.periodRecords,
        monthlyCompletions: prev.monthlyCompletions,
        calculationBases: prev.calculationBases,
        notifications: prev.notifications,
        partialWarnings: prev.partialWarnings,
      );
      _notify();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<List<TamGradeSubmitResult>> submitTamGradesToExtranet(
    List<TamSyncCandidate> candidates,
  ) async {
    final personID = (await container.extranetAuthService.currentToken())?.personID;
    if (personID == null || personID.isEmpty) {
      return candidates
          .map(
            (c) => TamGradeSubmitResult(
              candidate: c,
              success: false,
              errorMessage: 'Extranet not signed in.',
            ),
          )
          .toList();
    }

    await refreshExtranetGradesForSync();
    final currentSnapshotGrades = List<ExtranetGrade>.from(
      _extranetSnapshot?.grades ?? const [],
    );
    final currentGradeBooks = _extranetSnapshot?.gradeBooks ?? const [];
    final preflightPlan = TamToExtranetMatcher.analyze(
      tamGrades: _tamImportedGrades,
      extranetGrades: currentSnapshotGrades,
      gradeBooks: currentGradeBooks,
      customWeights: _preferences.customWeightsByGradeID,
    );
    final alreadyPresentIds = preflightPlan.alreadySynced
        .map((m) => m.tamGrade.id)
        .toSet();
    final trackedTamIds = _tamImportedGrades.map((g) => g.id).toSet();
    final submittedIds = <String>{};

    final results = <TamGradeSubmitResult>[];
    var anySuccess = false;
    for (final c in candidates) {
      final isAlreadyInExtranet = alreadyPresentIds.contains(c.tamGrade.id) ||
          (!trackedTamIds.contains(c.tamGrade.id) &&
              TamToExtranetMatcher.existsInExtranet(
                tam: c.tamGrade,
                extranetGrades: currentSnapshotGrades,
                gradeBooks: currentGradeBooks,
                customWeights: _preferences.customWeightsByGradeID,
              ));
      if (isAlreadyInExtranet || submittedIds.contains(c.tamGrade.id)) {
        results.add(
          TamGradeSubmitResult(
            candidate: c,
            success: false,
            alreadyExists: true,
          ),
        );
        continue;
      }

      if (!c.isReady || c.target == null || c.resolvedWeight == null) {
        results.add(
          TamGradeSubmitResult(
            candidate: c,
            success: false,
            errorMessage: 'Missing category, weight, or valid grade.',
          ),
        );
        continue;
      }
      try {
        await container.extranetService.createGrade(
          personID: personID,
          moduleID: c.target!.moduleId,
          gradeBookID: c.target!.gradeBookId,
          grade: c.tamGrade.grade,
          weight: c.resolvedWeight!,
          semester: c.tamGrade.semester,
          comment: c.tamGrade.comment,
        );
        anySuccess = true;
        submittedIds.add(c.tamGrade.id);
        results.add(TamGradeSubmitResult(candidate: c, success: true));
      } catch (e) {
        results.add(
          TamGradeSubmitResult(
            candidate: c,
            success: false,
            errorMessage: e.toString(),
          ),
        );
      }
    }

    if (anySuccess) {
      await refreshExtranet();
    }
    return results;
  }

  Uri get extranetGradeBookUri {
    final relative = _extranetSnapshot?.profile?.gradebookURL;
    final String urlString;
    if (relative != null && relative.isNotEmpty) {
      final trimmed = relative.trim();
      final lower = trimmed.toLowerCase();
      if (lower.startsWith('https://') || lower.startsWith('http://')) {
        urlString = trimmed;
      } else {
        urlString =
            'https://extranet.bbcag.ch${trimmed.startsWith('/') ? trimmed : '/$trimmed'}';
      }
    } else {
      urlString = 'https://extranet.bbcag.ch/gradebook/show/my';
    }

    final url = Uri.tryParse(urlString);
    if (url != null &&
        (url.scheme.toLowerCase() == 'https' ||
            url.scheme.toLowerCase() == 'http')) {
      return url;
    }
    return Uri.parse('https://extranet.bbcag.ch/gradebook/show/my');
  }

  void openExtranetGradeBookWeb() {
    _activeWebDestination = WebFallbackDestination(
      title: 'GradeBook',
      sourceLabel: 'Extranet Web View',
      url: extranetGradeBookUri,
    );
    _notify();
  }

  void openExtranetTimesheetWeb() {
    final url = Uri.tryParse('https://extranet.bbcag.ch/timesheet/record');
    if (url == null) return;
    _activeWebDestination = WebFallbackDestination(
      title: 'Time Recording',
      sourceLabel: 'Extranet Web View',
      url: url,
    );
    _notify();
  }

  void openExtranetURL(String pathOrURL, {required String title}) {
    final trimmed = pathOrURL.trim();
    final lower = trimmed.toLowerCase();
    final resolved =
        (lower.startsWith('https://') || lower.startsWith('http://'))
            ? trimmed
            : 'https://extranet.bbcag.ch${trimmed.startsWith('/') ? trimmed : '/$trimmed'}';
    final url = Uri.tryParse(resolved);
    if (url == null ||
        (url.scheme.toLowerCase() != 'https' &&
            url.scheme.toLowerCase() != 'http')) {
      return;
    }
    _activeWebDestination = WebFallbackDestination(
      title: title,
      sourceLabel: 'Extranet Web View',
      url: url,
    );
    _notify();
  }

  void openMoodleWeb({required String urlString, required String title}) {
    final url = Uri.tryParse(urlString.trim());
    if (url == null ||
        (url.scheme.toLowerCase() != 'https' &&
            url.scheme.toLowerCase() != 'http')) {
      return;
    }
    _activeWebDestination = WebFallbackDestination(
      title: title,
      sourceLabel: 'Moodle Web View',
      url: url,
    );
    _notify();
  }

  // MARK: - Onboarding, Settings, TAM Intranet, Reminders & Notifications

  void openSettings({SettingsTab? tab}) {
    if (_activeExtranetAuthRequest == null &&
        _extranetConnection.kind == PlatformConnectionKind.connecting) {
      unawaited(_restoreSessionStates());
    }
    if (tab != null) {
      _selectedSettingsTab = tab;
    }
    _pendingPostSettingsAction = null;
    _isShowingSettingsSheet = true;
    _notify();
  }

  void requestExtranetSignInFromSettings() {
    if (_isShowingSettingsSheet) {
      _pendingPostSettingsAction = PendingPostSettingsAction.beginExtranetSignIn;
      _isShowingSettingsSheet = false;
      _notify();
    } else {
      unawaited(beginExtranetSignIn());
    }
  }

  void requestConnectionSheetFromSettings() {
    if (_isShowingSettingsSheet) {
      _pendingPostSettingsAction =
          PendingPostSettingsAction.openConnectionSheet;
      _isShowingSettingsSheet = false;
      _notify();
    } else {
      _isShowingConnectionSheet = true;
      _notify();
    }
  }

  void requestResetAllLocalDataFromSettings() {
    if (_isShowingSettingsSheet) {
      _pendingPostSettingsAction = PendingPostSettingsAction.resetAllLocalData;
      _isShowingSettingsSheet = false;
      _notify();
    } else {
      unawaited(resetAllLocalData());
    }
  }

  void consumePendingSheetAfterSettingsDismiss() {
    if (_isShowingSettingsSheet || _pendingPostSettingsAction == null) return;
    final action = _pendingPostSettingsAction!;
    _pendingPostSettingsAction = null;
    switch (action) {
      case PendingPostSettingsAction.beginExtranetSignIn:
        unawaited(beginExtranetSignIn());
      case PendingPostSettingsAction.openConnectionSheet:
        _isShowingConnectionSheet = true;
        _notify();
      case PendingPostSettingsAction.resetAllLocalData:
        unawaited(resetAllLocalData());
    }
  }

  void completeOnboarding() {
    if (_activeExtranetAuthRequest == null &&
        _extranetConnection.kind == PlatformConnectionKind.connecting) {
      unawaited(_restoreSessionStates());
    }
    _activeExtranetAuthRequest = null;
    _activeMoodleLaunchRequest = null;
    _isShowingMoodleSSOSheet = false;
    _activeWebDestination = null;
    _isShowingTAMSyncSheet = false;
    updatePreferences((prefs) {
      prefs.hasCompletedOnboarding = true;
    });
    _isShowingOnboarding = false;
    _notify();
  }

  void selectTAMSchool(String slug) {
    final normalized = TAMIntranetService.normalizeSlug(slug);
    updatePreferences((prefs) {
      prefs.tam.schoolSlug = normalized;
    });
  }

  void openTAMIntranetWeb({TAMWebSection section = TAMWebSection.home}) {
    final normalized =
        TAMIntranetService.normalizeSlug(_preferences.tam.schoolSlug);
    final destination = container.tamIntranetService.webDestination(
      normalized,
      section: section,
      language: _preferences.language,
    );
    if (destination == null) return;
    updatePreferences((prefs) {
      prefs.tam.schoolSlug = normalized;
      prefs.tam.isConnected = true;
    });
    _activeWebDestination = destination;
    _notify();
  }

  void openTAMLoginAndSync({bool vocational = false}) {
    _tamLoginIsVocational = vocational;
    _isShowingTAMSyncSheet = true;
    _notify();
  }

  void applyTAMSyncResult(
    TAMSyncPayload payload, {
    bool? vocationalOverride,
  }) {
    final now = DateTime.now().toUtc();
    final previousEvents = _tamStundenplanEvents;
    final previousGrades = _tamImportedGrades;

    final vocational = vocationalOverride ?? _tamLoginIsVocational;
    final slug = payload.schoolSlug ??
        (vocational
            ? _preferences.tam.vocationalSchoolSlug
            : _preferences.tam.schoolSlug);
    final account = '${vocational ? 'vocational' : 'bms'}-$slug';
    final prefix = 'tam-$account-';

    if (payload.events.isNotEmpty) {
      final filtered = _tamStundenplanEvents
          .where((e) => !e.id.startsWith(prefix) && !e.id.startsWith('tam-$slug-'))
          .toList();
      filtered.addAll(
        TAMIntranetService.scopedEvents(
          payload.events,
          slug: slug,
          vocational: vocational,
        ),
      );
      _tamStundenplanEvents = filtered;
      unawaited(
        container.cacheStore.save<List<ICSEvent>>(
          AppCacheKey.tamEvents,
          _tamStundenplanEvents,
          (list) => list.map((e) => e.toJson()).toList(),
          syncedAt: now,
        ),
      );
    }

    if (payload.grades.isNotEmpty) {
      final filtered = _tamImportedGrades
          .where((g) => g.personID != 'tam-$account' && g.personID != 'tam-$slug')
          .toList();
      for (final grade in payload.grades) {
        filtered.add(
          ExtranetGrade(
            id: 'tam-$account-${grade.id}',
            personID: 'tam-$account',
            moduleID: grade.moduleID,
            gradeBookID: 'tam-$account',
            grade: grade.grade,
            weight: grade.weight,
            weightDisplay: grade.weightDisplay,
            semester: grade.semester,
            comment: grade.comment,
            createdAt: grade.createdAt,
            moduleName: grade.moduleName,
            institutionName:
                '${vocational ? 'Berufsschule' : 'BMS'} · ${slug.toUpperCase()}',
          ),
        );
      }
      _tamImportedGrades = filtered;
      unawaited(
        container.cacheStore.save<List<ExtranetGrade>>(
          AppCacheKey.tamImportedGrades,
          _tamImportedGrades,
          (list) => list.map((g) => g.toJson()).toList(),
          syncedAt: now,
        ),
      );
    }

    final cleanICS = payload.discoveredICSURL?.trim() ?? '';
    final cleanGradePage = payload.discoveredGradePageURL?.trim() ?? '';
    updatePreferences((prefs) {
      final hasData = payload.events.isNotEmpty ||
          payload.grades.isNotEmpty ||
          cleanICS.isNotEmpty;
      if (vocational) {
        prefs.tam.vocationalIsConnected = hasData;
        if (cleanICS.isNotEmpty) prefs.tam.vocationalICSURL = cleanICS;
        if (cleanGradePage.isNotEmpty) {
          prefs.tam.vocationalGradePageURL = cleanGradePage;
        }
      } else {
        prefs.tam.isConnected = hasData;
        if (cleanICS.isNotEmpty) prefs.tam.stundenplanICSURL = cleanICS;
        if (cleanGradePage.isNotEmpty) {
          prefs.tam.bmsGradePageURL = cleanGradePage;
        }
      }
    });

    _tamSync = _tamSync.copyWith(
      freshness: DataFreshness.fresh(now),
      clearLastError: true,
    );
    _notify();

    final lessonPayloads = SyncChangeDetector.detectCancelledLessons(
      previous: previousEvents,
      current: _tamStundenplanEvents,
      schoolWeekdays: _preferences.schoolWeekdays,
      preferences: _preferences.notifications,
      language: _preferences.language,
      minDate: ZurichTime.startOfDayUtc(now),
    );

    final gradePayloads = SyncChangeDetector.detectNewTAMGrades(
      previous: previousGrades,
      current: _tamImportedGrades,
      preferences: _preferences.notifications,
      language: _preferences.language,
    );

    final allPayloads = [...lessonPayloads, ...gradePayloads];
    if (allPayloads.isNotEmpty) {
      unawaited(_scheduleDetectedNotificationsIfEnabled(allPayloads));
    }
    syncNotificationSchedules();
    _rescheduleForegroundTAMTimer();
  }

  Future<void> refreshTAMInBackground() async {
    if (_disposed || _isOffline || _isRefreshingTAMInBackground) return;
    final now = DateTime.now().toUtc();
    if (_tamBackoffUntil != null && now.isBefore(_tamBackoffUntil!)) return;

    final bmsConnected = _preferences.tam.isConnected;
    final vocConnected = _preferences.tam.vocationalIsConnected;
    if (!bmsConnected && !vocConnected) return;

    final includeTimetable = _lastTamTimetableBackgroundSyncAt == null ||
        now.difference(_lastTamTimetableBackgroundSyncAt!) >=
            const Duration(minutes: 15);

    _isRefreshingTAMInBackground = true;
    try {
      final targets = <({
        bool vocational,
        String slug,
        String gradePageUrl,
        String icsUrl,
      })>[
        if (bmsConnected)
          (
            vocational: false,
            slug: TAMIntranetService.normalizeSlug(_preferences.tam.schoolSlug),
            gradePageUrl: _preferences.tam.bmsGradePageURL,
            icsUrl: _preferences.tam.stundenplanICSURL,
          ),
        if (vocConnected)
          (
            vocational: true,
            slug: TAMIntranetService.normalizeSlug(
              _preferences.tam.vocationalSchoolSlug,
            ),
            gradePageUrl: _preferences.tam.vocationalGradePageURL,
            icsUrl: _preferences.tam.vocationalICSURL,
          ),
      ];

      var syncedAnyViaCookies = false;
      for (final target in targets) {
        final cookieHeader = await container.systemBridge.getIsolatedWebViewCookies(
          profileName: TAMIntranetService.webProfileName(
            vocational: target.vocational,
          ),
          url: 'https://intranet.tam.ch/${target.slug}/',
        );
        if (cookieHeader == null || cookieHeader.trim().isEmpty) continue;

        final payload =
            await container.tamIntranetService.fetchBackgroundGradesAndTimetable(
          schoolSlug: target.slug,
          vocational: target.vocational,
          cookieHeader: cookieHeader,
          gradePageUrl: target.gradePageUrl,
          icsUrl: target.icsUrl,
          includeTimetable: includeTimetable,
        );
        if (_disposed) return;
        if (payload.events.isNotEmpty ||
            payload.grades.isNotEmpty ||
            (payload.discoveredICSURL?.isNotEmpty ?? false) ||
            (payload.discoveredGradePageURL?.isNotEmpty ?? false)) {
          syncedAnyViaCookies = true;
          applyTAMSyncResult(payload, vocationalOverride: target.vocational);
        }
      }

      if (includeTimetable) {
        _lastTamTimetableBackgroundSyncAt = now;
        if (!syncedAnyViaCookies &&
            (_preferences.tam.stundenplanICSURL.trim().isNotEmpty ||
                _preferences.tam.vocationalICSURL.trim().isNotEmpty)) {
          await refreshTAMStundenplan();
        }
      }
      _tamBackoffUntil = null;
      _tamRateLimitCount = 0;
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.rateLimited) {
        _tamRateLimitCount++;
        final backoffMinutes = (2 << (_tamRateLimitCount - 1)).clamp(2, 30);
        _tamBackoffUntil =
            DateTime.now().toUtc().add(Duration(minutes: backoffMinutes));
      }
    } catch (_) {
      // Background TAM poll failures remain silent so cached state stays intact.
    } finally {
      _isRefreshingTAMInBackground = false;
    }
  }

  void _rescheduleForegroundTAMTimer() {
    _tamForegroundTimer?.cancel();
    _tamForegroundTimer = null;
    if (_disposed || !container.enablePlatformChannels) return;
    final hasTam = _preferences.tam.isConnected ||
        _preferences.tam.vocationalIsConnected;
    final hasExtranet = _extranetConnection.isConnected;
    if (!hasTam && !hasExtranet) {
      return;
    }
    final minutes = DisplayPreferences.normalizeTamSyncInterval(
      _preferences.tamBackgroundSyncIntervalMinutes,
    );
    final interval = Duration(minutes: minutes);
    _tamForegroundTimer = Timer.periodic(interval, (_) {
      if (_disposed || _isOffline) return;
      if (hasTam) {
        unawaited(refreshTAMInBackground());
      }
      if (hasExtranet) {
        final extranetCooldown = minutes < 2
            ? const Duration(minutes: 2)
            : Duration(minutes: minutes);
        unawaited(refreshExtranetIfStale(maxAge: extranetCooldown));
      }
    });
  }

  Future<void> disconnectTAMAccount({required bool vocational}) async {
    _tamSyncEpoch++;
    final slug = vocational
        ? _preferences.tam.vocationalSchoolSlug
        : _preferences.tam.schoolSlug;
    final account = 'tam-${vocational ? 'vocational' : 'bms'}-$slug';

    await container.systemBridge.clearIsolatedWebViewProfile(
      profileName: TAMIntranetService.webProfileName(vocational: vocational),
      domains: const ['tam.ch'],
    );
    await deleteLocalLoginCredential(
      vocational ? LoginServiceKind.tamVocational : LoginServiceKind.tamBms,
    );

    _tamStundenplanEvents = _tamStundenplanEvents
        .where((e) => !e.id.startsWith('$account-'))
        .toList();
    _tamImportedGrades =
        _tamImportedGrades.where((g) => g.personID != account).toList();

    updatePreferences((prefs) {
      if (vocational) {
        prefs.tam.vocationalIsConnected = false;
        prefs.tam.vocationalICSURL = '';
        prefs.tam.vocationalGradePageURL = '';
      } else {
        prefs.tam.isConnected = false;
        prefs.tam.stundenplanICSURL = '';
        prefs.tam.bmsGradePageURL = '';
      }
    });
    _rescheduleForegroundTAMTimer();

    final now = DateTime.now().toUtc();
    await container.cacheStore.save<List<ICSEvent>>(
      AppCacheKey.tamEvents,
      _tamStundenplanEvents,
      (list) => list.map((e) => e.toJson()).toList(),
      syncedAt: now,
    );
    await container.cacheStore.save<List<ExtranetGrade>>(
      AppCacheKey.tamImportedGrades,
      _tamImportedGrades,
      (list) => list.map((g) => g.toJson()).toList(),
      syncedAt: now,
    );
    await refreshCacheByteCount();
  }

  Future<void> disconnectTAM() async {
    _tamSyncEpoch++;
    await _clearTAMCookies();
    await deleteLocalLoginCredential(LoginServiceKind.tamBms);
    await deleteLocalLoginCredential(LoginServiceKind.tamVocational);
    _tamStundenplanEvents = const [];
    _tamImportedGrades = const [];
    _tamSync = const SyncStatus();
    await container.cacheStore.remove(AppCacheKey.tamEvents);
    await container.cacheStore.remove(AppCacheKey.tamImportedGrades);
    updatePreferences((prefs) {
      prefs.tam.isConnected = false;
      prefs.tam.stundenplanICSURL = '';
      prefs.tam.bmsGradePageURL = '';
      prefs.tam.vocationalICSURL = '';
      prefs.tam.vocationalGradePageURL = '';
      prefs.tam.vocationalIsConnected = false;
    });
    _rescheduleForegroundTAMTimer();
    await refreshCacheByteCount();
  }

  void addManualGrade({
    required SchoolGradeCategory school,
    required String subject,
    required String title,
    required double grade,
    required String weightDisplay,
    DateTime? date,
  }) {
    final cleanSubject = subject.trim();
    if (cleanSubject.isEmpty || grade < 1.0 || grade > 6.0) return;

    final cleanTitle = title.trim();
    final rawWeight = weightDisplay.trim();
    final effectiveWeightDisplay =
        GradeWeight.parse(rawWeight) != null ? rawWeight : '1';

    final entry = ManualGradeEntry(
      school: school,
      subject: cleanSubject,
      title: cleanTitle,
      grade: grade,
      weightDisplay: effectiveWeightDisplay,
      date: date ?? DateTime.now().toUtc(),
    );
    updatePreferences((prefs) {
      prefs.manualGrades.add(entry);
    });
  }

  void deleteManualGrade(String id) {
    final rawID =
        id.startsWith('manual-') ? id.substring('manual-'.length) : id;
    updatePreferences((prefs) {
      prefs.manualGrades
          .removeWhere((g) => g.id == rawID || 'manual-${g.id}' == id);
    });
  }

  Future<void> resetAllLocalData() async {
    _isExchangingExtranetCode = false;
    _pendingPostSettingsAction = null;

    _extranetAuthEpoch++;
    _moodleAuthEpoch++;
    _tamSyncEpoch++;
    _icsSyncEpoch++;
    _outlookSyncEpoch++;
    _sbbSyncEpoch++;
    _weatherSyncEpoch++;

    await container.backgroundRefreshManager.cancelScheduledRefresh();
    await container.cacheStore.clearAll();
    await container.extranetAuthService.logout();
    await container.moodleAuthService.logout();
    await _clearTAMCookies();
    await container.systemBridge.clearIsolatedWebViewProfile(
      profileName: OutlookCalendarService.webProfileName,
      domains: const [
        'office.com',
        'microsoftonline.com',
        'live.com',
        'outlook.com',
      ],
    );
    await container.localCredentialStore.clearAll();
    _savedLoginServices = const {};

    await container.preferencesStore.removeDisplayPreferences();
    _preferences = DisplayPreferences();

    _selectedTab = AppTab.dashboard;
    _extranetConnection = const PlatformConnectionState.disconnected();
    _moodleConnection = const PlatformConnectionState.disconnected();
    _extranetSnapshot = null;
    _moodleSnapshot = null;
    _icsEvents = const [];
    _tamStundenplanEvents = const [];
    _tamImportedGrades = const [];
    _outlookFeedEventsByID = const {};
    _outlookCalendarEventsByID = const {};
    _availableDeviceCalendars = const [];
    _deviceCalendarEvents = const [];
    _sbbConnections = const [];
    _homeWeather = null;
    _workplaceWeather = null;

    _extranetSync = const SyncStatus();
    _moodleSync = const SyncStatus();
    _icsSync = const SyncStatus();
    _tamSync = const SyncStatus();
    _outlookSync = const SyncStatus();
    _sbbSync = const SyncStatus();
    _weatherSync = const SyncStatus();

    _activeExtranetAuthRequest = null;
    _activeMoodleLaunchRequest = null;
    _isShowingMoodleSSOSheet = false;
    _activeWebDestination = null;
    _isShowingConnectionSheet = false;
    _isShowingTAMSyncSheet = false;
    _isShowingOutlookSheet = false;
    _isShowingSettingsSheet = false;
    _selectedSettingsTab = SettingsTab.connections;
    _cacheByteCount = 0;
    _rescheduleForegroundTAMTimer();

    await container.notificationManager
        .syncScheduledNotifications(_preferences);
    _notificationAuthGranted =
        await container.notificationManager.checkAuthorizationStatus();
    _isShowingOnboarding = true;
    _notify();
    await syncHomeWidgets();
  }

  Future<void> _clearTAMCookies() async {
    for (final profile in container.tamWebProfiles) {
      await container.systemBridge.clearIsolatedWebViewProfile(
        profileName: profile,
        domains: const ['tam.ch'],
      );
    }
    await container.systemBridge.clearIsolatedWebViewProfile(
      domains: const ['tam.ch'],
    );
  }

  void addReminder({
    required String title,
    String? notes,
    required DateTime dueDate,
    String? subject,
    bool notify = true,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return;
    final cleanNotes = notes?.trim();
    final cleanSubject = subject?.trim();

    final reminder = PersonalReminder(
      title: cleanTitle,
      notes: (cleanNotes == null || cleanNotes.isEmpty) ? null : cleanNotes,
      dueDate: dueDate.toUtc(),
      isCompleted: false,
      notifyAtDeadline: notify,
      subject:
          (cleanSubject == null || cleanSubject.isEmpty) ? null : cleanSubject,
    );
    updatePreferences((prefs) {
      prefs.reminders.add(reminder);
      prefs.reminders.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    });
    syncNotificationSchedules();
  }

  void toggleReminderCompletion(String id) {
    updatePreferences((prefs) {
      final index = prefs.reminders.indexWhere((r) => r.id == id);
      if (index < 0) return;
      prefs.reminders[index].isCompleted = !prefs.reminders[index].isCompleted;
    });
    syncNotificationSchedules();
  }

  void deleteReminder(String id) {
    updatePreferences((prefs) {
      prefs.reminders.removeWhere((r) => r.id == id);
    });
    syncNotificationSchedules();
  }

  Future<void> requestNotificationPermission() async {
    final granted = await container.notificationManager.requestAuthorization();
    _notificationAuthGranted = granted;
    if (granted) {
      updatePreferences((prefs) {
        prefs.notifications.isEnabled = true;
      });
      syncNotificationSchedules();
    } else {
      _notify();
    }
    await scheduleBackgroundRefreshIfNeeded();
  }

  void syncNotificationSchedules() {
    final snapshotPrefs = _preferences.copyWith();
    unawaited(
      container.notificationManager.syncScheduledNotifications(snapshotPrefs),
    );
    unawaited(scheduleBackgroundRefreshIfNeeded());
    _rescheduleForegroundTAMTimer();
  }

  Future<void> scheduleBackgroundRefreshIfNeeded() async {
    await container.backgroundRefreshManager.scheduleNextRefresh(
      preferences: _preferences,
      notificationAuthGranted: _notificationAuthGranted,
    );
  }

  Future<void> _scheduleDetectedNotificationsIfEnabled(
    List<LocalNotificationPayload> payloads,
  ) async {
    if (!_preferences.notifications.isEnabled || payloads.isEmpty) return;
    if (!_notificationAuthGranted) {
      _notificationAuthGranted =
          await container.notificationManager.checkAuthorizationStatus();
      _notify();
    }
    if (!_notificationAuthGranted) return;
    await container.notificationManager.scheduleImmediateNotifications(payloads);
  }

  // MARK: - Network Reachability

  void _startNetworkMonitor() {
    if (!container.enablePlatformChannels) return;
    try {
      final connectivity = Connectivity();
      _connectivitySub = connectivity.onConnectivityChanged.listen(
        (results) {
          final offline =
              results.isEmpty || results.contains(ConnectivityResult.none);
          if (_isOffline == offline) return;
          final wasOffline = _isOffline;
          _isOffline = offline;
          _notify();
          if (wasOffline &&
              !offline &&
              _hasBootstrapped &&
              !_isShowingOnboarding) {
            unawaited(refreshAll(manual: false));
          }
        },
        onError: (_) {},
      );
    } on MissingPluginException {
      // Headless test environment.
    } on PlatformException {
      // Ignore platform connectivity errors.
    }
  }

  // MARK: - Private Helpers

  static List<ICSEvent> _decodeICSEvents(dynamic raw) {
    return (raw as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ICSEvent.fromJson)
        .toList();
  }

  static String? _inferredSemester({
    required DateTime? gradeDate,
    required int? apprenticeshipYear,
    required DateTime now,
  }) {
    if (apprenticeshipYear == null ||
        apprenticeshipYear < 1 ||
        apprenticeshipYear > 6 ||
        gradeDate == null ||
        gradeDate.isAfter(now)) {
      return null;
    }

    int academicYear(DateTime date) {
      final z = ZurichTime.toZurich(date);
      return z.year - (z.month < 8 ? 1 : 0);
    }

    final year = apprenticeshipYear + academicYear(gradeDate) - academicYear(now);
    final zGrade = ZurichTime.toZurich(gradeDate);
    final term = 2 * year - ((zGrade.month >= 8 || zGrade.month == 1) ? 1 : 0);
    return ExtranetGrade.semesterLabel(term.toString());
  }

  static String? _semesterSinceFirstGrade({
    required DateTime? gradeDate,
    required DateTime? firstGradeDate,
  }) {
    if (gradeDate == null || firstGradeDate == null) return null;
    final zFirst = ZurichTime.toZurich(firstGradeDate);
    final startYear = zFirst.year - (zFirst.month < 8 ? 1 : 0);
    final zGrade = ZurichTime.toZurich(gradeDate);
    final year = zGrade.year - (zGrade.month < 8 ? 1 : 0);
    final term =
        (year - startYear) * 2 + ((zGrade.month >= 8 || zGrade.month == 1) ? 1 : 2);
    return ExtranetGrade.semesterLabel(term.toString());
  }

  static String _describeError(Object error) {
    if (error is HttpError) return error.errorDescription;
    if (error is ExtranetAuthError) return error.errorDescription;
    if (error is MoodleAuthError) return error.errorDescription;
    if (error is ICSFeedError) return error.errorDescription;
    return error.toString();
  }

  void dismissUpdateBanner() {
    if (_dismissedUpdateBanner) return;
    _dismissedUpdateBanner = true;
    _notify();
  }

  Future<void> checkForAppUpdate({
    bool manual = false,
    String? githubRepo,
    String? manifestUrl,
  }) async {
    if (_isCheckingAppUpdate || _isDownloadingAppUpdate) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (_isOffline) return;

    final hasSource = (githubRepo ?? AppVersion.defaultGithubRepo).trim().isNotEmpty ||
        (manifestUrl ?? AppVersion.defaultUpdateManifestUrl).trim().isNotEmpty;
    final l10n = L10n(_preferences.language);
    if (!hasSource) {
      if (manual) {
        _appUpdateStatusMessage = l10n.updateNotConfiguredMessage;
        _notify();
      }
      return;
    }

    final now = DateTime.now();
    if (!manual &&
        _lastUpdateCheckAt != null &&
        now.difference(_lastUpdateCheckAt!) < const Duration(hours: 6)) {
      return;
    }

    _isCheckingAppUpdate = true;
    if (manual) {
      _appUpdateStatusMessage = l10n.checkingForUpdatesLabel;
    }
    _notify();

    try {
      final release = await container.appUpdateService.checkForUpdate(
        githubRepo: githubRepo,
        manifestUrl: manifestUrl,
      );
      _lastUpdateCheckAt = DateTime.now();
      _availableAppUpdate = release;
      if (release != null) {
        _dismissedUpdateBanner = false;
        _appUpdateStatusMessage = l10n.updateAvailableTitle(release.version);
      } else {
        _appUpdateStatusMessage = manual ? l10n.upToDateLabel : null;
      }
    } catch (_) {
      if (manual) {
        _appUpdateStatusMessage = l10n.updateFailedMessage;
      }
    } finally {
      _isCheckingAppUpdate = false;
      _notify();
    }
  }

  Future<ApkInstallOutcome> downloadAndInstallAppUpdate() async {
    final release = _availableAppUpdate;
    if (release == null || _isDownloadingAppUpdate) {
      return ApkInstallOutcome.failed;
    }

    final l10n = L10n(_preferences.language);
    _isDownloadingAppUpdate = true;
    _appUpdateDownloadProgress = 0.0;
    _appUpdateStatusMessage = l10n.downloadingUpdateLabel(0);
    _notify();

    try {
      var lastNotifiedPercent = -1;
      final outcome = await container.appUpdateService.downloadAndInstall(
        release,
        onProgress: (progress) {
          _appUpdateDownloadProgress = progress;
          final pct = (progress * 100).round();
          if (pct != lastNotifiedPercent) {
            lastNotifiedPercent = pct;
            _appUpdateStatusMessage = l10n.downloadingUpdateLabel(pct);
            _notify();
          }
        },
      );
      switch (outcome) {
        case ApkInstallOutcome.launched:
          _appUpdateStatusMessage = l10n.updateAvailableTitle(release.version);
        case ApkInstallOutcome.needsPermission:
          _appUpdateStatusMessage = l10n.updatePermissionNeededMessage;
        case ApkInstallOutcome.failed:
          _appUpdateStatusMessage = l10n.updateFailedMessage;
      }
      return outcome;
    } catch (_) {
      _appUpdateStatusMessage = l10n.updateFailedMessage;
      return ApkInstallOutcome.failed;
    } finally {
      _isDownloadingAppUpdate = false;
      _notify();
    }
  }

  Future<void> syncHomeWidgets() async {
    if (_disposed || !container.enablePlatformChannels) return;
    final snapshot = WidgetSnapshotBuilder.build(
      preferences: _preferences,
      calendarEvents: unifiedCalendarEvents,
      sbbConnections: _sbbConnections,
      workingHours: workingHoursSummary,
      grades: combinedGrades,
      bmsPromotion: bmsPromotionResult,
      weather: _homeWeather ?? _workplaceWeather,
    );
    await container.systemBridge.updateHomeWidgets(jsonEncode(snapshot));
  }

  void _scheduleWidgetSync() {
    if (_disposed || !container.enablePlatformChannels) return;
    _widgetSyncTimer?.cancel();
    _widgetSyncTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(syncHomeWidgets());
    });
  }

  void _notify() {
    _cachedUnifiedCalendarEvents = null;
    if (!_disposed) {
      notifyListeners();
      _scheduleWidgetSync();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tamForegroundTimer?.cancel();
    _tamForegroundTimer = null;
    _widgetSyncTimer?.cancel();
    _widgetSyncTimer = null;
    unawaited(_connectivitySub?.cancel() ?? Future<void>.value());
    container.dispose();
    super.dispose();
  }
}
