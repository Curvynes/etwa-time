import '../../core/app_strings.dart';
import '../../core/flexible_parsing.dart';
import '../../core/zurich_time.dart';
import '../models/commute_weather_models.dart';
import '../models/extranet_models.dart';
import '../models/unified_models.dart';
import 'ics_parser.dart';

enum NotificationCategory {
  newGrade('newGrade'),
  cancelledSchoolLesson('cancelledSchoolLesson'),
  cancelledOrDelayedTrain('cancelledOrDelayedTrain'),
  extranetApproval('extranetApproval'),
  monthlyTimeSubmission('monthlyTimeSubmission'),
  personalReminder('personalReminder');

  const NotificationCategory(this.rawValue);

  final String rawValue;

  String toJson() => rawValue;

  static NotificationCategory fromJson(dynamic value) {
    if (value is String) {
      for (final cat in NotificationCategory.values) {
        if (cat.rawValue == value) return cat;
      }
    }
    return NotificationCategory.newGrade;
  }
}

class LocalNotificationPayload {
  const LocalNotificationPayload({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
  });

  final String id;
  final NotificationCategory category;
  final String title;
  final String body;

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.toJson(),
        'title': title,
        'body': body,
      };

  factory LocalNotificationPayload.fromJson(Map<String, dynamic> json) {
    return LocalNotificationPayload(
      id: json['id'] as String? ?? '',
      category: NotificationCategory.fromJson(json['category']),
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LocalNotificationPayload &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          category == other.category &&
          title == other.title &&
          body == other.body;

  @override
  int get hashCode => Object.hash(id, category, title, body);
}

class ZurichDateComponents {
  const ZurichDateComponents({
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.minute,
    this.timeZoneId = 'Europe/Zurich',
  });

  final int year;
  final int month;
  final int day;
  final int hour;
  final int minute;
  final String timeZoneId;

  DateTime toUtcDateTime() {
    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;
    return ZurichTime.wallClockToUtc(year, month, day, hour, minute, 0, 0, loc);
  }

  Map<String, dynamic> toJson() => {
        'year': year,
        'month': month,
        'day': day,
        'hour': hour,
        'minute': minute,
        'timeZoneId': timeZoneId,
      };

  factory ZurichDateComponents.fromJson(Map<String, dynamic> json) {
    return ZurichDateComponents(
      year: (json['year'] as num?)?.toInt() ?? 1970,
      month: (json['month'] as num?)?.toInt() ?? 1,
      day: (json['day'] as num?)?.toInt() ?? 1,
      hour: (json['hour'] as num?)?.toInt() ?? 0,
      minute: (json['minute'] as num?)?.toInt() ?? 0,
      timeZoneId: json['timeZoneId'] as String? ?? 'Europe/Zurich',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ZurichDateComponents &&
          runtimeType == other.runtimeType &&
          year == other.year &&
          month == other.month &&
          day == other.day &&
          hour == other.hour &&
          minute == other.minute &&
          timeZoneId == other.timeZoneId;

  @override
  int get hashCode =>
      Object.hash(year, month, day, hour, minute, timeZoneId);
}

class ScheduledNotificationSpec {
  const ScheduledNotificationSpec({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.triggerDateComponents,
    required this.scheduledAt,
  });

  final String id;
  final NotificationCategory category;
  final String title;
  final String body;
  final ZurichDateComponents triggerDateComponents;
  final DateTime scheduledAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.toJson(),
        'title': title,
        'body': body,
        'triggerDateComponents': triggerDateComponents.toJson(),
        'scheduledAt': FlexibleDateParser.toIsoString(scheduledAt),
      };

  factory ScheduledNotificationSpec.fromJson(Map<String, dynamic> json) {
    final comps = json['triggerDateComponents'] is Map<String, dynamic>
        ? ZurichDateComponents.fromJson(
            json['triggerDateComponents'] as Map<String, dynamic>,
          )
        : const ZurichDateComponents(
            year: 1970,
            month: 1,
            day: 1,
            hour: 0,
            minute: 0,
          );
    return ScheduledNotificationSpec(
      id: json['id'] as String? ?? '',
      category: NotificationCategory.fromJson(json['category']),
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      triggerDateComponents: comps,
      scheduledAt: FlexibleDateParser.parse(json['scheduledAt']) ??
          comps.toUtcDateTime(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledNotificationSpec &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          category == other.category &&
          title == other.title &&
          body == other.body &&
          triggerDateComponents == other.triggerDateComponents &&
          scheduledAt == other.scheduledAt;

  @override
  int get hashCode => Object.hash(
        id,
        category,
        title,
        body,
        triggerDateComponents,
        scheduledAt,
      );
}

/// Pure, unit-testable snapshot diffing and local schedule planner for Bbc Student notifications.
abstract final class SyncChangeDetector {
  static const int severeTrainDelayMinutes = 5;

  static const List<String> _approvalKeywords = [
    'notenabzug',
    'notenauszug',
    'notenblatt',
    'zeugnis',
    'freigabe',
    'freigegeben',
    'genehmig',
    'bestätig',
    'monatsabschluss',
    'abschluss',
    'approval',
    'approved',
    'released',
    'report',
    'gradebook',
    'completion',
    'abzug',
    'auszug',
  ];

  static List<LocalNotificationPayload> detectExtranetChanges({
    required ExtranetDashboardSnapshot? previous,
    required ExtranetDashboardSnapshot current,
    required NotificationPreferences preferences,
    required AppLanguage language,
  }) {
    if (!preferences.isEnabled || previous == null) return const [];

    final payloads = <LocalNotificationPayload>[];

    if (preferences.notifyNewGrades) {
      payloads.addAll(
        _newGradePayloads(
          previous: previous.grades,
          current: current.grades,
          language: language,
          idPrefix: 'grade',
          sourceLabel: 'Extranet',
        ),
      );
    }

    if (preferences.notifyExtranetApprovals) {
      final previousStates = <String, MonthlyCompletionState>{};
      for (final c in previous.monthlyCompletions) {
        previousStates.putIfAbsent(c.id, () => c.state);
      }

      for (final completion in current.monthlyCompletions) {
        final prevState = previousStates[completion.id];
        final monthLabel = _formattedMonth(completion, language);

        if (completion.state == MonthlyCompletionState.released &&
            prevState != MonthlyCompletionState.released) {
          final title = language == AppLanguage.german
              ? 'Monatsabschluss freigegeben'
              : 'Monthly Timesheet Approved';
          final body = language == AppLanguage.german
              ? 'Dein Monatsabschluss ($monthLabel) wurde im Extranet freigegeben.'
              : 'Your monthly timesheet ($monthLabel) was released in Extranet.';
          payloads.add(
            LocalNotificationPayload(
              id: 'completion-released-${completion.id}',
              category: NotificationCategory.extranetApproval,
              title: title,
              body: body,
            ),
          );
        } else if (completion.state == MonthlyCompletionState.rejected &&
            prevState != MonthlyCompletionState.rejected) {
          final title = language == AppLanguage.german
              ? 'Monatsabschluss abgelehnt'
              : 'Monthly Timesheet Rejected';
          final body = language == AppLanguage.german
              ? 'Dein Monatsabschluss ($monthLabel) erfordert eine Korrektur.'
              : 'Your monthly timesheet ($monthLabel) requires a correction.';
          payloads.add(
            LocalNotificationPayload(
              id: 'completion-rejected-${completion.id}',
              category: NotificationCategory.extranetApproval,
              title: title,
              body: body,
            ),
          );
        }
      }

      final previousNotificationIDs =
          previous.notifications.map((n) => n.id).toSet();
      for (final notification in current.notifications) {
        if (previousNotificationIDs.contains(notification.id) ||
            notification.seen) {
          continue;
        }
        if (!_isApprovalOrReportNotification(notification)) continue;
        final bodyText = notification.message.trim();
        payloads.add(
          LocalNotificationPayload(
            id: 'extranet-notif-${notification.id}',
            category: NotificationCategory.extranetApproval,
            title: notification.title,
            body: bodyText.isEmpty ? notification.title : bodyText,
          ),
        );
      }
    }

    return payloads;
  }

  static List<LocalNotificationPayload> detectNewTAMGrades({
    required List<ExtranetGrade> previous,
    required List<ExtranetGrade> current,
    required NotificationPreferences preferences,
    required AppLanguage language,
  }) {
    if (!preferences.isEnabled ||
        !preferences.notifyNewGrades ||
        previous.isEmpty) {
      return const [];
    }
    return _newGradePayloads(
      previous: previous,
      current: current,
      language: language,
      idPrefix: 'tam-grade',
      sourceLabel: 'TAM',
    );
  }

  static List<LocalNotificationPayload> _newGradePayloads({
    required List<ExtranetGrade> previous,
    required List<ExtranetGrade> current,
    required AppLanguage language,
    required String idPrefix,
    required String sourceLabel,
  }) {
    final previousGradeIDs = previous.map((g) => g.id).toSet();
    final payloads = <LocalNotificationPayload>[];
    for (final grade in current) {
      if (previousGradeIDs.contains(grade.id)) continue;
      final trimmedModule = grade.moduleName?.trim();
      final module = (trimmedModule != null && trimmedModule.isNotEmpty)
          ? trimmedModule
          : (grade.moduleID.trim().isNotEmpty
              ? 'Module ${grade.moduleID}'
              : sourceLabel);
      final formatted = _formatGrade(grade.grade);
      final title = language == AppLanguage.german
          ? 'Neue Note: $module'
          : 'New Grade: $module';
      final body = language == AppLanguage.german
          ? 'Note $formatted wurde im $sourceLabel erfasst.'
          : 'Grade $formatted was recorded in $sourceLabel.';
      payloads.add(
        LocalNotificationPayload(
          id: '$idPrefix-${grade.id}',
          category: NotificationCategory.newGrade,
          title: title,
          body: body,
        ),
      );
    }
    return payloads;
  }

  static List<LocalNotificationPayload> detectCancelledLessons({
    required List<ICSEvent> previous,
    required List<ICSEvent> current,
    List<int> schoolWeekdays = const [2, 3],
    required NotificationPreferences preferences,
    required AppLanguage language,
    DateTime? minDate,
  }) {
    if (!preferences.isEnabled || !preferences.notifyCancelledSchoolLessons) {
      return const [];
    }

    final allowedWeekdays =
        (schoolWeekdays.isEmpty ? const [2, 3] : schoolWeekdays).toSet();
    final previouslyCancelledIDs =
        previous.where((e) => e.isCancelled).map((e) => e.id).toSet();

    final payloads = <LocalNotificationPayload>[];
    for (final event in current) {
      if (!event.isCancelled || previouslyCancelledIDs.contains(event.id)) {
        continue;
      }
      if (minDate != null && event.endDate.isBefore(minDate)) {
        continue;
      }
      final weekday = ZurichTime.gregorianWeekday(event.startDate);
      if (!allowedWeekdays.contains(weekday)) continue;

      final startText = ZurichTime.formatHHmm(event.startDate);
      final trimmedLoc = event.location?.trim();
      final locationSuffix =
          (trimmedLoc != null && trimmedLoc.isNotEmpty) ? ' · $trimmedLoc' : '';

      final title = language == AppLanguage.german
          ? 'Lektion fällt aus: ${event.title}'
          : 'Lesson Cancelled: ${event.title}';
      final body = language == AppLanguage.german
          ? 'Stundenplan ab $startText$locationSuffix wurde abgesagt.'
          : 'Scheduled lesson at $startText$locationSuffix is cancelled.';

      payloads.add(
        LocalNotificationPayload(
          id: 'lesson-cancelled-${event.id}',
          category: NotificationCategory.cancelledSchoolLesson,
          title: title,
          body: body,
        ),
      );
    }

    return payloads;
  }

  static List<LocalNotificationPayload> detectSBBDisruptions({
    required List<SBBConnection> previous,
    required List<SBBConnection> current,
    required NotificationPreferences preferences,
    required AppLanguage language,
    int severeDelayThresholdMinutes = severeTrainDelayMinutes,
  }) {
    if (!preferences.isEnabled || !preferences.notifyCancelledTrains) {
      return const [];
    }

    final previousByID = <String, ({bool isCancelled, int maxDelay})>{};
    final previousBySig = <String, ({bool isCancelled, int maxDelay})>{};
    for (final conn in previous) {
      final state = (
        isCancelled: conn.isCancelled,
        maxDelay: _maximumDelayMinutes(conn),
      );
      previousByID[conn.id] = state;
      previousBySig[conn.signature] = state;
    }

    final payloads = <LocalNotificationPayload>[];
    for (final conn in current) {
      final prev = previousByID[conn.id] ?? previousBySig[conn.signature];
      final route = '${conn.from.station.name} -> ${conn.to.station.name}';
      final maxDelay = _maximumDelayMinutes(conn);

      if (conn.isCancelled && (prev?.isCancelled != true)) {
        final title = language == AppLanguage.german
            ? 'Zugausfall: ${conn.primaryProduct}'
            : 'Train Cancelled: ${conn.primaryProduct}';
        final body = language == AppLanguage.german
            ? 'Verbindung $route fällt aus.'
            : 'Connection $route is cancelled.';
        payloads.add(
          LocalNotificationPayload(
            id: 'sbb-cancelled-${conn.id}',
            category: NotificationCategory.cancelledOrDelayedTrain,
            title: title,
            body: body,
          ),
        );
      } else if (maxDelay >= severeDelayThresholdMinutes &&
          (prev?.maxDelay ?? 0) < severeDelayThresholdMinutes) {
        final title = language == AppLanguage.german
            ? 'Verspätung +$maxDelay Min.: ${conn.primaryProduct}'
            : 'Delay +$maxDelay min: ${conn.primaryProduct}';
        final body = language == AppLanguage.german
            ? 'Verbindung $route hat +$maxDelay Minuten Verspätung.'
            : 'Connection $route is delayed by +$maxDelay minutes.';
        payloads.add(
          LocalNotificationPayload(
            id: 'sbb-delay-${conn.id}',
            category: NotificationCategory.cancelledOrDelayedTrain,
            title: title,
            body: body,
          ),
        );
      }
    }

    return payloads;
  }

  static List<ScheduledNotificationSpec> buildScheduledSpecs({
    required DisplayPreferences preferences,
    DateTime? now,
    String timeZoneId = 'Europe/Zurich',
  }) {
    if (!preferences.notifications.isEnabled) return const [];
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;

    final specs = <ScheduledNotificationSpec>[];

    if (preferences.notifications.notifyMonthlyTimeSubmission) {
      final monthlyDates = upcomingMonthlySubmissionDates(
        from: referenceNow,
        count: 3,
        timeZoneId: timeZoneId,
      );
      final title = preferences.language == AppLanguage.german
          ? 'Monatsabschluss Arbeitszeit'
          : 'Monthly Time Submission';
      final body = preferences.language == AppLanguage.german
          ? 'Monatsende steht bevor: Bitte Arbeitszeit im Bbc-Extranet prüfen und abgeben.'
          : 'Month end is approaching: please review and submit your working hours in BBCAG Extranet.';

      for (var offset = 0; offset < monthlyDates.length; offset++) {
        final date = monthlyDates[offset];
        final local = ZurichTime.toZurich(date);
        final comps = ZurichDateComponents(
          year: local.year,
          month: local.month,
          day: local.day,
          hour: local.hour,
          minute: local.minute,
          timeZoneId: loc.name,
        );
        specs.add(
          ScheduledNotificationSpec(
            id: 'bbc.monthly.$offset',
            category: NotificationCategory.monthlyTimeSubmission,
            title: title,
            body: body,
            triggerDateComponents: comps,
            scheduledAt: date,
          ),
        );
      }
    }

    if (preferences.notifications.notifyPersonalReminders) {
      final pendingReminders = preferences.reminders
          .where((r) =>
              !r.isCompleted &&
              r.notifyAtDeadline &&
              r.dueDate.isAfter(referenceNow))
          .toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

      final remainingCapacity = 60 - specs.length;
      if (remainingCapacity > 0) {
        for (final reminder in pendingReminders.take(remainingCapacity)) {
          final local = ZurichTime.toZurich(reminder.dueDate);
          final comps = ZurichDateComponents(
            year: local.year,
            month: local.month,
            day: local.day,
            hour: local.hour,
            minute: local.minute,
            timeZoneId: loc.name,
          );
          final detail = [reminder.subject, reminder.notes]
              .map((s) => s?.trim())
              .whereType<String>()
              .where((s) => s.isNotEmpty)
              .join(' · ');
          final body = detail.isEmpty
              ? (preferences.language == AppLanguage.german
                  ? 'Frist erreicht.'
                  : 'Reminder deadline reached.')
              : detail;

          specs.add(
            ScheduledNotificationSpec(
              id: 'bbc.reminder.${reminder.id}',
              category: NotificationCategory.personalReminder,
              title: reminder.title,
              body: body,
              triggerDateComponents: comps,
              scheduledAt: reminder.dueDate,
            ),
          );
        }
      }
    }

    return specs;
  }

  /// Computes upcoming month-end working-time hand-in reminder dates (last weekday of each month at 16:00 Zurich time).
  static List<DateTime> upcomingMonthlySubmissionDates({
    DateTime? from,
    int count = 3,
    String timeZoneId = 'Europe/Zurich',
  }) {
    final now = (from ?? DateTime.now()).toUtc();
    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;

    final results = <DateTime>[];
    var monthOffset = 0;
    while (results.length < count && monthOffset < 12) {
      final anchor = ZurichTime.addZurichMonths(now, monthOffset);
      final zAnchor = ZurichTime.toZurich(anchor);
      final lastDayNum = ZurichTime.daysInMonth(zAnchor.year, zAnchor.month);
      var candidateDay = lastDayNum;
      var candidate = ZurichTime.wallClockToUtc(
        zAnchor.year,
        zAnchor.month,
        candidateDay,
        16,
        0,
        0,
        0,
        loc,
      );

      // Step back from Sunday (1) or Saturday (7) to Friday.
      while (ZurichTime.gregorianWeekday(candidate) == 1 ||
          ZurichTime.gregorianWeekday(candidate) == 7) {
        candidateDay--;
        if (candidateDay < 1) break;
        candidate = ZurichTime.wallClockToUtc(
          zAnchor.year,
          zAnchor.month,
          candidateDay,
          16,
          0,
          0,
          0,
          loc,
        );
      }

      if (candidate.isAfter(now)) {
        results.add(candidate);
      }
      monthOffset++;
    }
    return results;
  }

  static int _maximumDelayMinutes(SBBConnection connection) {
    var maxDelay = 0;
    if ((connection.from.delay ?? 0) > maxDelay) {
      maxDelay = connection.from.delay!;
    }
    if ((connection.to.delay ?? 0) > maxDelay) {
      maxDelay = connection.to.delay!;
    }
    for (final section in connection.sections ?? const <SBBSection>[]) {
      if ((section.departure.delay ?? 0) > maxDelay) {
        maxDelay = section.departure.delay!;
      }
      if ((section.arrival.delay ?? 0) > maxDelay) {
        maxDelay = section.arrival.delay!;
      }
    }
    return maxDelay;
  }

  static bool _isApprovalOrReportNotification(
    ExtranetNotification notification,
  ) {
    final haystack = [
      notification.title,
      notification.message,
      notification.type ?? '',
    ].join(' ').toLowerCase();
    return _approvalKeywords.any(haystack.contains);
  }

  static String _formatGrade(double grade) {
    if (!grade.isFinite) return '-';
    final formatted = grade.toStringAsFixed(2);
    if (formatted.endsWith('0')) {
      return formatted.substring(0, formatted.length - 1);
    }
    return formatted;
  }

  static String _formattedMonth(
    MonthlyCompletion completion,
    AppLanguage language,
  ) {
    if (completion.affectingDate != null) {
      return L10n(language).formatMonthYear(
        ZurichTime.toZurich(completion.affectingDate!),
      );
    }
    return completion.rawAffectingDate ?? completion.id;
  }
}
