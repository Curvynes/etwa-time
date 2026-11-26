import '../../core/flexible_parsing.dart';
import '../../core/zurich_time.dart';

/// Parsed representation of an RFC 5545 `VEVENT` extracted from an `.ics` school timetable feed.
class ICSEvent {
  const ICSEvent({
    required this.id,
    required this.title,
    this.location,
    this.notes,
    required this.startDate,
    required this.endDate,
    required this.isAllDay,
    this.isCancelled = false,
  });

  final String id;
  final String title;
  final String? location;
  final String? notes;
  final DateTime startDate;
  final DateTime endDate;
  final bool isAllDay;
  final bool isCancelled;

  ICSEvent copyWith({
    String? id,
    String? title,
    String? location,
    String? notes,
    DateTime? startDate,
    DateTime? endDate,
    bool? isAllDay,
    bool? isCancelled,
  }) {
    return ICSEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      location: location ?? this.location,
      notes: notes ?? this.notes,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isAllDay: isAllDay ?? this.isAllDay,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (location != null) 'location': location,
        if (notes != null) 'notes': notes,
        'startDate': FlexibleDateParser.toIsoString(startDate),
        'endDate': FlexibleDateParser.toIsoString(endDate),
        'isAllDay': isAllDay,
        'isCancelled': isCancelled,
      };

  factory ICSEvent.fromJson(Map<String, dynamic> json) {
    final start = FlexibleDateParser.parse(json['startDate']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final end = FlexibleDateParser.parse(json['endDate']) ?? start;
    return ICSEvent(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      location: json['location'] as String?,
      notes: json['notes'] as String?,
      startDate: start,
      endDate: end,
      isAllDay: json['isAllDay'] as bool? ?? false,
      isCancelled: json['isCancelled'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ICSEvent &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          location == other.location &&
          notes == other.notes &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          isAllDay == other.isAllDay &&
          isCancelled == other.isCancelled;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        location,
        notes,
        startDate,
        endDate,
        isAllDay,
        isCancelled,
      );
}

class _ICSProperty {
  const _ICSProperty(this.name, this.params, this.value);

  final String name;
  final Map<String, String> params;
  final String value;
}

class _ParsedICSDate {
  const _ParsedICSDate(this.date, this.isAllDay);

  final DateTime date;
  final bool isAllDay;
}

/// Pure-Dart RFC 5545 iCalendar (`.ics`) parser supporting line unfolding, timezones,
/// all-day events, cancellation detection, and weekly recurrence rules.
abstract final class ICSParser {
  static int _uidCounter = 0;

  static const List<String> _cancellationKeywords = [
    'ausfall',
    'entfällt',
    'fällt aus',
    'abgesagt',
    'cancelled',
  ];

  static const Map<String, int> _byDayMap = {
    'SU': 1,
    'MO': 2,
    'TU': 3,
    'WE': 4,
    'TH': 5,
    'FR': 6,
    'SA': 7,
  };

  static List<ICSEvent> parseEvents(
    String content, {
    DateTime? windowStart,
    DateTime? windowEnd,
  }) {
    final now = DateTime.now().toUtc();
    final effectiveStart =
        (windowStart ?? ZurichTime.addZurichDays(now, -14)).toUtc();
    final effectiveEnd =
        (windowEnd ?? ZurichTime.addZurichDays(now, 90)).toUtc();

    final lines = _unfoldLines(content);
    final events = <ICSEvent>[];
    var inEvent = false;
    var properties = <_ICSProperty>[];

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == 'BEGIN:VEVENT') {
        inEvent = true;
        properties = [];
        continue;
      }
      if (trimmed == 'END:VEVENT') {
        if (inEvent) {
          events.addAll(
            _buildEvents(
              properties,
              windowStart: effectiveStart,
              windowEnd: effectiveEnd,
            ),
          );
        }
        inEvent = false;
        properties = [];
        continue;
      }
      if (inEvent) {
        final parsed = _parseContentLine(trimmed);
        if (parsed != null) {
          properties.add(parsed);
        }
      }
    }

    events.sort((a, b) => a.startDate.compareTo(b.startDate));
    return events;
  }

  static List<String> _unfoldLines(String content) {
    final withoutBOM =
        content.startsWith('\uFEFF') ? content.substring(1) : content;
    final normalized =
        withoutBOM.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    final unfolded = <String>[];
    for (final rawLine in normalized.split('\n')) {
      if (rawLine.startsWith(' ') || rawLine.startsWith('\t')) {
        if (unfolded.isNotEmpty) {
          unfolded[unfolded.length - 1] += rawLine.substring(1);
        }
      } else {
        unfolded.add(rawLine);
      }
    }
    return unfolded;
  }

  static _ICSProperty? _parseContentLine(String line) {
    final colonIndex = line.indexOf(':');
    if (colonIndex < 0) return null;
    final header = line.substring(0, colonIndex);
    final value = line.substring(colonIndex + 1);
    final parts = header.split(';');
    if (parts.isEmpty) return null;
    final name = parts.first.toUpperCase();
    if (name.isEmpty) return null;

    final params = <String, String>{};
    for (final part in parts.skip(1)) {
      final eqIndex = part.indexOf('=');
      if (eqIndex > 0) {
        final key = part.substring(0, eqIndex).toUpperCase();
        var val = part.substring(eqIndex + 1);
        val = val.replaceAll(RegExp(r'^"+|"+$'), '');
        params[key] = val;
      }
    }
    return _ICSProperty(name, params, value);
  }

  static List<ICSEvent> _buildEvents(
    List<_ICSProperty> props, {
    required DateTime windowStart,
    required DateTime windowEnd,
  }) {
    var uid = 'ics-event-${++_uidCounter}';
    var summary = '';
    String? location;
    String? description;
    String? status;
    _ICSProperty? dtStartProp;
    _ICSProperty? dtEndProp;
    String? rrule;
    final exdates = <DateTime>{};

    for (final prop in props) {
      switch (prop.name) {
        case 'UID':
          final trimmedUID = prop.value.trim();
          if (trimmedUID.isNotEmpty) {
            uid = trimmedUID;
          }
        case 'SUMMARY':
          summary = _unescapeICSText(prop.value);
        case 'LOCATION':
          final cleaned = _unescapeICSText(prop.value);
          location = cleaned.isEmpty ? null : cleaned;
        case 'DESCRIPTION':
          final cleaned = _unescapeICSText(prop.value);
          description = cleaned.isEmpty ? null : cleaned;
        case 'STATUS':
          status = prop.value.trim().toUpperCase();
        case 'DTSTART':
          dtStartProp = prop;
        case 'DTEND':
          dtEndProp = prop;
        case 'RRULE':
          rrule = prop.value;
        case 'EXDATE':
          for (final token in prop.value.split(',')) {
            final parsed = _parseICSDate(token, prop.params);
            if (parsed != null) {
              exdates.add(parsed.date);
            }
          }
        default:
          break;
      }
    }

    if (dtStartProp == null || summary.isEmpty) return const [];
    final parsedStart = _parseICSDate(dtStartProp.value, dtStartProp.params);
    if (parsedStart == null) return const [];

    final startDate = parsedStart.date;
    final isAllDay = parsedStart.isAllDay;
    final isCancelled = _detectCancelled(
      status: status,
      summary: summary,
      description: description,
    );

    final DateTime endDate;
    final parsedEnd = dtEndProp != null
        ? _parseICSDate(dtEndProp.value, dtEndProp.params)
        : null;
    if (parsedEnd != null) {
      endDate =
          parsedEnd.date.isAfter(startDate) ? parsedEnd.date : startDate;
    } else if (isAllDay) {
      endDate = ZurichTime.addZurichDays(startDate, 1);
    } else {
      endDate = startDate.add(const Duration(hours: 1));
    }

    final duration = endDate.difference(startDate);

    if (rrule == null) {
      if (endDate.isBefore(windowStart) || startDate.isAfter(windowEnd)) {
        return const [];
      }
      return [
        ICSEvent(
          id: uid,
          title: summary,
          location: location,
          notes: description,
          startDate: startDate,
          endDate: endDate,
          isAllDay: isAllDay,
          isCancelled: isCancelled,
        ),
      ];
    }

    final occurrences = _expandWeeklyRule(
      rrule,
      dtStart: startDate,
      windowStart: windowStart,
      windowEnd: windowEnd,
    );

    final result = <ICSEvent>[];
    for (final occurrenceStart in occurrences) {
      if (exdates.contains(occurrenceStart)) continue;
      final occurrenceEnd = occurrenceStart.add(duration);
      final stamp = occurrenceStart.millisecondsSinceEpoch ~/ 1000;
      result.add(
        ICSEvent(
          id: '${uid}_$stamp',
          title: summary,
          location: location,
          notes: description,
          startDate: occurrenceStart,
          endDate: occurrenceEnd,
          isAllDay: isAllDay,
          isCancelled: isCancelled,
        ),
      );
    }
    return result;
  }

  static bool _detectCancelled({
    String? status,
    required String summary,
    String? description,
  }) {
    if (status == 'CANCELLED' || status == 'CANCELED') {
      return true;
    }
    final combined = '$summary ${description ?? ''}'.toLowerCase();
    return _cancellationKeywords.any(combined.contains);
  }

  static _ParsedICSDate? _parseICSDate(
    String raw,
    Map<String, String> params,
  ) {
    final value = raw.trim();
    if (value.isEmpty) return null;

    final isDateOnly = params['VALUE']?.toUpperCase() == 'DATE' ||
        (value.length == 8 && !value.contains('T'));

    final isUtc = value.endsWith('Z');
    final tzid = params['TZID'];
    final loc = isUtc
        ? ZurichTime.locationForName('UTC')
        : (tzid != null
            ? (ZurichTime.locationForName(tzid) ?? ZurichTime.location)
            : ZurichTime.location);

    if (isDateOnly) {
      if (value.length < 8) return null;
      final datePart = value.substring(0, 8);
      final year = int.tryParse(datePart.substring(0, 4));
      final month = int.tryParse(datePart.substring(4, 6));
      final day = int.tryParse(datePart.substring(6, 8));
      if (year == null || month == null || day == null) return null;
      return _ParsedICSDate(
        ZurichTime.wallClockToUtc(year, month, day, 0, 0, 0, 0, loc),
        true,
      );
    }

    final stripped = isUtc ? value.substring(0, value.length - 1) : value;
    final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})$')
        .firstMatch(stripped);
    if (match == null) return null;

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);

    return _ParsedICSDate(
      ZurichTime.wallClockToUtc(year, month, day, hour, minute, second, 0, loc),
      false,
    );
  }

  static List<DateTime> _expandWeeklyRule(
    String rrule, {
    required DateTime dtStart,
    required DateTime windowStart,
    required DateTime windowEnd,
  }) {
    final ruleParts = <String, String>{};
    for (final item in rrule.split(';')) {
      final eq = item.indexOf('=');
      if (eq > 0) {
        ruleParts[item.substring(0, eq).toUpperCase()] =
            item.substring(eq + 1).toUpperCase();
      }
    }

    if (ruleParts['FREQ'] != 'WEEKLY') {
      return (!dtStart.isBefore(windowStart) && !dtStart.isAfter(windowEnd))
          ? [dtStart]
          : const [];
    }

    final rawInterval = int.tryParse(ruleParts['INTERVAL'] ?? '1') ?? 1;
    final interval = rawInterval < 1 ? 1 : rawInterval;
    final maxCount = int.tryParse(ruleParts['COUNT'] ?? '') ?? 500;
    final untilRaw = ruleParts['UNTIL'];
    final untilDate =
        untilRaw != null ? _parseICSDate(untilRaw, const {})?.date : null;

    final List<int> targetWeekdays;
    final byDay = ruleParts['BYDAY'];
    if (byDay != null) {
      final mapped = <int>[];
      for (final token in byDay.split(',')) {
        if (token.length >= 2) {
          final code = token.substring(token.length - 2);
          final wd = _byDayMap[code];
          if (wd != null) mapped.add(wd);
        }
      }
      targetWeekdays =
          mapped.isEmpty ? [ZurichTime.gregorianWeekday(dtStart)] : mapped;
    } else {
      targetWeekdays = [ZurichTime.gregorianWeekday(dtStart)];
    }

    final zStart = ZurichTime.toZurich(dtStart);
    final hour = zStart.hour;
    final minute = zStart.minute;
    final second = zStart.second;

    // Monday of dtStart's week in Europe/Zurich (Dart weekday: Mon=1 .. Sun=7).
    final daysSinceMonday = zStart.weekday - 1;
    final startWeekMonday = ZurichTime.wallClockToUtc(
      zStart.year,
      zStart.month,
      zStart.day - daysSinceMonday,
    );

    final hardEnd = (untilDate != null && untilDate.isBefore(windowEnd))
        ? untilDate
        : windowEnd;

    final results = <DateTime>[];
    var totalGenerated = 0;
    var weekOffset = 0;

    while (true) {
      final weekBase = ZurichTime.addZurichDays(startWeekMonday, weekOffset * 7);
      if (weekBase.isAfter(hardEnd)) break;

      for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
        final day = ZurichTime.addZurichDays(weekBase, dayOffset);
        final weekday = ZurichTime.gregorianWeekday(day);
        if (!targetWeekdays.contains(weekday)) continue;

        final zDay = ZurichTime.toZurich(day);
        final candidate = ZurichTime.wallClockToUtc(
          zDay.year,
          zDay.month,
          zDay.day,
          hour,
          minute,
          second,
        );

        if (candidate.isBefore(dtStart)) continue;
        if (untilDate != null && candidate.isAfter(untilDate)) return results;
        if (totalGenerated >= maxCount) return results;

        totalGenerated++;
        if (!candidate.isBefore(windowStart) && !candidate.isAfter(windowEnd)) {
          results.add(candidate);
        }
      }

      weekOffset += interval;
      if (weekOffset > 260) break;
    }

    return results;
  }

  static String _unescapeICSText(String input) {
    return input
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\,', ',')
        .replaceAll(r'\;', ';')
        .replaceAll(r'\\', r'\')
        .trim();
  }
}
