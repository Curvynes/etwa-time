import 'dart:math' as math;

import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../../app/app_store.dart';

enum CalendarWeekdayFocus {
  stundenplan,
  workCalendar,
  all,
}

class PositionedTimelineEvent {
  const PositionedTimelineEvent({
    required this.event,
    required this.startMinutes,
    required this.durationMinutes,
    required this.column,
    required this.columnCount,
  });

  final UnifiedCalendarEvent event;
  final double startMinutes;
  final double durationMinutes;
  final int column;
  final int columnCount;
}

class DayTimelineLayout {
  const DayTimelineLayout({
    required this.startHour,
    required this.endHour,
    required this.allDayEvents,
    required this.blocks,
  });

  final int startHour;
  final int endHour;
  final List<UnifiedCalendarEvent> allDayEvents;
  final List<PositionedTimelineEvent> blocks;

  /// Computes non-overlapping column positions and visible hour bounds for
  /// a single day's events in Europe/Zurich wall-clock time.
  /// Events shorter than [minVisualMinutes] reserve enough vertical slot height
  /// so their rendered card cannot overlap a closely following event.
  static DayTimelineLayout compute(
    List<UnifiedCalendarEvent> events, {
    bool compactRange = false,
    double minVisualMinutes = 26.0,
  }) {
    final allDay = <UnifiedCalendarEvent>[];
    final items = <_TimedSpan>[];

    for (final event in events) {
      if (event.isAllDay) {
        allDay.add(event);
        continue;
      }
      final zStart = ZurichTime.toZurich(event.startDate);
      final sMin = (zStart.hour * 60 + zStart.minute).toDouble();
      final maxDayRemain = math.max(15, 24 * 60 - zStart.hour * 60 - zStart.minute);
      final diffMin = event.endDate.isAfter(event.startDate)
          ? event.endDate.difference(event.startDate).inMinutes
          : 30;
      final dur = diffMin.clamp(15, maxDayRemain).toDouble();
      final visualEnd = sMin + math.max(dur, minVisualMinutes);
      items.add(
        _TimedSpan(
          event: event,
          sMin: sMin,
          eMin: sMin + dur,
          visualEnd: visualEnd,
          dur: dur,
        ),
      );
    }

    if (items.isEmpty) {
      return DayTimelineLayout(
        startHour: 6,
        endHour: 18,
        allDayEvents: allDay,
        blocks: const [],
      );
    }

    items.sort((a, b) {
      final cmp = a.sMin.compareTo(b.sMin);
      if (cmp != 0) return cmp;
      return b.dur.compareTo(a.dur);
    });

    var minSMin = items.first.sMin;
    var maxEMin = items.first.eMin;
    for (final item in items) {
      if (item.sMin < minSMin) minSMin = item.sMin;
      if (item.eMin > maxEMin) maxEMin = item.eMin;
    }

    final earliestHour = (minSMin ~/ 60).clamp(0, 23);
    final latestEndHour = ((maxEMin + 59.999) ~/ 60).clamp(earliestHour + 1, 24);
    final int startHour;
    final int endHour;
    if (compactRange) {
      startHour = earliestHour;
      endHour = latestEndHour;
    } else {
      startHour = earliestHour < 6 ? earliestHour : 6;
      endHour = latestEndHour > 18 ? latestEndHour : 18;
    }

    // Group into connected overlap clusters using visualEnd so short 15-min
    // blocks that inflate visually never overlap the next event.
    final clusters = <List<_TimedSpan>>[];
    var currentCluster = <_TimedSpan>[];
    var clusterEnd = -1.0;

    for (final item in items) {
      if (currentCluster.isEmpty || item.sMin < clusterEnd) {
        currentCluster.add(item);
        if (item.visualEnd > clusterEnd) clusterEnd = item.visualEnd;
      } else {
        clusters.add(currentCluster);
        currentCluster = <_TimedSpan>[item];
        clusterEnd = item.visualEnd;
      }
    }
    if (currentCluster.isNotEmpty) {
      clusters.add(currentCluster);
    }

    final blocks = <PositionedTimelineEvent>[];
    final originMinutes = startHour * 60.0;
    for (final cluster in clusters) {
      final colEnds = <double>[];
      final assignments = <int>[];

      for (final item in cluster) {
        var assignedCol = -1;
        for (var col = 0; col < colEnds.length; col++) {
          if (colEnds[col] <= item.sMin) {
            assignedCol = col;
            colEnds[col] = item.visualEnd;
            break;
          }
        }
        if (assignedCol < 0) {
          assignedCol = colEnds.length;
          colEnds.add(item.visualEnd);
        }
        assignments.add(assignedCol);
      }

      final colCount = colEnds.length;
      for (var i = 0; i < cluster.length; i++) {
        final item = cluster[i];
        blocks.add(
          PositionedTimelineEvent(
            event: item.event,
            startMinutes: item.sMin - originMinutes,
            durationMinutes: item.dur,
            column: assignments[i],
            columnCount: colCount,
          ),
        );
      }
    }

    return DayTimelineLayout(
      startHour: startHour,
      endHour: endHour,
      allDayEvents: allDay,
      blocks: blocks,
    );
  }
}

class _TimedSpan {
  const _TimedSpan({
    required this.event,
    required this.sMin,
    required this.eMin,
    required this.visualEnd,
    required this.dur,
  });

  final UnifiedCalendarEvent event;
  final double sMin;
  final double eMin;
  final double visualEnd;
  final double dur;
}

class CalendarDaySection {
  const CalendarDaySection({
    required this.dayStart,
    required this.events,
  });

  final DateTime dayStart;
  final List<UnifiedCalendarEvent> events;
}

class QuarterlyTimetableDay {
  const QuarterlyTimetableDay({
    required this.weekday,
    required this.lessons,
  });

  /// Gregorian weekday index in Europe/Zurich (`2 = Monday`, `3 = Tuesday`).
  final int weekday;
  final List<UnifiedCalendarEvent> lessons;
}

class QuarterlyTimetable {
  const QuarterlyTimetable({
    required this.start,
    required this.end,
    required this.days,
  });

  final DateTime start;
  final DateTime end;
  final List<QuarterlyTimetableDay> days;

  static bool isRegularSchoolLesson(UnifiedCalendarEvent event) {
    final isTimetableSource = event.source == DataSourceKind.tamIntranet ||
        event.source == DataSourceKind.icsTimetable;
    if (!isTimetableSource) return false;
    if (event.category != CalendarEventCategory.lesson) return false;
    if (event.isCancelled || event.isAllDay) return false;
    final wd = ZurichTime.gregorianWeekday(event.startDate);
    return wd == 2 || wd == 3;
  }

  static List<QuarterlyTimetable> build(
    List<UnifiedCalendarEvent> events, {
    List<DateTime>? quarterStarts,
  }) {
    final starts = quarterStarts ?? SchoolQuarterCalendar.defaultStarts;
    final grouped = <DateTime, List<UnifiedCalendarEvent>>{};

    for (final event in events) {
      if (!isRegularSchoolLesson(event)) continue;
      final interval = SchoolQuarterCalendar.interval(
        containing: event.startDate,
        starts: starts,
      );
      if (interval == null) continue;
      grouped.putIfAbsent(interval.start, () => []).add(event);
    }

    final sortedStarts = grouped.keys.toList()..sort();
    final result = <QuarterlyTimetable>[];

    for (final start in sortedStarts) {
      final interval = SchoolQuarterCalendar.interval(
        containing: start,
        starts: starts,
      );
      if (interval == null) continue;
      final quarterEvents = grouped[start] ?? const <UnifiedCalendarEvent>[];
      final days = <QuarterlyTimetableDay>[];

      for (final weekday in const [2, 3]) {
        final lessons = quarterEvents
            .where((e) => ZurichTime.gregorianWeekday(e.startDate) == weekday)
            .toList();
        if (lessons.isEmpty) continue;

        // Pick the most common complete daily pattern so holidays or short weeks
        // cannot truncate the recurring timetable.
        final byDate = <DateTime, List<UnifiedCalendarEvent>>{};
        for (final lesson in lessons) {
          final dayKey = ZurichTime.startOfDayUtc(lesson.startDate);
          byDate.putIfAbsent(dayKey, () => []).add(lesson);
        }

        final candidates = <List<UnifiedCalendarEvent>>[];
        for (final rows in byDate.values) {
          final sorted = List<UnifiedCalendarEvent>.from(rows)
            ..sort((a, b) => a.startDate.compareTo(b.startDate));
          final seen = <String>{};
          final deduped = <UnifiedCalendarEvent>[];
          for (final item in sorted) {
            if (seen.add(_lessonKey(item))) {
              deduped.add(item);
            }
          }
          candidates.add(deduped);
        }

        final patterns = <String, List<List<UnifiedCalendarEvent>>>{};
        for (final candidate in candidates) {
          final patternKey = candidate.map(_lessonKey).join('|');
          patterns.putIfAbsent(patternKey, () => []).add(candidate);
        }

        final patternGroups = patterns.values.toList()
          ..sort((lhs, rhs) {
            if (lhs.length != rhs.length) {
              return rhs.length.compareTo(lhs.length);
            }
            if (lhs.first.length != rhs.first.length) {
              return rhs.first.length.compareTo(lhs.first.length);
            }
            final lFirst = lhs.first.isNotEmpty
                ? lhs.first.first.startDate
                : DateTime.utc(9999);
            final rFirst = rhs.first.isNotEmpty
                ? rhs.first.first.startDate
                : DateTime.utc(9999);
            return lFirst.compareTo(rFirst);
          });

        var best = <UnifiedCalendarEvent>[];
        if (patternGroups.isNotEmpty) {
          final topGroup = List<List<UnifiedCalendarEvent>>.from(
            patternGroups.first,
          )..sort((lhs, rhs) {
              final lFirst =
                  lhs.isNotEmpty ? lhs.first.startDate : DateTime.utc(9999);
              final rFirst =
                  rhs.isNotEmpty ? rhs.first.startDate : DateTime.utc(9999);
              return lFirst.compareTo(rFirst);
            });
          if (topGroup.isNotEmpty) {
            best = topGroup.first;
          }
        }

        days.add(QuarterlyTimetableDay(weekday: weekday, lessons: best));
      }

      result.add(
        QuarterlyTimetable(
          start: start,
          end: interval.end,
          days: days,
        ),
      );
    }

    return result;
  }

  static String _lessonKey(UnifiedCalendarEvent event) {
    final s = ZurichTime.toZurich(event.startDate);
    final e = ZurichTime.toZurich(event.endDate);
    return '${s.hour}:${s.minute}-${e.hour}:${e.minute}|${event.source.rawValue}|${event.title}|${event.location ?? ''}|${event.subtitle ?? ''}';
  }
}

/// View-model driving Agenda, Week, Month, and Quarterly Timetable views.
/// Caches filtered event collections and pre-groups events by Europe/Zurich day
/// so month grids and week strips perform O(1) day lookups per cell.
class CalendarViewModel {
  CalendarViewModel(this.store);

  final AppStore store;

  bool get isSmartSplitEnabled => store.preferences.smartWeekdayCalendarSplit;

  Set<int> get schoolWeekdaysSet {
    final configured = store.preferences.schoolWeekdays;
    return configured.isEmpty ? const {2, 3} : configured.toSet();
  }

  late final List<UnifiedCalendarEvent> allEvents = store.unifiedCalendarEvents;

  late final List<QuarterlyTimetable> quarterlyTimetables = () {
    final now = DateTime.now().toUtc();
    return QuarterlyTimetable.build(
      allEvents,
      quarterStarts: store.preferences.timetableQuarterStarts,
    ).where((t) => t.end.isAfter(now)).toList();
  }();

  /// Picks the quarter containing [DateTime.now()], or else the first upcoming
  /// quarter that has lessons, or `quarterlyTimetables.firstOrNull`.
  QuarterlyTimetable? get activeQuarterlyTimetable {
    final list = quarterlyTimetables;
    if (list.isEmpty) return null;
    final now = DateTime.now().toUtc();
    for (final t in list) {
      if (!now.isBefore(t.start) && now.isBefore(t.end)) {
        return t;
      }
    }
    for (final t in list) {
      if (t.days.any((d) => d.lessons.isNotEmpty)) {
        return t;
      }
    }
    return list.first;
  }

  static bool isWeekendTimetableEvent(UnifiedCalendarEvent event) {
    final wd = ZurichTime.gregorianWeekday(event.startDate);
    final isWeekend = wd == 1 || wd == 7;
    return isWeekend &&
        (event.source == DataSourceKind.tamIntranet ||
            event.source == DataSourceKind.icsTimetable);
  }

  static String shortCalendarLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .replaceFirst(RegExp(r'^Informatik Basislehrjahr\s+', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^Applikationsentwicklung\s+', caseSensitive: false), 'App-Entw. ')
        .trim();
  }

  late final bool _hasSchoolTimetableEvents = allEvents.any(
    (e) =>
        e.source == DataSourceKind.tamIntranet ||
        e.source == DataSourceKind.icsTimetable ||
        e.source == DataSourceKind.extranet,
  );

  late final List<UnifiedCalendarEvent> displayedEvents = allEvents.where((event) {
    final splitOk =
        !isSmartSplitEnabled || shouldIncludeEvent(event, on: event.startDate);
    return splitOk && !isWeekendTimetableEvent(event);
  }).toList();

  late final Map<DateTime, List<UnifiedCalendarEvent>> _eventsByDay = () {
    final grouped = <DateTime, List<UnifiedCalendarEvent>>{};
    for (final event in displayedEvents) {
      final key = ZurichTime.startOfDayUtc(event.startDate);
      grouped.putIfAbsent(key, () => []).add(event);
    }
    grouped.forEach((_, list) {
      list.sort((a, b) => a.startDate.compareTo(b.startDate));
    });
    return grouped;
  }();

  CalendarWeekdayFocus weekdayFocus(DateTime date) {
    if (!isSmartSplitEnabled) return CalendarWeekdayFocus.all;
    final weekday = ZurichTime.gregorianWeekday(date);
    if (schoolWeekdaysSet.contains(weekday)) {
      return CalendarWeekdayFocus.stundenplan;
    }
    if (const {2, 3, 4, 5, 6}.contains(weekday)) {
      return CalendarWeekdayFocus.workCalendar;
    }
    return CalendarWeekdayFocus.all;
  }

  String focusTitle(DateTime date, L10n l10n) {
    switch (weekdayFocus(date)) {
      case CalendarWeekdayFocus.stundenplan:
        return l10n.stundenplanModeTitle;
      case CalendarWeekdayFocus.workCalendar:
        return l10n.workCalendarModeTitle;
      case CalendarWeekdayFocus.all:
        return l10n.allEventsModeTitle;
    }
  }

  bool shouldIncludeEvent(
    UnifiedCalendarEvent event, {
    required DateTime on,
  }) {
    switch (weekdayFocus(on)) {
      case CalendarWeekdayFocus.all:
        return true;
      case CalendarWeekdayFocus.stundenplan:
        if (event.category == CalendarEventCategory.deadline ||
            event.category == CalendarEventCategory.exam) {
          return true;
        }
        switch (event.source) {
          case DataSourceKind.tamIntranet:
          case DataSourceKind.icsTimetable:
          case DataSourceKind.extranet:
          case DataSourceKind.moodle:
          case DataSourceKind.webView:
            return true;
          case DataSourceKind.outlook:
          case DataSourceKind.deviceCalendar:
            return !_hasSchoolTimetableEvents;
        }
      case CalendarWeekdayFocus.workCalendar:
        if (event.category == CalendarEventCategory.deadline ||
            event.category == CalendarEventCategory.exam) {
          return true;
        }
        switch (event.source) {
          case DataSourceKind.outlook:
          case DataSourceKind.deviceCalendar:
          case DataSourceKind.moodle:
          case DataSourceKind.webView:
            return true;
          case DataSourceKind.tamIntranet:
          case DataSourceKind.icsTimetable:
          case DataSourceKind.extranet:
            return false;
        }
    }
  }

  late final List<CalendarDaySection> agendaSections = () {
    final todayStart = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
    final startCutoff = ZurichTime.addZurichDays(todayStart, -1);
    final quarterStarts = store.preferences.timetableQuarterStarts;

    final grouped = <DateTime, List<UnifiedCalendarEvent>>{};
    for (final event in displayedEvents) {
      if (event.endDate.isBefore(startCutoff)) continue;
      if (!CalendarNoticeFilter.shouldShowInAgendaOrOverview(event)) continue;
      final suppressRegularLesson =
          QuarterlyTimetable.isRegularSchoolLesson(event) &&
              SchoolQuarterCalendar.interval(
                    containing: event.startDate,
                    starts: quarterStarts,
                  ) !=
                  null;
      if (suppressRegularLesson) continue;

      final dayKey = ZurichTime.startOfDayUtc(event.startDate);
      grouped.putIfAbsent(dayKey, () => []).add(event);
    }

    final days = grouped.keys.toList()..sort();
    return [
      for (final day in days)
        CalendarDaySection(
          dayStart: day,
          events: List<UnifiedCalendarEvent>.from(grouped[day]!)
            ..sort((a, b) => a.startDate.compareTo(b.startDate)),
        ),
    ];
  }();

  List<DateTime> weekDays(DateTime anchorDate) {
    final z = ZurichTime.toZurich(anchorDate);
    final anchorDay = ZurichTime.startOfDayUtc(anchorDate);
    final monday = ZurichTime.addZurichDays(anchorDay, -(z.weekday - 1));
    return [
      for (var i = 0; i < 7; i++) ZurichTime.addZurichDays(monday, i),
    ];
  }

  List<DateTime?> monthGridDays(DateTime monthAnchor) {
    final z = ZurichTime.toZurich(monthAnchor);
    final firstDay = ZurichTime.wallClockToUtc(z.year, z.month, 1);
    final firstZ = ZurichTime.toZurich(firstDay);
    final leadingEmpty = firstZ.weekday - 1;
    final daysCount = ZurichTime.daysInMonth(z.year, z.month);

    final cells = <DateTime?>[
      for (var i = 0; i < leadingEmpty; i++) null,
      for (var d = 0; d < daysCount; d++)
        ZurichTime.addZurichDays(firstDay, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return cells;
  }

  List<UnifiedCalendarEvent> eventsOn(DateTime day) {
    return _eventsByDay[ZurichTime.startOfDayUtc(day)] ?? const [];
  }

  bool hasEventsOn(DateTime day) {
    return _eventsByDay.containsKey(ZurichTime.startOfDayUtc(day));
  }
}
