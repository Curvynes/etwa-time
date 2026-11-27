import '../../core/core.dart';
import '../../domain/domain.dart';

/// Builds a serializable JSON snapshot consumed by native Android Home Screen (`W1`-`W6`)
/// and Lock Screen (`L1`-`L4`) widgets without exposing raw credentials or mock data.
abstract final class WidgetSnapshotBuilder {
  static Map<String, dynamic> build({
    required DisplayPreferences preferences,
    required List<UnifiedCalendarEvent> calendarEvents,
    required List<SBBConnection> sbbConnections,
    WorkingHoursSummary? workingHours,
    List<ExtranetGrade> grades = const [],
    BMSPromotionResult? bmsPromotion,
    WeatherSnapshot? weather,
    DateTime? now,
  }) {
    final referenceUtc = (now ?? DateTime.now()).toUtc();
    final zurichNow = ZurichTime.toZurich(referenceUtc);
    final isDe = preferences.language == AppLanguage.german;

    final timedTodayEvents = _timedEventsForDay(calendarEvents, zurichNow);
    final nextEventMap = _buildNextEvent(
      timedTodayEvents: timedTodayEvents,
      allEvents: calendarEvents,
      zurichNow: zurichNow,
      isDe: isDe,
    );
    final agendaEvents = _buildAgendaEvents(
      calendarEvents: calendarEvents,
      zurichNow: zurichNow,
      isDe: isDe,
    );
    final commuteMap = _buildCommute(
      preferences: preferences,
      connections: sbbConnections,
      referenceUtc: referenceUtc,
      zurichNow: zurichNow,
      isDe: isDe,
    );
    final workMap = _buildWorkHours(
      workingHours: workingHours,
      language: preferences.language,
      isDe: isDe,
    );
    final gradesMap = _buildGrades(
      grades: grades,
      customWeights: preferences.customWeightsByGradeID,
      bmsPromotion: bmsPromotion,
      isDe: isDe,
    );
    final lockMap = _buildLockScreen(
      preferences: preferences,
      nextEvent: nextEventMap,
      commute: commuteMap,
      workHours: workMap,
      isDe: isDe,
    );

    final weatherTemp = weather != null
        ? '${weather.temperatureC.round()}°'
        : '';
    final weatherPlace = weather != null && weather.place.name.trim().isNotEmpty
        ? weather.place.name.trim()
        : '';
    final weatherHighLow = weather != null &&
            weather.highC != null &&
            weather.lowC != null
        ? '${weather.highC!.round()}° / ${weather.lowC!.round()}°'
        : weatherTemp;

    return <String, dynamic>{
      'updatedAtIso': referenceUtc.toIso8601String(),
      'theme': preferences.appearance.rawValue,
      'lang': isDe ? 'de' : 'en',
      'dateHeader': _formatDateHeader(zurichNow, isDe: isDe),
      'weatherTemp': weatherTemp,
      'weatherHighLow': weatherHighLow,
      'weatherPlace': weatherPlace,
      'nextEvent': nextEventMap,
      'agendaEvents': agendaEvents,
      'commute': commuteMap,
      'workHours': workMap,
      'grades': gradesMap,
      'lockScreen': lockMap,
    };
  }

  static List<UnifiedCalendarEvent> _timedEventsForDay(
    List<UnifiedCalendarEvent> events,
    DateTime zurichDay,
  ) {
    final result = <UnifiedCalendarEvent>[];
    for (final e in events) {
      if (e.isAllDay) continue;
      final zStart = ZurichTime.toZurich(e.startDate);
      if (zStart.year == zurichDay.year &&
          zStart.month == zurichDay.month &&
          zStart.day == zurichDay.day) {
        result.add(e);
      }
    }
    result.sort((a, b) => a.startDate.compareTo(b.startDate));
    return result;
  }

  static Map<String, dynamic> _buildNextEvent({
    required List<UnifiedCalendarEvent> timedTodayEvents,
    required List<UnifiedCalendarEvent> allEvents,
    required DateTime zurichNow,
    required bool isDe,
  }) {
    UnifiedCalendarEvent? current;
    UnifiedCalendarEvent? next;

    for (final e in timedTodayEvents) {
      final zStart = ZurichTime.toZurich(e.startDate);
      final zEnd = ZurichTime.toZurich(e.endDate);
      if (!zurichNow.isBefore(zStart) && zurichNow.isBefore(zEnd)) {
        current = e;
        break;
      }
      if (zStart.isAfter(zurichNow) && next == null) {
        next = e;
      }
    }

    final target = current ?? next;
    if (target == null) {
      // Check next upcoming event within the next 7 days if today is empty.
      final upcoming = allEvents
          .where((e) => ZurichTime.toZurich(e.startDate).isAfter(zurichNow))
          .toList()
        ..sort((a, b) => a.startDate.compareTo(b.startDate));
      if (upcoming.isEmpty) {
        return <String, dynamic>{
          'hasEvent': false,
          'kicker': isDe ? 'HEUTE' : 'TODAY',
          'timeRange': '',
          'title': isDe ? 'Keine Termine' : 'No upcoming events',
          'subtitle': isDe ? 'Kalender aktuell' : 'Schedule clear',
          'progressPercent': 0,
          'footer': isDe ? 'Freie Zeit' : 'Free schedule',
          'sourceKey': 'tam',
          'isCancelled': false,
        };
      }
      final u = upcoming.first;
      final zStart = ZurichTime.toZurich(u.startDate);
      final zEnd = ZurichTime.toZurich(u.endDate);
      final timeStr = u.isAllDay
          ? _formatDateHeader(zStart, isDe: isDe)
          : '${_formatHHmm(zStart)} - ${_formatHHmm(zEnd)}';
      return <String, dynamic>{
        'hasEvent': true,
        'kicker': isDe ? 'DEMNÄCHST' : 'UPCOMING',
        'timeRange': timeStr,
        'title': u.title,
        'subtitle': _eventSubtitle(u),
        'progressPercent': 15,
        'footer': _formatDateHeader(zStart, isDe: isDe),
        'sourceKey': _sourceKey(u.source),
        'isCancelled': u.isCancelled,
      };
    }

    final zStart = ZurichTime.toZurich(target.startDate);
    final zEnd = ZurichTime.toZurich(target.endDate);
    final isNow = current != null;
    final totalMins = zEnd.difference(zStart).inMinutes.clamp(1, 1440);
    final int progressPercent;
    final String footer;

    if (isNow) {
      final elapsed = zurichNow.difference(zStart).inMinutes.clamp(0, totalMins);
      final remaining = (totalMins - elapsed).clamp(0, totalMins);
      progressPercent = ((elapsed / totalMins) * 100).round().clamp(5, 100);
      footer = isDe ? 'Noch $remaining Min' : '$remaining min left';
    } else {
      final minsUntil = zStart.difference(zurichNow).inMinutes.clamp(0, 1440);
      progressPercent =
          minsUntil <= 60 ? ((60 - minsUntil) * 100 ~/ 60).clamp(10, 95) : 12;
      footer = _formatDurationUntil(minsUntil, isDe: isDe);
    }

    return <String, dynamic>{
      'hasEvent': true,
      'kicker': target.isCancelled
          ? (isDe ? 'AUSFALL' : 'CANCELLED')
          : (isNow ? (isDe ? 'JETZT' : 'NOW') : (isDe ? 'NÄCHSTE' : 'NEXT')),
      'timeRange': '${_formatHHmm(zStart)} - ${_formatHHmm(zEnd)}',
      'title': target.title,
      'subtitle': _eventSubtitle(target),
      'progressPercent': progressPercent,
      'footer': footer,
      'sourceKey': _sourceKey(target.source),
      'isCancelled': target.isCancelled,
    };
  }

  static List<Map<String, dynamic>> _buildAgendaEvents({
    required List<UnifiedCalendarEvent> calendarEvents,
    required DateTime zurichNow,
    required bool isDe,
  }) {
    final todayEvents = calendarEvents.where((e) {
      final zStart = ZurichTime.toZurich(e.startDate);
      final zEnd = ZurichTime.toZurich(e.endDate);
      final sameDay = zStart.year == zurichNow.year &&
          zStart.month == zurichNow.month &&
          zStart.day == zurichNow.day;
      if (!sameDay) return false;
      return e.isAllDay || !zEnd.isBefore(zurichNow);
    }).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    final pool = todayEvents.isNotEmpty
        ? todayEvents
        : (calendarEvents
                .where((e) => ZurichTime.toZurich(e.endDate).isAfter(zurichNow))
                .toList()
              ..sort((a, b) => a.startDate.compareTo(b.startDate)));

    return pool.take(4).map((e) {
      final zStart = ZurichTime.toZurich(e.startDate);
      return <String, dynamic>{
        'title': e.title,
        'subtitle': _eventSubtitle(e),
        'time': e.isAllDay ? (isDe ? 'Ganztag' : 'All day') : _formatHHmm(zStart),
        'sourceKey': _sourceKey(e.source),
        'isCancelled': e.isCancelled,
      };
    }).toList();
  }

  static Map<String, dynamic> _buildCommute({
    required DisplayPreferences preferences,
    required List<SBBConnection> connections,
    required DateTime referenceUtc,
    required DateTime zurichNow,
    required bool isDe,
  }) {
    final commute = preferences.commute;
    final defaultRoute = commute.hasConfiguredRoute
        ? (zurichNow.hour >= 13 && commute.useEveningDepartureTime
            ? '${commute.workplaceStation} -> ${commute.homeStation}'
            : '${commute.homeStation} -> ${commute.workplaceStation}')
        : (isDe ? 'Pendelweg nicht eingerichtet' : 'Commute not configured');

    if (connections.isEmpty) {
      return <String, dynamic>{
        'hasData': false,
        'route': defaultRoute,
        'countdownMinutes': 0,
        'countdownLabel': '--',
        'countdownSub': 'SBB',
        'row1': null,
        'row2': null,
      };
    }

    final upcoming = connections.where((c) {
      final dep = c.from.departureDate;
      if (dep == null) return true;
      return dep.isAfter(referenceUtc.subtract(const Duration(minutes: 2)));
    }).toList();
    final pool = upcoming.isNotEmpty ? upcoming : connections;

    final first = pool.first;
    final second = pool.length > 1 ? pool[1] : null;
    final dep1 = first.from.departureDate;
    final minsToFirst = dep1 != null
        ? dep1.difference(referenceUtc).inMinutes.clamp(0, 999)
        : 0;
    final row1 = _encodeSbbRow(first, isDe: isDe);
    final routeName =
        '${_shortStation(first.from.station.name)} -> ${_shortStation(first.to.station.name)}';

    return <String, dynamic>{
      'hasData': true,
      'route': routeName.trim().length > 4 ? routeName : defaultRoute,
      'countdownMinutes': minsToFirst,
      'countdownLabel': '${minsToFirst}m',
      'countdownSub': (row1['platform'] as String).isNotEmpty
          ? row1['platform']
          : row1['line'],
      'row1': row1,
      'row2': second != null ? _encodeSbbRow(second, isDe: isDe) : null,
    };
  }

  static Map<String, dynamic> _encodeSbbRow(
    SBBConnection conn, {
    required bool isDe,
  }) {
    final line = conn.primaryProduct;
    final style = SBBConnection.categoryStyleFor(line);
    final String category;
    switch (style) {
      case SBBTrainCategoryStyle.longDistance:
        category = 'longDistance';
      case SBBTrainCategoryStyle.sBahn:
        category = 'sBahn';
      case SBBTrainCategoryStyle.regional:
        category = 'regional';
    }

    final dep = conn.from.departureDate;
    final depText = dep != null ? _formatHHmm(ZurichTime.toZurich(dep)) : '--:--';
    final delay = conn.from.delay ?? 0;
    final plat = conn.effectiveDeparturePlatform;
    final platText = plat != null && plat.isNotEmpty ? 'Gl. $plat' : '';

    final String status;
    final String statusTone;
    if (conn.isCancelled) {
      status = isDe ? 'Ausfall' : 'Cancelled';
      statusTone = 'critical';
    } else if (delay > 0) {
      status = '+$delay Min';
      statusTone = 'warning';
    } else {
      status = isDe ? 'Pünktlich' : 'On time';
      statusTone = 'positive';
    }

    return <String, dynamic>{
      'line': line,
      'category': category,
      'departure': depText,
      'status': status,
      'statusTone': statusTone,
      'duration': conn.formattedDuration ?? '',
      'platform': platText,
      'isCancelled': conn.isCancelled,
    };
  }

  static Map<String, dynamic> _buildWorkHours({
    required WorkingHoursSummary? workingHours,
    required AppLanguage language,
    required bool isDe,
  }) {
    if (workingHours == null) {
      return <String, dynamic>{
        'hasData': false,
        'badge': isDe ? 'Extranet' : 'Extranet',
        'todayFormatted': '--:--',
        'shortHours': '--',
        'targetFormatted': '/ 8.2h',
        'progressPercent': 0,
        'flextime': '--',
        'flextimePositive': true,
        'vacation': '--',
      };
    }

    final targetMins = workingHours.effectiveDailyTargetMinutes.clamp(60, 900);
    final todayMins = workingHours.todayMinutes.clamp(0, 1440);
    final hours = todayMins ~/ 60;
    final mins = todayMins % 60;
    final todayFormatted =
        '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}';
    final shortHours = '${(todayMins / 60.0).toStringAsFixed(1)}h';
    final targetHours = (targetMins / 60.0).toStringAsFixed(1);
    final progress = ((todayMins / targetMins) * 100).round().clamp(0, 100);

    final flexSecs = workingHours.flextimeSeconds;
    final flexText = flexSecs != null
        ? WorkingHoursSummary.formatSeconds(flexSecs)
        : '--';
    final flexPositive = (flexSecs ?? 0) >= 0;

    final vacSecs = workingHours.vacationSeconds;
    final vacText = vacSecs != null
        ? WorkingHoursSummary.formatDays(vacSecs, language: language)
        : '--';

    return <String, dynamic>{
      'hasData': true,
      'badge': workingHours.hasOpenIntervalToday
          ? (isDe ? 'Eingestempelt' : 'Clocked in')
          : (isDe ? 'Heute' : 'Today'),
      'todayFormatted': todayFormatted,
      'shortHours': shortHours,
      'targetFormatted': '/ ${targetHours}h',
      'progressPercent': progress,
      'flextime': flexText,
      'flextimePositive': flexPositive,
      'vacation': vacText,
    };
  }

  static Map<String, dynamic> _buildGrades({
    required List<ExtranetGrade> grades,
    required Map<String, String> customWeights,
    required BMSPromotionResult? bmsPromotion,
    required bool isDe,
  }) {
    if (grades.isEmpty) {
      return <String, dynamic>{
        'hasData': false,
        'average': '--',
        'statusLabel': isDe ? 'Keine Noten' : 'No grades',
        'statusPositive': true,
        'progressPercent': 0,
        'recent': const <Map<String, dynamic>>[],
      };
    }

    final weighting = GradeWeightingSummary.evaluate(
      grades,
      customWeights: customWeights,
    );
    double? avg = weighting.weightedAverage;
    if (avg == null && bmsPromotion != null && bmsPromotion.subjects.isNotEmpty) {
      avg = bmsPromotion.overallAverage;
    }

    final avgText = avg != null ? avg.toStringAsFixed(2) : '--';
    final isPassing = avg != null ? avg >= 4.0 : (bmsPromotion?.isPassed ?? true);
    final statusLabel = avg == null
        ? (isDe ? 'Ohne Gewicht' : 'Unweighted')
        : (isPassing
            ? (isDe ? 'Bestanden' : 'Passing')
            : (isDe ? 'Gefährdet' : 'At risk'));
    final progress = avg != null
        ? (((avg - 1.0) / 5.0) * 100).round().clamp(0, 100)
        : 0;

    final sorted = List<ExtranetGrade>.from(grades)
      ..sort((a, b) {
        final da =
            a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
        final db =
            b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
        return db.compareTo(da);
      });

    final recent = sorted.take(2).map((g) {
      return <String, dynamic>{
        'subject': GradeAggregationHelper.subjectName(g),
        'grade': g.grade.toStringAsFixed(1),
        'isPassing': g.grade >= 4.0,
      };
    }).toList();

    return <String, dynamic>{
      'hasData': true,
      'average': avgText,
      'statusLabel': statusLabel,
      'statusPositive': isPassing,
      'progressPercent': progress,
      'recent': recent,
    };
  }

  static Map<String, dynamic> _buildLockScreen({
    required DisplayPreferences preferences,
    required Map<String, dynamic> nextEvent,
    required Map<String, dynamic> commute,
    required Map<String, dynamic> workHours,
    required bool isDe,
  }) {
    final row1 = commute['row1'] as Map<String, dynamic>?;
    final hasEvent = nextEvent['hasEvent'] == true;
    final hasTrain = commute['hasData'] == true && row1 != null;
    final hasHours = workHours['hasData'] == true;

    final inlineParts = <String>[];
    if (hasTrain) {
      final trainBit = [
        row1['line'],
        row1['departure'],
        if ((row1['platform'] as String).isNotEmpty) row1['platform'],
      ].join(' ');
      inlineParts.add(row1['isCancelled'] == true ? 'AUSFALL $trainBit' : trainBit);
    }
    if (hasEvent) {
      inlineParts.add('${nextEvent['title']} (${nextEvent['timeRange']})');
    } else if (hasHours) {
      inlineParts.add('${workHours['todayFormatted']} (${workHours['flextime']})');
    }
    final inlineText = inlineParts.isNotEmpty
        ? inlineParts.join(' · ')
        : (isDe ? 'Etwa Time bereit' : 'Etwa Time ready');

    final liveCardTitle = hasTrain
        ? (row1['isCancelled'] == true
            ? '${row1['line']} ${row1['status']} -> ${commute['route']}'
            : '${row1['line']} ${row1['departure']} ${row1['platform']} · ${commute['route']}')
        : (hasEvent
            ? '${nextEvent['title']} · ${nextEvent['timeRange']}'
            : (isDe
                ? 'Arbeitszeit ${workHours['todayFormatted']}'
                : 'Work hours ${workHours['todayFormatted']}'));

    final liveSubParts = <String>[];
    if (hasEvent && hasTrain) {
      liveSubParts.add('${nextEvent['title']} (${nextEvent['footer']})');
    } else if (hasEvent && (nextEvent['subtitle'] as String).isNotEmpty) {
      liveSubParts.add(nextEvent['subtitle'] as String);
    }
    if (hasHours) {
      liveSubParts.add(
        isDe
            ? 'Gleitzeit ${workHours['flextime']}'
            : 'Flextime ${workHours['flextime']}',
      );
    }
    final liveCardSubtitle = liveSubParts.isNotEmpty
        ? liveSubParts.join(' · ')
        : (isDe ? 'Tippen zum Öffnen' : 'Tap to open');

    return <String, dynamic>{
      'inlineText': inlineText,
      'liveCardEnabled': preferences.notifications.showLockScreenLiveCard,
      'liveCardHeader': hasTrain
          ? (isDe ? 'Etwa Time · Pendel-Modus' : 'Etwa Time · Commute')
          : 'Etwa Time · Live',
      'liveCardTitle': liveCardTitle,
      'liveCardSubtitle': liveCardSubtitle,
      'liveCardRight': hasTrain ? (row1['status'] as String) : '',
    };
  }

  static String _eventSubtitle(UnifiedCalendarEvent e) {
    final loc = e.location?.trim();
    if (loc != null && loc.isNotEmpty) return loc;
    final sub = e.subtitle?.trim();
    if (sub != null && sub.isNotEmpty) return sub;
    return e.source.displayLabel;
  }

  static String _sourceKey(DataSourceKind source) {
    switch (source) {
      case DataSourceKind.extranet:
        return 'extranet';
      case DataSourceKind.moodle:
        return 'moodle';
      case DataSourceKind.icsTimetable:
      case DataSourceKind.tamIntranet:
        return 'tam';
      case DataSourceKind.outlook:
        return 'outlook';
      case DataSourceKind.deviceCalendar:
      case DataSourceKind.webView:
        return 'device';
    }
  }

  static String _shortStation(String raw) {
    return raw.replaceAll(', ', ' ').trim();
  }

  static String _formatHHmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  static String _formatDurationUntil(int mins, {required bool isDe}) {
    if (mins < 60) {
      return isDe ? 'In $mins Min' : 'In $mins min';
    }
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0
        ? (isDe ? 'In ${h}h' : 'In ${h}h')
        : (isDe ? 'In ${h}h ${m}m' : 'In ${h}h ${m}m');
  }

  static String _formatDateHeader(DateTime dt, {required bool isDe}) {
    const wdDe = ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO'];
    const wdEn = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const monDe = ['JAN', 'FEB', 'MÄR', 'APR', 'MAI', 'JUN', 'JUL', 'AUG', 'SEP', 'OKT', 'NOV', 'DEZ'];
    const monEn = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final wd = (isDe ? wdDe : wdEn)[(dt.weekday - 1).clamp(0, 6)];
    final mon = (isDe ? monDe : monEn)[(dt.month - 1).clamp(0, 11)];
    return '$wd, ${dt.day}. $mon';
  }
}
