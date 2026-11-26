import 'package:intl/intl.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Unified announcement entry shown in the Dashboard announcements widget.
class DashboardAnnouncementItem {
  const DashboardAnnouncementItem({
    required this.id,
    required this.title,
    required this.body,
    required this.subtitle,
    this.date,
    required this.source,
    this.course,
    this.extranetURL,
  });

  final String id;
  final String title;
  final String body;
  final String subtitle;
  final DateTime? date;
  final DataSourceKind source;
  final MoodleCourse? course;
  final String? extranetURL;
}

/// Presentation view-model backing [DashboardView].
class DashboardViewModel {
  const DashboardViewModel(this.store);

  final AppStore store;

  L10n get l10n => L10n(store.preferences.language);

  String get headerDateText {
    final nowZurich = ZurichTime.toZurich(DateTime.now());
    try {
      return DateFormat('EEEE, d. MMMM', store.preferences.language.localeTag)
          .format(nowZurich);
    } catch (_) {
      return DateFormat('EEEE, d. MMMM').format(nowZurich);
    }
  }

  List<UnifiedCalendarEvent> get todayEvents {
    final now = DateTime.now();
    return store.unifiedCalendarEvents
        .where(
          (e) =>
              ZurichTime.isSameZurichDay(e.startDate, now) &&
              CalendarNoticeFilter.shouldShowInAgendaOrOverview(e),
        )
        .toList();
  }

  List<UnifiedCalendarEvent> get upcomingEvents {
    final now = DateTime.now().toUtc();
    return store.unifiedCalendarEvents
        .where(
          (e) =>
              !e.endDate.isBefore(now) &&
              CalendarNoticeFilter.shouldShowInAgendaOrOverview(e),
        )
        .take(5)
        .toList();
  }

  List<UnifiedCalendarEvent> get upcomingExams {
    final now = DateTime.now().toUtc();
    return store.unifiedCalendarEvents
        .where(
          (e) =>
              e.category == CalendarEventCategory.exam &&
              !e.endDate.isBefore(now),
        )
        .take(5)
        .toList();
  }

  List<DashboardWidgetKind> get enabledWidgets => store
      .preferences.dashboardWidgets
      .where((w) => w.isEnabled)
      .map((w) => w.kind)
      .toList();

  bool get hasAnyOverviewContent {
    final prefs = store.preferences;
    return store.hasAnyConnection ||
        store.extranetSnapshot != null ||
        store.moodleSnapshot != null ||
        store.unifiedCalendarEvents.isNotEmpty ||
        prefs.commute.hasConfiguredRoute ||
        prefs.commute.manualTrains.isNotEmpty ||
        prefs.weather.homePlace != null ||
        prefs.weather.workplacePlace != null ||
        prefs.manualExams.isNotEmpty ||
        prefs.reminders.isNotEmpty;
  }

  List<PersonalReminder> get orderedReminders {
    final open = store.preferences.reminders
        .where((r) => !r.isCompleted)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final completed = store.preferences.reminders
        .where((r) => r.isCompleted)
        .toList()
      ..sort((a, b) => b.dueDate.compareTo(a.dueDate));
    return [...open, ...completed];
  }

  int get openRemindersCount =>
      store.preferences.reminders.where((r) => !r.isCompleted).length;

  List<SBBConnection> get displayedSBBConnections {
    final connections = List<SBBConnection>.from(store.sbbConnections);
    final preferred = store.preferences.commute.preferredTrainSignature;
    if (preferred != null && preferred.isNotEmpty) {
      final pinnedIdx =
          connections.indexWhere((c) => c.signature == preferred);
      if (pinnedIdx >= 0) {
        final pinned = connections.removeAt(pinnedIdx);
        connections.insert(0, pinned);
      }
    }
    return connections.take(3).toList();
  }

  List<MoodleAssignment> get upcomingAssignments {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(hours: 12));
    final list = (store.moodleSnapshot?.assignments ?? const [])
        .where((a) => a.dueDate != null && !a.dueDate!.isBefore(cutoff))
        .toList()
      ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    return list.take(5).toList();
  }

  List<DashboardAnnouncementItem> get recentAnnouncements {
    final items = <DashboardAnnouncementItem>[];
    final courseLookup = <int, MoodleCourse>{
      for (final c in store.moodleSnapshot?.courses ?? const <MoodleCourse>[])
        c.id: c,
    };

    for (final announcement
        in (store.moodleSnapshot?.announcements ?? const <MoodleAnnouncement>[])
            .take(6)) {
      final subtitle = [announcement.courseName, announcement.authorName]
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join(' · ');
      items.add(
        DashboardAnnouncementItem(
          id: 'moodle-${announcement.id}',
          title: announcement.subject,
          body: announcement.cleanMessage,
          subtitle: subtitle,
          date: announcement.createdAt,
          source: DataSourceKind.moodle,
          course: courseLookup[announcement.courseID],
        ),
      );
    }

    for (final notification
        in (store.extranetSnapshot?.notifications ??
                const <ExtranetNotification>[])
            .take(6)) {
      items.add(
        DashboardAnnouncementItem(
          id: 'extranet-${notification.id}',
          title: notification.title,
          body: notification.message,
          subtitle: notification.seen ? 'Extranet' : 'Extranet · Unread',
          date: notification.createdAt,
          source: DataSourceKind.extranet,
          extranetURL: notification.url,
        ),
      );
    }

    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    items.sort(
      (a, b) => (b.date ?? epoch).compareTo(a.date ?? epoch),
    );
    return items.take(5).toList();
  }

  List<MoodleCourse> get quickAccessCourses =>
      (store.moodleSnapshot?.courses ?? const <MoodleCourse>[]).take(4).toList();

  ExtranetGrade? get latestGrade {
    final grades = store.combinedGrades;
    if (grades.isEmpty) return null;
    return grades.first;
  }

  String get heroTitle {
    final customName = store.preferences.userDisplayName.trim();
    if (customName.isNotEmpty) return l10n.greeting(customName);
    final forename = store.extranetSnapshot?.profile?.forename.trim();
    if (forename != null && forename.isNotEmpty) return l10n.greeting(forename);
    final moodleName = store.moodleSnapshot?.siteInfo?.fullName.trim();
    if (moodleName != null && moodleName.isNotEmpty) {
      return l10n.greeting(moodleName);
    }
    return l10n.greeting(null);
  }

  String? get syncBadgeText {
    final lastSync = store.lastOverallSyncDate;
    if (lastSync == null) return null;
    final time = ZurichTime.formatHHmm(lastSync);
    return store.isDisplayingAnyCachedData
        ? l10n.cachedAt(time)
        : l10n.syncedAt(time);
  }

  List<MetricTileData> get keyMetrics {
    final String hoursValue;
    final String? hoursDetail;
    final summary = store.workingHoursSummary;
    if (summary != null) {
      hoursValue = WorkingHoursSummary.formatMinutes(summary.todayMinutes);
      if (summary.flextimeSeconds != null) {
        hoursDetail =
            'Flex ${WorkingHoursSummary.formatSeconds(summary.flextimeSeconds!)}';
      } else if (summary.hasOpenIntervalToday) {
        hoursDetail = l10n.ongoing;
      } else {
        hoursDetail = l10n.today;
      }
    } else {
      hoursValue = '-';
      hoursDetail = store.extranetConnection.isConnected ? l10n.noData : 'Extranet';
    }

    final latest = latestGrade;
    final String gradeValue;
    final String? gradeDetail;
    if (latest != null) {
      gradeValue = GradeBadge.format(latest.grade);
      gradeDetail = latest.moduleName;
    } else {
      gradeValue = '-';
      gradeDetail =
          store.extranetConnection.isConnected ? l10n.noGradesShort : 'Extranet';
    }

    final String deadlineValue;
    final String? deadlineDetail;
    if (store.moodleSnapshot != null) {
      final assignments = upcomingAssignments;
      deadlineValue = '${assignments.length}';
      final next = assignments.isNotEmpty ? assignments.first.dueDate : null;
      deadlineDetail = next != null
          ? _formatRelativeDeadline(next, store.preferences.language)
          : l10n.upcomingShort;
    } else {
      deadlineValue = '-';
      deadlineDetail =
          store.moodleConnection.isConnected ? l10n.noData : 'Moodle';
    }

    return [
      MetricTileData(
        id: 'hours',
        label: l10n.metricHoursToday,
        value: hoursValue,
        detail: hoursDetail,
        tone: MetricTone.neutral,
      ),
      MetricTileData(
        id: 'grade',
        label: l10n.metricLatestGrade,
        value: gradeValue,
        detail: gradeDetail,
        tone: latest != null
            ? (latest.isPassing ? MetricTone.positive : MetricTone.critical)
            : MetricTone.neutral,
      ),
      MetricTileData(
        id: 'deadlines',
        label: l10n.metricDeadlines,
        value: deadlineValue,
        detail: deadlineDetail,
        tone: MetricTone.brand,
      ),
    ];
  }

  static String _formatRelativeDeadline(DateTime due, AppLanguage language) {
    final diff = due.toUtc().difference(DateTime.now().toUtc());
    final isDe = language == AppLanguage.german;
    if (diff.isNegative) {
      final abs = diff.abs();
      if (abs.inHours < 1) {
        final mins = abs.inMinutes.clamp(1, 59);
        return isDe ? 'vor $mins Min.' : '${mins}m ago';
      }
      final hrs = abs.inHours;
      return isDe ? 'vor $hrs Std.' : '${hrs}h ago';
    }
    if (diff.inDays >= 1) {
      final days = diff.inDays;
      return isDe
          ? 'in $days ${days == 1 ? 'Tag' : 'Tagen'}'
          : 'in ${days}d';
    }
    if (diff.inHours >= 1) {
      final hrs = diff.inHours;
      return isDe ? 'in $hrs Std.' : 'in ${hrs}h';
    }
    final mins = diff.inMinutes.clamp(1, 59);
    return isDe ? 'in $mins Min.' : 'in ${mins}m';
  }
}
