import '../../core/zurich_time.dart';
import '../models/commute_weather_models.dart';
import '../models/unified_models.dart';

enum BackgroundRefreshBailoutReason {
  lowPowerMode('lowPowerMode'),
  offline('offline'),
  notificationsDisabled('notificationsDisabled'),
  notificationPermissionDenied('notificationPermissionDenied'),
  nothingScheduledOrDue('nothingScheduledOrDue');

  const BackgroundRefreshBailoutReason(this.rawValue);

  final String rawValue;
}

class BackgroundRefreshContext {
  BackgroundRefreshContext({
    DateTime? now,
    this.timeZoneId = 'Europe/Zurich',
    required this.isLowPowerModeEnabled,
    required this.isOffline,
    required this.notificationAuthGranted,
    required this.hasExtranetToken,
    this.hasTAMSession = false,
    required this.preferences,
    this.lastExtranetCheckAt,
    this.lastTAMCheckAt,
    this.lastLessonsCheckAt,
    this.lastSBBCheckAt,
  }) : now = (now ?? DateTime.now()).toUtc();

  final DateTime now;
  final String timeZoneId;
  final bool isLowPowerModeEnabled;
  final bool isOffline;
  final bool notificationAuthGranted;
  final bool hasExtranetToken;
  final bool hasTAMSession;
  final DisplayPreferences preferences;
  final DateTime? lastExtranetCheckAt;
  final DateTime? lastTAMCheckAt;
  final DateTime? lastLessonsCheckAt;
  final DateTime? lastSBBCheckAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackgroundRefreshContext &&
          runtimeType == other.runtimeType &&
          now == other.now &&
          timeZoneId == other.timeZoneId &&
          isLowPowerModeEnabled == other.isLowPowerModeEnabled &&
          isOffline == other.isOffline &&
          notificationAuthGranted == other.notificationAuthGranted &&
          hasExtranetToken == other.hasExtranetToken &&
          hasTAMSession == other.hasTAMSession &&
          preferences == other.preferences &&
          lastExtranetCheckAt == other.lastExtranetCheckAt &&
          lastTAMCheckAt == other.lastTAMCheckAt &&
          lastLessonsCheckAt == other.lastLessonsCheckAt &&
          lastSBBCheckAt == other.lastSBBCheckAt;

  @override
  int get hashCode => Object.hash(
        now,
        timeZoneId,
        isLowPowerModeEnabled,
        isOffline,
        notificationAuthGranted,
        hasExtranetToken,
        hasTAMSession,
        preferences,
        lastExtranetCheckAt,
        lastTAMCheckAt,
        lastLessonsCheckAt,
        lastSBBCheckAt,
      );
}

class BackgroundRefreshPlan {
  const BackgroundRefreshPlan({
    this.bailoutReason,
    this.fetchExtranetGrades = false,
    this.fetchExtranetApprovals = false,
    this.fetchTAMGrades = false,
    this.fetchLessonICS = false,
    this.fetchSBBCommute = false,
    this.sbbCommutePeriod,
  });

  final BackgroundRefreshBailoutReason? bailoutReason;
  final bool fetchExtranetGrades;
  final bool fetchExtranetApprovals;
  final bool fetchTAMGrades;
  final bool fetchLessonICS;
  final bool fetchSBBCommute;
  final CommuteLegPeriod? sbbCommutePeriod;

  bool get fetchExtranet => fetchExtranetGrades || fetchExtranetApprovals;

  bool get shouldRun =>
      bailoutReason == null &&
      (fetchExtranet || fetchTAMGrades || fetchLessonICS || fetchSBBCommute);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackgroundRefreshPlan &&
          runtimeType == other.runtimeType &&
          bailoutReason == other.bailoutReason &&
          fetchExtranetGrades == other.fetchExtranetGrades &&
          fetchExtranetApprovals == other.fetchExtranetApprovals &&
          fetchTAMGrades == other.fetchTAMGrades &&
          fetchLessonICS == other.fetchLessonICS &&
          fetchSBBCommute == other.fetchSBBCommute &&
          sbbCommutePeriod == other.sbbCommutePeriod;

  @override
  int get hashCode => Object.hash(
        bailoutReason,
        fetchExtranetGrades,
        fetchExtranetApprovals,
        fetchTAMGrades,
        fetchLessonICS,
        fetchSBBCommute,
        sbbCommutePeriod,
      );
}

/// Pure, deterministic scheduling and gating rules for low-overhead background alert checks.
abstract final class BackgroundRefreshPolicy {
  static const String taskIdentifier = 'ch.bbcag.student.refresh';
  static const Duration extranetMinimumInterval = Duration(minutes: 45);
  static const Duration lessonsMinimumInterval = Duration(minutes: 30);
  static const Duration sbbMinimumInterval = Duration(minutes: 15);

  static bool hasAnyBackgroundCategoryEnabled(
    NotificationPreferences notifications,
  ) {
    if (!notifications.isEnabled) return false;
    return notifications.notifyNewGrades ||
        notifications.notifyExtranetApprovals ||
        notifications.notifyCancelledSchoolLessons ||
        notifications.notifyCancelledTrains;
  }

  static bool isSchoolLessonAlertWindow({
    required DateTime now,
    required List<int> schoolWeekdays,
    String timeZoneId = 'Europe/Zurich',
  }) {
    final z = _inTimeZone(now, timeZoneId);
    final allowedWeekdays =
        (schoolWeekdays.isEmpty ? const [2, 3] : schoolWeekdays).toSet();
    final weekday = (z.weekday % 7) + 1;
    if (!allowedWeekdays.contains(weekday)) return false;

    final minutes = z.hour * 60 + z.minute;
    return minutes >= 330 && minutes < 1080;
  }

  /// Morning-first tie-breaker commute window with midnight crossover handling.
  static CommuteLegPeriod? activeCommuteWindow({
    required DateTime now,
    required CommutePreferences commute,
    String timeZoneId = 'Europe/Zurich',
  }) {
    final z = _inTimeZone(now, timeZoneId);
    final weekday = (z.weekday % 7) + 1;
    final nowMinutes = z.hour * 60 + z.minute;

    final morningTarget =
        _minutesSinceMidnight(commute.morningArrivalTime) ?? (7 * 60 + 39);
    if (commute.useMorningArrivalTime &&
        _isWithinMinuteWindow(
          nowMinutes: nowMinutes,
          weekday: weekday,
          rangeStart: morningTarget - 90,
          rangeEnd: morningTarget + 30,
        )) {
      return CommuteLegPeriod.morning;
    }

    final eveningTarget =
        _minutesSinceMidnight(commute.eveningDepartureTime) ?? (17 * 60 + 5);
    if (commute.useEveningDepartureTime &&
        _isWithinMinuteWindow(
          nowMinutes: nowMinutes,
          weekday: weekday,
          rangeStart: eveningTarget - 60,
          rangeEnd: eveningTarget + 45,
        )) {
      return CommuteLegPeriod.evening;
    }

    return null;
  }

  static bool _isWithinMinuteWindow({
    required int nowMinutes,
    required int weekday,
    required int rangeStart,
    required int rangeEnd,
  }) {
    if (weekday >= 2 &&
        weekday <= 6 &&
        nowMinutes >= rangeStart &&
        nowMinutes <= rangeEnd) {
      return true;
    }
    if (rangeStart < 0) {
      final tomorrowWeekday = (weekday % 7) + 1;
      if (tomorrowWeekday >= 2 &&
          tomorrowWeekday <= 6 &&
          nowMinutes >= (1440 + rangeStart) &&
          nowMinutes <= 1439) {
        return true;
      }
    }
    if (rangeEnd >= 1440) {
      final yesterdayWeekday = ((weekday + 5) % 7) + 1;
      if (yesterdayWeekday >= 2 &&
          yesterdayWeekday <= 6 &&
          nowMinutes >= 0 &&
          nowMinutes <= (rangeEnd - 1440)) {
        return true;
      }
    }
    return false;
  }

  static BackgroundRefreshPlan evaluate(BackgroundRefreshContext context) {
    if (context.isLowPowerModeEnabled) {
      return const BackgroundRefreshPlan(
        bailoutReason: BackgroundRefreshBailoutReason.lowPowerMode,
      );
    }
    if (context.isOffline) {
      return const BackgroundRefreshPlan(
        bailoutReason: BackgroundRefreshBailoutReason.offline,
      );
    }
    if (!hasAnyBackgroundCategoryEnabled(context.preferences.notifications)) {
      return const BackgroundRefreshPlan(
        bailoutReason: BackgroundRefreshBailoutReason.notificationsDisabled,
      );
    }
    if (!context.notificationAuthGranted) {
      return const BackgroundRefreshPlan(
        bailoutReason:
            BackgroundRefreshBailoutReason.notificationPermissionDenied,
      );
    }

    final prefs = context.preferences;
    final notifications = prefs.notifications;

    final extranetDue = _isDue(
      lastCheckAt: context.lastExtranetCheckAt,
      minimumInterval: extranetMinimumInterval,
      now: context.now,
    );
    final fetchExtranetGrades =
        context.hasExtranetToken && notifications.notifyNewGrades && extranetDue;
    final fetchExtranetApprovals = context.hasExtranetToken &&
        notifications.notifyExtranetApprovals &&
        extranetDue;

    final tamInterval = effectiveTamInterval(prefs);
    final tamDue = _isDue(
      lastCheckAt: context.lastTAMCheckAt,
      minimumInterval: tamInterval,
      now: context.now,
    );
    final fetchTAMGrades =
        context.hasTAMSession && notifications.notifyNewGrades && tamDue;

    final lessonsDue = _isDue(
      lastCheckAt: context.lastLessonsCheckAt,
      minimumInterval: lessonsMinimumInterval,
      now: context.now,
    );
    final inSchoolWindow = isSchoolLessonAlertWindow(
      now: context.now,
      schoolWeekdays: prefs.schoolWeekdays,
      timeZoneId: context.timeZoneId,
    );
    final fetchLessonICS = notifications.notifyCancelledSchoolLessons &&
        hasAnyLessonFeed(prefs) &&
        inSchoolWindow &&
        lessonsDue;

    final sbbDue = _isDue(
      lastCheckAt: context.lastSBBCheckAt,
      minimumInterval: sbbMinimumInterval,
      now: context.now,
    );
    final commutePeriod = activeCommuteWindow(
      now: context.now,
      commute: prefs.commute,
      timeZoneId: context.timeZoneId,
    );
    final canFetchSBB = notifications.notifyCancelledTrains &&
        prefs.commute.mode == CommuteMode.sbbAPI &&
        prefs.commute.hasConfiguredRoute &&
        sbbDue;
    final fetchSBBCommute = canFetchSBB && commutePeriod != null;
    final resolvedPeriod = fetchSBBCommute ? commutePeriod : null;

    if (!fetchExtranetGrades &&
        !fetchExtranetApprovals &&
        !fetchTAMGrades &&
        !fetchLessonICS &&
        !fetchSBBCommute) {
      return const BackgroundRefreshPlan(
        bailoutReason: BackgroundRefreshBailoutReason.nothingScheduledOrDue,
      );
    }

    return BackgroundRefreshPlan(
      bailoutReason: null,
      fetchExtranetGrades: fetchExtranetGrades,
      fetchExtranetApprovals: fetchExtranetApprovals,
      fetchTAMGrades: fetchTAMGrades,
      fetchLessonICS: fetchLessonICS,
      fetchSBBCommute: fetchSBBCommute,
      sbbCommutePeriod: resolvedPeriod,
    );
  }

  static Duration effectiveTamInterval(DisplayPreferences preferences) =>
      Duration(
        minutes: DisplayPreferences.normalizeTamSyncInterval(
          preferences.tamBackgroundSyncIntervalMinutes,
        ),
      );

  static DateTime? nextEarliestBeginDate({
    required DateTime from,
    required DisplayPreferences preferences,
    String timeZoneId = 'Europe/Zurich',
  }) {
    if (!hasAnyBackgroundCategoryEnabled(preferences.notifications)) {
      return null;
    }

    final nowUtc = from.toUtc();
    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;
    final z = _inTimeZone(nowUtc, timeZoneId);
    final hour = z.hour;

    if (hour >= 22 || hour < 6) {
      final targetDayOffset = hour >= 22 ? 1 : 0;
      final nextMorning = ZurichTime.wallClockToUtc(
        z.year,
        z.month,
        z.day + targetDayOffset,
        6,
        0,
        0,
        0,
        loc,
      );
      if (nextMorning.isAfter(nowUtc)) {
        return nextMorning;
      }
      return nowUtc.add(const Duration(hours: 1));
    }

    var delay = const Duration(hours: 1);

    if (preferences.notifications.notifyCancelledTrains &&
        preferences.commute.mode == CommuteMode.sbbAPI &&
        preferences.commute.hasConfiguredRoute &&
        activeCommuteWindow(
              now: nowUtc,
              commute: preferences.commute,
              timeZoneId: timeZoneId,
            ) !=
            null) {
      delay = sbbMinimumInterval;
    } else if (preferences.notifications.notifyCancelledSchoolLessons &&
        hasAnyLessonFeed(preferences) &&
        isSchoolLessonAlertWindow(
          now: nowUtc,
          schoolWeekdays: preferences.schoolWeekdays,
          timeZoneId: timeZoneId,
        )) {
      delay = lessonsMinimumInterval;
    }

    if (preferences.notifications.notifyNewGrades &&
        (preferences.tam.isConnected ||
            preferences.tam.vocationalIsConnected)) {
      final tamInterval = effectiveTamInterval(preferences);
      if (tamInterval < delay) {
        delay = tamInterval;
      }
    }

    return nowUtc.add(delay);
  }

  static String normalizedHHmm(String raw, {required String fallback}) {
    final trimmed = raw.trim();
    final totalMinutes = _minutesSinceMidnight(trimmed);
    if (totalMinutes == null) return fallback;
    final h = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final m = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  static bool hasAnyLessonFeed(DisplayPreferences preferences) {
    final hasICS = preferences.icsTimetableURL.trim().isNotEmpty;
    final hasTAM = preferences.tam.stundenplanICSURL.trim().isNotEmpty;
    final hasVocTAM = preferences.tam.vocationalICSURL.trim().isNotEmpty;
    return hasICS || hasTAM || hasVocTAM;
  }

  static bool _isDue({
    required DateTime? lastCheckAt,
    required Duration minimumInterval,
    required DateTime now,
  }) {
    if (lastCheckAt == null) return true;
    final lastUtc = lastCheckAt.toUtc();
    final nowUtc = now.toUtc();
    if (lastUtc.isAfter(nowUtc)) return true;
    return nowUtc.difference(lastUtc) >= minimumInterval;
  }

  static int? _minutesSinceMidnight(String value) {
    final trimmed = value.trim();
    final parts = trimmed.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour >= 24 ||
        minute < 0 ||
        minute >= 60) {
      return null;
    }
    return hour * 60 + minute;
  }

  static DateTime _inTimeZone(DateTime instant, String timeZoneId) {
    return ZurichTime.inTimeZone(instant, timeZoneId);
  }
}
