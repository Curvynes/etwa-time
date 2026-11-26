import '../../core/zurich_time.dart';
import '../models/commute_weather_models.dart';
import '../models/extranet_models.dart';
import '../models/moodle_models.dart';
import '../models/sync_metadata.dart';
import '../models/unified_models.dart';
import 'ics_parser.dart';

class OutlookFeedEvents {
  const OutlookFeedEvents({
    required this.feedName,
    required this.isOutlook,
    required this.events,
  });

  final String feedName;
  final bool isOutlook;
  final List<ICSEvent> events;
}

/// Filters out all-day institutional holiday / teacher-training notices
/// outside the current and next ISO week so Agenda and Dashboard views stay focused.
abstract final class CalendarNoticeFilter {
  static const List<String> _noticeKeywords = [
    'ferien',
    'weiterbildung',
    'lehrperson',
    'schulfrei',
    'unterrichtsfrei',
    'feiertag',
    'brückentag',
    'brueckentag',
    'brücke',
    'holiday',
    'vacation',
    'teacher training',
    'in-service',
    'no school',
    'school closed',
    'keine schule',
  ];

  static bool isInstitutionalAllDayNotice(UnifiedCalendarEvent event) {
    if (!event.isAllDay) return false;
    final haystack = '${event.title} ${event.subtitle ?? ''}'.toLowerCase();
    return _noticeKeywords.any(haystack.contains);
  }

  static bool isWithinCurrentOrNextWeek(
    UnifiedCalendarEvent event, {
    DateTime? now,
  }) {
    final reference = ZurichTime.toZurich(now ?? DateTime.now());
    final mon = DateTime(
      reference.year,
      reference.month,
      reference.day - (reference.weekday - 1),
    );
    final weekStartUtc = ZurichTime.wallClockToUtc(mon.year, mon.month, mon.day);
    final windowEnd = ZurichTime.addZurichDays(weekStartUtc, 14);
    final effectiveEnd = event.endDate.isAfter(event.startDate)
        ? event.endDate
        : ZurichTime.addZurichDays(event.startDate, 1);
    return event.startDate.isBefore(windowEnd) &&
        effectiveEnd.isAfter(weekStartUtc);
  }

  static bool shouldShowInAgendaOrOverview(
    UnifiedCalendarEvent event, {
    DateTime? now,
  }) {
    if (!isInstitutionalAllDayNotice(event)) return true;
    return isWithinCurrentOrNextWeek(event, now: now);
  }
}

/// Combines verified Moodle calendar events, Moodle assignment deadlines, Extranet recurring school days,
/// and optional `.ics` / TAM timetable lessons into a unified, source-tagged calendar list.
abstract final class CalendarAggregator {
  static List<UnifiedCalendarEvent> buildUnifiedEvents({
    ExtranetDashboardSnapshot? extranet,
    MoodleSnapshot? moodle,
    List<ICSEvent> icsEvents = const [],
    bool includeExtranetSchoolDays = true,
    List<DeviceCalendarEvent> deviceEvents = const [],
    List<OutlookFeedEvents> outlookFeedEvents = const [],
    List<ManualExamEntry> manualExams = const [],
    List<ICSEvent> tamEvents = const [],
    DateTime? now,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final events = <UnifiedCalendarEvent>[];

    // Track Moodle calendar assignment instances & title+day pairs to avoid duplicating deadlines.
    final moodleCoveredAssignmentIDs = <int>{};
    final moodleCoveredTitleDayKeys = <String>{};

    if (moodle != null) {
      for (final item in moodle.calendarEvents) {
        if (item.moduleName == 'assign' && item.instanceID != null) {
          moodleCoveredAssignmentIDs.add(item.instanceID!);
        }
        final dayKey = _titleDayKey(item.name, item.startDate);
        moodleCoveredTitleDayKeys.add(dayKey);

        final CalendarEventCategory category;
        final normalizedTitle = item.name.toLowerCase();
        if (item.moduleName == 'assign' || item.eventType == 'due') {
          category = CalendarEventCategory.deadline;
        } else if (item.moduleName == 'quiz' ||
            normalizedTitle.contains('prüfung') ||
            normalizedTitle.contains('exam') ||
            normalizedTitle.contains('test')) {
          category = CalendarEventCategory.exam;
        } else {
          category = CalendarEventCategory.event;
        }

        events.add(
          UnifiedCalendarEvent(
            id: 'moodle-cal-${item.id}',
            title: item.name,
            subtitle: item.courseName,
            location:
                (item.location != null && item.location!.isNotEmpty)
                    ? item.location
                    : null,
            startDate: item.startDate,
            endDate: item.endDate,
            isAllDay: false,
            source: DataSourceKind.moodle,
            category: category,
            courseID: item.courseID,
            url: item.url,
          ),
        );
      }

      for (final assignment in moodle.assignments) {
        final dueDate = assignment.dueDate;
        if (dueDate == null) continue;
        final dayKey = _titleDayKey(assignment.name, dueDate);
        if (moodleCoveredAssignmentIDs.contains(assignment.id) ||
            moodleCoveredTitleDayKeys.contains(dayKey)) {
          continue;
        }

        events.add(
          UnifiedCalendarEvent(
            id: 'moodle-assign-${assignment.id}',
            title: assignment.name,
            subtitle: assignment.courseName,
            location: null,
            startDate: dueDate,
            endDate: dueDate,
            isAllDay: false,
            source: DataSourceKind.moodle,
            category: CalendarEventCategory.deadline,
            courseID: assignment.courseID,
            url: assignment.webURL,
          ),
        );
      }
    }

    for (final item in icsEvents) {
      events.add(
        _unifiedTimetableEvent(
          item,
          idPrefix: 'ics',
          source: DataSourceKind.icsTimetable,
        ),
      );
    }

    for (final item in tamEvents) {
      events.add(
        _unifiedTimetableEvent(
          item,
          idPrefix: 'tam',
          source: DataSourceKind.tamIntranet,
        ),
      );
    }

    final schoolDay = extranet?.profile?.schoolDay;
    if (includeExtranetSchoolDays &&
        schoolDay != null &&
        schoolDay.weekdays.isNotEmpty) {
      final startAnchor = ZurichTime.startOfDayUtc(
        ZurichTime.addZurichDays(referenceNow, -14),
      );
      final timetableEvents = [...tamEvents, ...icsEvents];

      for (var offset = 0; offset < 75; offset++) {
        final day = ZurichTime.addZurichDays(startAnchor, offset);
        final weekday = ZurichTime.gregorianWeekday(day);
        if (!schoolDay.weekdays.contains(weekday)) continue;
        if (timetableEvents
            .any((e) => ZurichTime.isSameZurichDay(e.startDate, day))) {
          continue;
        }

        final dayEnd = ZurichTime.addZurichDays(day, 1);
        final dayStamp = day.millisecondsSinceEpoch ~/ 1000;
        events.add(
          UnifiedCalendarEvent(
            id: 'extranet-schoolday-$dayStamp',
            title: schoolDay.displayLabel,
            subtitle: 'Recurring weekday from Extranet profile',
            location: extranet?.profile?.bbcLocation,
            startDate: day,
            endDate: dayEnd,
            isAllDay: true,
            source: DataSourceKind.extranet,
            category: CalendarEventCategory.schoolDay,
            courseID: null,
            url: null,
          ),
        );
      }
    }

    for (final item in deviceEvents) {
      final lowered = item.title.toLowerCase();
      final category = _isExamTitle(lowered)
          ? CalendarEventCategory.exam
          : CalendarEventCategory.event;
      final subtitle = item.calendarTitle.trim();

      final startStamp = item.startDate.millisecondsSinceEpoch ~/ 1000;
      events.add(
        UnifiedCalendarEvent(
          id: 'ek-${item.calendarID}-${item.id}-$startStamp',
          title: item.title,
          subtitle: subtitle.isEmpty ? null : subtitle,
          location: item.location,
          startDate: item.startDate,
          endDate: item.endDate.isAfter(item.startDate)
              ? item.endDate
              : item.startDate,
          isAllDay: item.isAllDay,
          source: item.isOutlookSource
              ? DataSourceKind.outlook
              : DataSourceKind.deviceCalendar,
          category: category,
          courseID: null,
          url: item.url,
        ),
      );
    }

    for (final feed in outlookFeedEvents) {
      for (final item in feed.events) {
        final lowered = item.title.toLowerCase();
        final category = _isExamTitle(lowered)
            ? CalendarEventCategory.exam
            : CalendarEventCategory.event;
        final subtitle = feed.feedName.trim();

        events.add(
          UnifiedCalendarEvent(
            id: 'feed-${feed.feedName}-${item.id}',
            title: item.title,
            subtitle: subtitle.isEmpty ? null : subtitle,
            location: item.location,
            startDate: item.startDate,
            endDate: item.endDate,
            isAllDay: item.isAllDay,
            source: feed.isOutlook
                ? DataSourceKind.outlook
                : DataSourceKind.icsTimetable,
            category: category,
            courseID: null,
            url: null,
            isCancelled: item.isCancelled,
          ),
        );
      }
    }

    for (final exam in manualExams) {
      final end = exam.date.add(const Duration(hours: 1));
      events.add(
        UnifiedCalendarEvent(
          id: 'manual-exam-${exam.id}',
          title: exam.title,
          subtitle: exam.subject,
          location: exam.location,
          startDate: exam.date,
          endDate: end,
          isAllDay: false,
          source: DataSourceKind.extranet,
          category: CalendarEventCategory.exam,
          courseID: null,
          url: null,
        ),
      );
    }

    events.sort((lhs, rhs) {
      final cmp = lhs.startDate.compareTo(rhs.startDate);
      if (cmp != 0) return cmp;
      return lhs.title.toLowerCase().compareTo(rhs.title.toLowerCase());
    });

    // Legacy TAM imports may contain the same lesson twice with different IDs.
    final seenContent = <String>{};
    final unique = <UnifiedCalendarEvent>[];
    for (final event in events) {
      final title = event.title.trim().split(RegExp(r'\s+')).join(' ').toLowerCase();
      final startTs = event.startDate.millisecondsSinceEpoch / 1000.0;
      final endTs = event.endDate.millisecondsSinceEpoch / 1000.0;
      final key =
          '${event.source.rawValue}|$title|$startTs|$endTs|${event.location ?? ''}|${event.isCancelled}';
      if (seenContent.add(key)) {
        unique.add(event);
      }
    }

    // Ensure unique IDs while preserving original IDs for first occurrences.
    final seenIDCounts = <String, int>{};
    return unique.map((event) {
      final count = seenIDCounts[event.id] ?? 0;
      seenIDCounts[event.id] = count + 1;
      if (count == 0) return event;
      return event.copyWith(id: '${event.id}#$count');
    }).toList();
  }

  static UnifiedCalendarEvent _unifiedTimetableEvent(
    ICSEvent item, {
    required String idPrefix,
    required DataSourceKind source,
  }) {
    final lowered = item.title.toLowerCase();
    final category = (_isExamTitle(lowered) || lowered.contains('lb'))
        ? CalendarEventCategory.exam
        : CalendarEventCategory.lesson;
    return UnifiedCalendarEvent(
      id: '$idPrefix-${item.id}',
      title: item.title,
      subtitle: item.notes,
      location: item.location,
      startDate: item.startDate,
      endDate: item.endDate,
      isAllDay: item.isAllDay,
      source: source,
      category: category,
      courseID: null,
      url: null,
      isCancelled: item.isCancelled,
    );
  }

  static bool _isExamTitle(String loweredTitle) {
    return loweredTitle.contains('prüfung') ||
        loweredTitle.contains('exam') ||
        loweredTitle.contains('test') ||
        loweredTitle.contains('klausur') ||
        loweredTitle.contains('lb ') ||
        loweredTitle.startsWith('lb');
  }

  static String _titleDayKey(String title, DateTime date) {
    final day = ZurichTime.startOfDayUtc(date);
    final normalizedTitle = title.trim().toLowerCase();
    return '${day.millisecondsSinceEpoch ~/ 1000}::$normalizedTitle';
  }
}
