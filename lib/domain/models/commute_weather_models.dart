import '../../core/app_strings.dart';
import '../../core/flexible_parsing.dart';
import '../../core/zurich_time.dart';
import '../logic/grade_calculations.dart';
import 'extranet_models.dart';

// MARK: - Configurable Dashboard Widgets

enum DashboardWidgetKind {
  summary('summary'),
  calendarToday('calendarToday'),
  upcomingExams('upcomingExams'),
  reminders('reminders'),
  trainToday('trainToday'),
  weather('weather'),
  upcomingDeadlines('upcomingDeadlines'),
  announcements('announcements'),
  quickCourses('quickCourses');

  const DashboardWidgetKind(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  static const List<DashboardWidgetKind> defaultOrder = [
    DashboardWidgetKind.summary,
    DashboardWidgetKind.trainToday,
    DashboardWidgetKind.weather,
    DashboardWidgetKind.calendarToday,
    DashboardWidgetKind.upcomingExams,
    DashboardWidgetKind.reminders,
    DashboardWidgetKind.upcomingDeadlines,
    DashboardWidgetKind.announcements,
    DashboardWidgetKind.quickCourses,
  ];

  String displayLabel(AppLanguage language) {
    switch (this) {
      case DashboardWidgetKind.summary:
        return language == AppLanguage.german
            ? 'Übersicht-Kopfzeile'
            : 'Summary Header';
      case DashboardWidgetKind.calendarToday:
        return language == AppLanguage.german
            ? 'Kalender heute'
            : 'Calendar Today';
      case DashboardWidgetKind.upcomingExams:
        return language == AppLanguage.german
            ? 'Anstehende Prüfungen'
            : 'Upcoming Exams';
      case DashboardWidgetKind.reminders:
        return language == AppLanguage.german ? 'Erinnerungen' : 'Reminders';
      case DashboardWidgetKind.trainToday:
        return language == AppLanguage.german
            ? 'Zug heute (SBB)'
            : 'Train Today (SBB)';
      case DashboardWidgetKind.weather:
        return language == AppLanguage.german
            ? 'Wetter (Zuhause & Arbeitsort)'
            : 'Weather (Home & Workplace)';
      case DashboardWidgetKind.upcomingDeadlines:
        return language == AppLanguage.german
            ? 'Moodle-Abgaben'
            : 'Moodle Deadlines';
      case DashboardWidgetKind.announcements:
        return language == AppLanguage.german
            ? 'Mitteilungen'
            : 'Announcements';
      case DashboardWidgetKind.quickCourses:
        return language == AppLanguage.german
            ? 'Schnellzugriff: Kurse'
            : 'Quick Access: Courses';
    }
  }

  String toJson() => rawValue;

  static DashboardWidgetKind? fromJson(dynamic value) {
    if (value is String) {
      for (final kind in DashboardWidgetKind.values) {
        if (kind.rawValue == value) return kind;
      }
    }
    return null;
  }
}

class DashboardWidgetConfig {
  DashboardWidgetConfig({
    required this.kind,
    this.isEnabled = true,
  });

  DashboardWidgetKind kind;
  bool isEnabled;

  String get id => kind.rawValue;

  DashboardWidgetConfig copyWith({
    DashboardWidgetKind? kind,
    bool? isEnabled,
  }) {
    return DashboardWidgetConfig(
      kind: kind ?? this.kind,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.toJson(),
        'isEnabled': isEnabled,
      };

  static DashboardWidgetConfig? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final kind = DashboardWidgetKind.fromJson(json['kind']);
    if (kind == null) return null;
    return DashboardWidgetConfig(
      kind: kind,
      isEnabled: json['isEnabled'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DashboardWidgetConfig &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          isEnabled == other.isEnabled;

  @override
  int get hashCode => Object.hash(kind, isEnabled);
}

// MARK: - Manual Exams & Outlook/Device Calendars

typedef CustomExam = ManualExamEntry;

class ManualExamEntry {
  ManualExamEntry({
    String? id,
    required this.title,
    required this.subject,
    required this.date,
    this.location,
  }) : id = id ?? 'exam-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  String title;
  String subject;
  DateTime date;
  String? location;

  ManualExamEntry copyWith({
    String? id,
    String? title,
    String? subject,
    DateTime? date,
    String? location,
    bool clearLocation = false,
  }) {
    return ManualExamEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      subject: subject ?? this.subject,
      date: date ?? this.date,
      location: clearLocation ? null : (location ?? this.location),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'subject': subject,
        'date': FlexibleDateParser.toIsoString(date),
        if (location != null) 'location': location,
      };

  factory ManualExamEntry.fromJson(Map<String, dynamic> json) {
    return ManualExamEntry(
      id: json['id'] as String?,
      title: json['title'] as String? ?? '',
      subject: json['subject'] as String? ?? '',
      date: FlexibleDateParser.parse(json['date']) ?? DateTime.now().toUtc(),
      location: json['location'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ManualExamEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          subject == other.subject &&
          date == other.date &&
          location == other.location;

  @override
  int get hashCode => Object.hash(id, title, subject, date, location);
}

class CalendarFeedConfig {
  CalendarFeedConfig({
    String? id,
    required this.name,
    required this.url,
    this.isEnabled = true,
    this.isOutlook = true,
  }) : id = id ?? 'feed-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  String name;
  String url;
  bool isEnabled;
  bool isOutlook;

  CalendarFeedConfig copyWith({
    String? id,
    String? name,
    String? url,
    bool? isEnabled,
    bool? isOutlook,
  }) {
    return CalendarFeedConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      isEnabled: isEnabled ?? this.isEnabled,
      isOutlook: isOutlook ?? this.isOutlook,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'isEnabled': isEnabled,
        'isOutlook': isOutlook,
      };

  factory CalendarFeedConfig.fromJson(Map<String, dynamic> json) {
    return CalendarFeedConfig(
      id: json['id'] as String?,
      name: json['name'] as String? ?? '',
      url: json['url'] as String? ?? '',
      isEnabled: json['isEnabled'] as bool? ?? true,
      isOutlook: json['isOutlook'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalendarFeedConfig &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          url == other.url &&
          isEnabled == other.isEnabled &&
          isOutlook == other.isOutlook;

  @override
  int get hashCode => Object.hash(id, name, url, isEnabled, isOutlook);
}

class DeviceCalendarSummary {
  const DeviceCalendarSummary({
    required this.id,
    required this.title,
    required this.sourceTitle,
    this.colorHex,
    required this.isOutlookSource,
  });

  final String id;
  final String title;
  final String sourceTitle;
  final String? colorHex;
  final bool isOutlookSource;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'sourceTitle': sourceTitle,
        if (colorHex != null) 'colorHex': colorHex,
        'isOutlookSource': isOutlookSource,
      };

  factory DeviceCalendarSummary.fromJson(Map<String, dynamic> json) {
    return DeviceCalendarSummary(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      sourceTitle: json['sourceTitle'] as String? ?? '',
      colorHex: json['colorHex'] as String?,
      isOutlookSource: json['isOutlookSource'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceCalendarSummary &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          sourceTitle == other.sourceTitle &&
          colorHex == other.colorHex &&
          isOutlookSource == other.isOutlookSource;

  @override
  int get hashCode =>
      Object.hash(id, title, sourceTitle, colorHex, isOutlookSource);
}

class DeviceCalendarEvent {
  const DeviceCalendarEvent({
    required this.id,
    required this.calendarID,
    required this.calendarTitle,
    required this.title,
    this.location,
    this.notes,
    required this.startDate,
    required this.endDate,
    this.isAllDay = false,
    this.isOutlookSource = false,
    this.url,
  });

  final String id;
  final String calendarID;
  final String calendarTitle;
  final String title;
  final String? location;
  final String? notes;
  final DateTime startDate;
  final DateTime endDate;
  final bool isAllDay;
  final bool isOutlookSource;
  final String? url;

  Map<String, dynamic> toJson() => {
        'id': id,
        'calendarID': calendarID,
        'calendarTitle': calendarTitle,
        'title': title,
        if (location != null) 'location': location,
        if (notes != null) 'notes': notes,
        'startDate': FlexibleDateParser.toIsoString(startDate),
        'endDate': FlexibleDateParser.toIsoString(endDate),
        'isAllDay': isAllDay,
        'isOutlookSource': isOutlookSource,
        if (url != null) 'url': url,
      };

  factory DeviceCalendarEvent.fromJson(Map<String, dynamic> json) {
    DateTime parseTime(dynamic ms, dynamic iso) {
      if (ms is num) {
        return DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true);
      }
      return FlexibleDateParser.parse(iso) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    return DeviceCalendarEvent(
      id: json['id'] as String? ?? '',
      calendarID: json['calendarID'] as String? ??
          json['calendarId'] as String? ??
          '',
      calendarTitle: json['calendarTitle'] as String? ?? '',
      title: json['title'] as String? ?? '',
      location: json['location'] as String?,
      notes: json['notes'] as String?,
      startDate: parseTime(json['startMs'], json['startDate']),
      endDate: parseTime(json['endMs'], json['endDate']),
      isAllDay: json['isAllDay'] as bool? ?? false,
      isOutlookSource: json['isOutlookSource'] as bool? ?? false,
      url: json['url'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceCalendarEvent &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          calendarID == other.calendarID &&
          calendarTitle == other.calendarTitle &&
          title == other.title &&
          location == other.location &&
          notes == other.notes &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          isAllDay == other.isAllDay &&
          isOutlookSource == other.isOutlookSource &&
          url == other.url;

  @override
  int get hashCode => Object.hash(id, calendarID, calendarTitle, title,
      location, notes, startDate, endDate, isAllDay, isOutlookSource, url);
}

// MARK: - SBB Public Transport (transport.opendata.ch/v1)

class SBBStation {
  const SBBStation({
    this.id,
    required this.name,
  });

  final String? id;
  final String name;

  String get stableID => id ?? name;

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        'name': name,
      };

  factory SBBStation.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SBBStation(name: '');
    return SBBStation(
      id: FlexibleId.parse(json['id']),
      name: json['name'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBStation &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name;

  @override
  int get hashCode => Object.hash(id, name);
}

class SBBLocationsResponse {
  const SBBLocationsResponse({this.stations = const []});

  final List<SBBStation> stations;

  Map<String, dynamic> toJson() => {
        'stations': stations.map((s) => s.toJson()).toList(),
      };

  factory SBBLocationsResponse.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SBBLocationsResponse();
    final raw = json['stations'] as List<dynamic>? ?? const [];
    return SBBLocationsResponse(
      stations: raw
          .whereType<Map<String, dynamic>>()
          .map(SBBStation.fromJson)
          .toList(),
    );
  }
}

class SBBPrognosis {
  const SBBPrognosis({
    this.platform,
    this.departure,
    this.arrival,
  });

  final String? platform;
  final String? departure;
  final String? arrival;

  Map<String, dynamic> toJson() => {
        if (platform != null) 'platform': platform,
        if (departure != null) 'departure': departure,
        if (arrival != null) 'arrival': arrival,
      };

  factory SBBPrognosis.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SBBPrognosis();
    return SBBPrognosis(
      platform: json['platform'] as String?,
      departure: json['departure'] as String?,
      arrival: json['arrival'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBPrognosis &&
          runtimeType == other.runtimeType &&
          platform == other.platform &&
          departure == other.departure &&
          arrival == other.arrival;

  @override
  int get hashCode => Object.hash(platform, departure, arrival);
}

enum SBBTrainCategoryStyle {
  sBahn,
  longDistance,
  regional,
}

class SBBCheckpoint {
  const SBBCheckpoint({
    required this.station,
    this.departure,
    this.departureTimestamp,
    this.arrival,
    this.arrivalTimestamp,
    this.delay,
    this.platform,
    this.prognosis,
    this.cancelled,
  });

  final SBBStation station;
  final String? departure;
  final int? departureTimestamp;
  final String? arrival;
  final int? arrivalTimestamp;
  final int? delay;
  final String? platform;
  final SBBPrognosis? prognosis;
  final bool? cancelled;

  static String? _cleanPlatform(String? raw) {
    var trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    while (trimmed!.endsWith('!')) {
      trimmed = trimmed.substring(0, trimmed.length - 1).trim();
    }
    return trimmed.isEmpty ? null : trimmed;
  }

  String? get effectivePlatform =>
      _cleanPlatform(prognosis?.platform) ?? _cleanPlatform(platform);

  bool get isPlatformChanged {
    final rawProgChanged = prognosis?.platform?.trim().endsWith('!') ?? false;
    final rawPlatChanged = platform?.trim().endsWith('!') ?? false;
    if (rawProgChanged || rawPlatChanged) return true;
    final prog = _cleanPlatform(prognosis?.platform);
    final scheduled = _cleanPlatform(platform);
    if (prog != null && scheduled != null && prog != scheduled) return true;
    return false;
  }

  DateTime? get departureDate {
    if (departureTimestamp != null) {
      return DateTime.fromMillisecondsSinceEpoch(
        departureTimestamp! * 1000,
        isUtc: true,
      );
    }
    return FlexibleDateParser.parse(prognosis?.departure ?? departure);
  }

  DateTime? get arrivalDate {
    if (arrivalTimestamp != null) {
      return DateTime.fromMillisecondsSinceEpoch(
        arrivalTimestamp! * 1000,
        isUtc: true,
      );
    }
    return FlexibleDateParser.parse(prognosis?.arrival ?? arrival);
  }

  Map<String, dynamic> toJson() => {
        'station': station.toJson(),
        if (departure != null) 'departure': departure,
        if (departureTimestamp != null)
          'departureTimestamp': departureTimestamp,
        if (arrival != null) 'arrival': arrival,
        if (arrivalTimestamp != null) 'arrivalTimestamp': arrivalTimestamp,
        if (delay != null) 'delay': delay,
        if (platform != null) 'platform': platform,
        if (prognosis != null) 'prognosis': prognosis!.toJson(),
        if (cancelled != null) 'cancelled': cancelled,
      };

  factory SBBCheckpoint.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const SBBCheckpoint(station: SBBStation(name: ''));
    }
    return SBBCheckpoint(
      station: SBBStation.fromJson(json['station'] as Map<String, dynamic>?),
      departure: json['departure'] as String?,
      departureTimestamp: (json['departureTimestamp'] as num?)?.toInt(),
      arrival: json['arrival'] as String?,
      arrivalTimestamp: (json['arrivalTimestamp'] as num?)?.toInt(),
      delay: (json['delay'] as num?)?.toInt(),
      platform: json['platform'] as String?,
      prognosis: json['prognosis'] is Map<String, dynamic>
          ? SBBPrognosis.fromJson(json['prognosis'] as Map<String, dynamic>)
          : null,
      cancelled: json['cancelled'] as bool?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBCheckpoint &&
          runtimeType == other.runtimeType &&
          station == other.station &&
          departure == other.departure &&
          departureTimestamp == other.departureTimestamp &&
          arrival == other.arrival &&
          arrivalTimestamp == other.arrivalTimestamp &&
          delay == other.delay &&
          platform == other.platform &&
          prognosis == other.prognosis &&
          cancelled == other.cancelled;

  @override
  int get hashCode => Object.hash(station, departure, departureTimestamp,
      arrival, arrivalTimestamp, delay, platform, prognosis, cancelled);
}

class SBBJourney {
  const SBBJourney({
    this.name,
    this.category,
    this.number,
    this.to,
  });

  final String? name;
  final String? category;
  final String? number;
  final String? to;

  static final RegExp _digitsOnly = RegExp(r'^\d+$');
  static const Set<String> _internationalCats = {
    'ICE',
    'TGV',
    'RJX',
    'NJ',
    'EN',
  };

  String get displayLine => displayLineWithFallback(null);

  String displayLineWithFallback(String? fallbackProduct) {
    final cat = (category ?? '').trim();
    final rawNum = (number ?? '').trim();
    final rawName = (name ?? '').trim();

    if (cat.isNotEmpty) {
      final catUp = cat.toUpperCase();
      final String cleanNum;
      if (_isInternalRunNumber(rawNum, rawName, catUp)) {
        cleanNum = _extractLineNumber(fallbackProduct, catUp) ?? '';
      } else {
        cleanNum = rawNum;
      }

      if (catUp == 'S' || catUp == 'SN') {
        if (cleanNum.isEmpty) return catUp;
        final numUp = cleanNum.toUpperCase();
        return numUp.startsWith(catUp) ? numUp : '$catUp$cleanNum';
      }
      if (catUp == 'T' || catUp == 'NFT') {
        return cleanNum.isEmpty ? 'Tram' : 'Tram $cleanNum';
      }
      if (const {'B', 'NFB', 'BUS', 'NFO'}.contains(catUp)) {
        return cleanNum.isEmpty ? 'Bus' : 'Bus $cleanNum';
      }
      if (catUp == 'BAT') {
        return cleanNum.isEmpty ? 'BAT' : 'BAT $cleanNum';
      }
      if (cleanNum.isEmpty) return cat;
      return cleanNum.toUpperCase().startsWith(catUp)
          ? cleanNum
          : '$cat $cleanNum';
    }

    if (rawName.isNotEmpty && !_digitsOnly.hasMatch(rawName)) {
      return rawName;
    }

    if (rawNum.isNotEmpty && !_isInternalRunNumber(rawNum, rawName, '')) {
      return rawNum;
    }

    final fallback = fallbackProduct?.trim();
    if (fallback != null && fallback.isNotEmpty) {
      return fallback;
    }

    return 'SBB';
  }

  static bool _isInternalRunNumber(
    String numStr,
    String rawName,
    String categoryUpper,
  ) {
    if (numStr.isEmpty || !_digitsOnly.hasMatch(numStr)) return false;
    if (numStr.length >= 4 && numStr.startsWith('0')) {
      return true;
    }
    if (numStr.length >= 4 &&
        !_internationalCats.contains(categoryUpper) &&
        numStr == rawName) {
      return true;
    }
    return false;
  }

  static String? _extractLineNumber(String? product, String catUp) {
    final trimmed = product?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final upper = trimmed.toUpperCase();
    if (!upper.startsWith(catUp)) return null;
    final suffix = trimmed.substring(catUp.length).trim();
    if (suffix.isEmpty ||
        suffix.length > 3 ||
        !_digitsOnly.hasMatch(suffix) ||
        suffix.startsWith('0')) {
      return null;
    }
    return suffix;
  }

  Map<String, dynamic> toJson() => {
        if (name != null) 'name': name,
        if (category != null) 'category': category,
        if (number != null) 'number': number,
        if (to != null) 'to': to,
      };

  factory SBBJourney.fromJson(Map<String, dynamic> json) {
    return SBBJourney(
      name: json['name'] as String?,
      category: json['category'] as String?,
      number: json['number'] as String?,
      to: json['to'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBJourney &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          category == other.category &&
          number == other.number &&
          to == other.to;

  @override
  int get hashCode => Object.hash(name, category, number, to);
}

class SBBWalk {
  const SBBWalk({this.duration});

  final int? duration;

  int? get minutes {
    if (duration == null) return null;
    final rounded = (duration! / 60.0).round();
    return rounded < 1 ? 1 : rounded;
  }

  Map<String, dynamic> toJson() => {
        if (duration != null) 'duration': duration,
      };

  factory SBBWalk.fromJson(Map<String, dynamic> json) {
    return SBBWalk(duration: (json['duration'] as num?)?.toInt());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBWalk &&
          runtimeType == other.runtimeType &&
          duration == other.duration;

  @override
  int get hashCode => duration.hashCode;
}

class SBBSection {
  const SBBSection({
    this.journey,
    this.walk,
    required this.departure,
    required this.arrival,
  });

  final SBBJourney? journey;
  final SBBWalk? walk;
  final SBBCheckpoint departure;
  final SBBCheckpoint arrival;

  String get id =>
      '${departure.departureTimestamp ?? 0}-${arrival.arrivalTimestamp ?? 0}-${journey?.displayLine ?? 'walk'}';

  bool get isWalk => journey == null && walk != null;

  Map<String, dynamic> toJson() => {
        if (journey != null) 'journey': journey!.toJson(),
        if (walk != null) 'walk': walk!.toJson(),
        'departure': departure.toJson(),
        'arrival': arrival.toJson(),
      };

  factory SBBSection.fromJson(Map<String, dynamic> json) {
    return SBBSection(
      journey: json['journey'] is Map<String, dynamic>
          ? SBBJourney.fromJson(json['journey'] as Map<String, dynamic>)
          : null,
      walk: json['walk'] is Map<String, dynamic>
          ? SBBWalk.fromJson(json['walk'] as Map<String, dynamic>)
          : null,
      departure:
          SBBCheckpoint.fromJson(json['departure'] as Map<String, dynamic>?),
      arrival: SBBCheckpoint.fromJson(json['arrival'] as Map<String, dynamic>?),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBSection &&
          runtimeType == other.runtimeType &&
          journey == other.journey &&
          walk == other.walk &&
          departure == other.departure &&
          arrival == other.arrival;

  @override
  int get hashCode => Object.hash(journey, walk, departure, arrival);
}

class SBBConnection {
  const SBBConnection({
    required this.from,
    required this.to,
    this.duration,
    this.transfers,
    this.products,
    this.sections,
    this.cancelled,
  });

  final SBBCheckpoint from;
  final SBBCheckpoint to;
  final String? duration;
  final int? transfers;
  final List<String>? products;
  final List<SBBSection>? sections;
  final bool? cancelled;

  bool get isCancelled {
    if (cancelled == true || from.cancelled == true || to.cancelled == true) {
      return true;
    }
    return (sections ?? const []).any(
      (s) => s.departure.cancelled == true || s.arrival.cancelled == true,
    );
  }

  static SBBTrainCategoryStyle categoryStyleFor(String line) {
    final upper = line.trim().toUpperCase();
    const longDistPrefixes = ['IR', 'IC', 'EC', 'ICE', 'TGV', 'RJX', 'PE'];
    if (longDistPrefixes.any(upper.startsWith)) {
      return SBBTrainCategoryStyle.longDistance;
    }
    if (upper.startsWith('SN')) {
      return SBBTrainCategoryStyle.sBahn;
    }
    if (upper.startsWith('S')) {
      final rest = upper.substring(1).trim();
      if (rest.isNotEmpty && RegExp(r'^\d').hasMatch(rest)) {
        return SBBTrainCategoryStyle.sBahn;
      }
    }
    return SBBTrainCategoryStyle.regional;
  }

  String get id =>
      '${from.departureTimestamp ?? 0}-${to.arrivalTimestamp ?? 0}-${(products ?? const []).join(',')}';

  List<SBBSection> get transitSections =>
      (sections ?? const []).where((s) => s.journey != null).toList();

  String get primaryProduct {
    final transits = transitSections;
    if (transits.isNotEmpty && transits.first.journey != null) {
      final line = displayLineForTransitIndex(0, transits.first.journey!);
      if (line.isNotEmpty) return line;
    }
    if (products != null && products!.isNotEmpty) return products!.first;
    return 'SBB';
  }

  String displayLineForTransitIndex(int index, SBBJourney journey) {
    final transits = transitSections;
    final prods = products;
    String? fallback;
    if (prods != null &&
        prods.length == transits.length &&
        index >= 0 &&
        index < prods.length) {
      fallback = prods[index];
    } else if (prods != null && prods.length == 1 && transits.length == 1) {
      fallback = prods[0];
    }
    return journey.displayLineWithFallback(fallback);
  }

  String? get effectiveDeparturePlatform {
    if (from.effectivePlatform != null) return from.effectivePlatform;
    final transits = transitSections;
    return transits.isNotEmpty ? transits.first.departure.effectivePlatform : null;
  }

  bool get isDeparturePlatformChanged {
    if (from.effectivePlatform != null) return from.isPlatformChanged;
    final transits = transitSections;
    return transits.isNotEmpty
        ? transits.first.departure.isPlatformChanged
        : false;
  }

  String? get effectiveArrivalPlatform {
    if (to.effectivePlatform != null) return to.effectivePlatform;
    final transits = transitSections;
    return transits.isNotEmpty ? transits.last.arrival.effectivePlatform : null;
  }

  List<String> get transferStations {
    final transits = transitSections;
    if (transits.length <= 1) return const [];
    return transits
        .sublist(0, transits.length - 1)
        .map((s) => s.arrival.station.name)
        .toList();
  }

  /// Signature matching product line + departure HH:mm (in Europe/Zurich) for user pinning.
  String get signature {
    final depDate = from.departureDate;
    final time = depDate != null ? ZurichTime.formatHHmm(depDate) : '';
    return '$primaryProduct|$time';
  }

  /// Converts SBB duration format `"00d00:33:00"` into `"33 min"` or `"1h 05m"`.
  String? get formattedDuration {
    if (duration == null) return null;
    final timePart = duration!.split('d').last;
    final comps = timePart
        .split(':')
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    if (comps.length < 2) return duration;
    final hours = comps[0];
    final mins = comps[1];
    if (hours == 0) return '$mins min';
    return '${hours}h ${mins.toString().padLeft(2, '0')}m';
  }

  Map<String, dynamic> toJson() => {
        'from': from.toJson(),
        'to': to.toJson(),
        if (duration != null) 'duration': duration,
        if (transfers != null) 'transfers': transfers,
        if (products != null) 'products': products,
        if (sections != null)
          'sections': sections!.map((s) => s.toJson()).toList(),
        if (cancelled != null) 'cancelled': cancelled,
      };

  factory SBBConnection.fromJson(Map<String, dynamic> json) {
    return SBBConnection(
      from: SBBCheckpoint.fromJson(json['from'] as Map<String, dynamic>?),
      to: SBBCheckpoint.fromJson(json['to'] as Map<String, dynamic>?),
      duration: json['duration'] as String?,
      transfers: (json['transfers'] as num?)?.toInt(),
      products: (json['products'] as List<dynamic>?)
          ?.whereType<String>()
          .toList(),
      sections: (json['sections'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(SBBSection.fromJson)
          .toList(),
      cancelled: json['cancelled'] as bool?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SBBConnection &&
          runtimeType == other.runtimeType &&
          from == other.from &&
          to == other.to &&
          duration == other.duration &&
          transfers == other.transfers &&
          _nullableListEquals(products, other.products) &&
          _nullableListEquals(sections, other.sections) &&
          cancelled == other.cancelled;

  @override
  int get hashCode => Object.hash(
        from,
        to,
        duration,
        transfers,
        products == null ? null : Object.hashAll(products!),
        sections == null ? null : Object.hashAll(sections!),
        cancelled,
      );
}

class SBBConnectionsResponse {
  const SBBConnectionsResponse({this.connections = const []});

  final List<SBBConnection> connections;

  Map<String, dynamic> toJson() => {
        'connections': connections.map((c) => c.toJson()).toList(),
      };

  factory SBBConnectionsResponse.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SBBConnectionsResponse();
    final raw = json['connections'] as List<dynamic>? ?? const [];
    return SBBConnectionsResponse(
      connections: raw
          .whereType<Map<String, dynamic>>()
          .map(SBBConnection.fromJson)
          .toList(),
    );
  }
}

enum CommuteMode {
  sbbAPI('sbbAPI'),
  manual('manual');

  const CommuteMode(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  String displayLabel(AppLanguage language) {
    switch (this) {
      case CommuteMode.sbbAPI:
        return language == AppLanguage.german ? 'SBB Live-API' : 'SBB Live API';
      case CommuteMode.manual:
        return language == AppLanguage.german ? 'Manuell' : 'Manual Entry';
    }
  }

  String toJson() => rawValue;

  static CommuteMode fromJson(dynamic value) {
    if (value is String) {
      for (final mode in CommuteMode.values) {
        if (mode.rawValue == value) return mode;
      }
    }
    return CommuteMode.sbbAPI;
  }
}

class ManualTrainEntry {
  ManualTrainEntry({
    String? id,
    required this.line,
    required this.fromStation,
    required this.toStation,
    required this.departureTime,
    required this.arrivalTime,
    this.platform = '',
  }) : id = id ?? 'train-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  String line;
  String fromStation;
  String toStation;
  String departureTime;
  String arrivalTime;
  String platform;

  Map<String, dynamic> toJson() => {
        'id': id,
        'line': line,
        'fromStation': fromStation,
        'toStation': toStation,
        'departureTime': departureTime,
        'arrivalTime': arrivalTime,
        'platform': platform,
      };

  factory ManualTrainEntry.fromJson(Map<String, dynamic> json) {
    return ManualTrainEntry(
      id: json['id'] as String?,
      line: json['line'] as String? ?? '',
      fromStation: json['fromStation'] as String? ?? '',
      toStation: json['toStation'] as String? ?? '',
      departureTime: json['departureTime'] as String? ?? '',
      arrivalTime: json['arrivalTime'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ManualTrainEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          line == other.line &&
          fromStation == other.fromStation &&
          toStation == other.toStation &&
          departureTime == other.departureTime &&
          arrivalTime == other.arrivalTime &&
          platform == other.platform;

  @override
  int get hashCode => Object.hash(
      id, line, fromStation, toStation, departureTime, arrivalTime, platform);
}

enum BBCCampus {
  bern(
    rawValue: 'bern',
    displayName: 'Bbc Bern',
    city: 'Bern',
    postalCode: '3018',
    workplaceLabel: '3018 Bern',
    streetAddress: 'Bahnhöheweg 70, 3018 Bern',
    latitude: 46.937485,
    longitude: 7.395237,
    nearestSBBStation: 'Bern Bümpliz Süd',
    nearestSBBStationID: '8504106',
  ),
  zurich(
    rawValue: 'zurich',
    displayName: 'Bbc Zürich',
    city: 'Zürich',
    postalCode: '8048',
    workplaceLabel: '8048 Zürich',
    streetAddress: 'Max-Högger-Strasse 2, 8048 Zürich',
    latitude: 47.391484,
    longitude: 8.488963,
    nearestSBBStation: 'Zürich Altstetten',
    nearestSBBStationID: '8503001',
  ),
  stGallen(
    rawValue: 'stGallen',
    displayName: 'Bbc St. Gallen',
    city: 'St. Gallen',
    postalCode: '9000',
    workplaceLabel: '9000 St. Gallen',
    streetAddress: 'Bogenstrasse 9, 9000 St. Gallen',
    latitude: 47.423177,
    longitude: 9.369896,
    nearestSBBStation: 'St. Gallen',
    nearestSBBStationID: '8506302',
  );

  const BBCCampus({
    required this.rawValue,
    required this.displayName,
    required this.city,
    required this.postalCode,
    required this.workplaceLabel,
    required this.streetAddress,
    required this.latitude,
    required this.longitude,
    required this.nearestSBBStation,
    required this.nearestSBBStationID,
  });

  final String rawValue;
  final String displayName;
  final String city;
  final String postalCode;
  final String workplaceLabel;
  final String streetAddress;
  final double latitude;
  final double longitude;
  final String nearestSBBStation;
  final String nearestSBBStationID;

  String get id => rawValue;

  String get district => workplaceLabel;

  SavedWeatherPlace get weatherPlace => SavedWeatherPlace(
        id: 'bbc-$rawValue',
        name: workplaceLabel,
        region: district,
        countryCode: 'CH',
        latitude: latitude,
        longitude: longitude,
        postalCode: postalCode,
      );

  String toJson() => rawValue;

  static BBCCampus? fromJson(dynamic value) {
    if (value is String) {
      for (final campus in BBCCampus.values) {
        if (campus.rawValue == value) return campus;
      }
    }
    return null;
  }
}

enum CommuteLegPeriod {
  morning('morning'),
  evening('evening');

  const CommuteLegPeriod(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  String toJson() => rawValue;

  static CommuteLegPeriod? fromJson(dynamic value) {
    if (value is String) {
      for (final period in CommuteLegPeriod.values) {
        if (period.rawValue == value) return period;
      }
    }
    return null;
  }
}

class CommutePreferences {
  CommutePreferences({
    this.mode = CommuteMode.sbbAPI,
    this.homeStation = '',
    this.workplaceStation = '',
    this.preferredTrainSignature,
    List<ManualTrainEntry>? manualTrains,
    this.selectedCampus,
    this.activePeriod = CommuteLegPeriod.morning,
    this.useMorningArrivalTime = true,
    this.morningArrivalTime = '07:39',
    this.useEveningDepartureTime = true,
    this.eveningDepartureTime = '17:05',
  }) : manualTrains = manualTrains ?? [];

  CommuteMode mode;
  String homeStation;
  String workplaceStation;
  String? preferredTrainSignature;
  List<ManualTrainEntry> manualTrains;
  BBCCampus? selectedCampus;
  CommuteLegPeriod activePeriod;
  bool useMorningArrivalTime;
  String morningArrivalTime;
  bool useEveningDepartureTime;
  String eveningDepartureTime;

  bool get useTargetArrivalTime => useMorningArrivalTime;
  set useTargetArrivalTime(bool value) => useMorningArrivalTime = value;

  String get targetArrivalTime => morningArrivalTime;
  set targetArrivalTime(String value) => morningArrivalTime = value;

  List<CommuteLegPeriod> get enabledPeriods => [
    if (useMorningArrivalTime) CommuteLegPeriod.morning,
    if (useEveningDepartureTime) CommuteLegPeriod.evening,
  ];

  bool get hasBothPeriodsEnabled =>
      useMorningArrivalTime && useEveningDepartureTime;

  bool get hasAnyPeriodEnabled =>
      useMorningArrivalTime || useEveningDepartureTime;

  CommuteLegPeriod get effectiveActivePeriod {
    if (useMorningArrivalTime && !useEveningDepartureTime) {
      return CommuteLegPeriod.morning;
    }
    if (!useMorningArrivalTime && useEveningDepartureTime) {
      return CommuteLegPeriod.evening;
    }
    return activePeriod;
  }

  bool get reverseDirection =>
      effectiveActivePeriod == CommuteLegPeriod.evening;
  set reverseDirection(bool value) =>
      activePeriod = value ? CommuteLegPeriod.evening : CommuteLegPeriod.morning;

  String get activeFromStation =>
      effectiveActivePeriod == CommuteLegPeriod.morning
          ? homeStation
          : workplaceStation;

  String get activeToStation =>
      effectiveActivePeriod == CommuteLegPeriod.morning
          ? workplaceStation
          : homeStation;

  String? get activeQueryTime {
    switch (effectiveActivePeriod) {
      case CommuteLegPeriod.morning:
        if (!useMorningArrivalTime) return null;
        final trimmed = morningArrivalTime.trim();
        return trimmed.isEmpty ? null : trimmed;
      case CommuteLegPeriod.evening:
        if (!useEveningDepartureTime) return null;
        final trimmed = eveningDepartureTime.trim();
        return trimmed.isEmpty ? null : trimmed;
    }
  }

  bool get activeQueryIsArrival =>
      effectiveActivePeriod == CommuteLegPeriod.morning;

  bool get hasConfiguredRoute =>
      homeStation.trim().isNotEmpty && workplaceStation.trim().isNotEmpty;

  CommutePreferences copyWith({
    CommuteMode? mode,
    String? homeStation,
    String? workplaceStation,
    String? preferredTrainSignature,
    bool clearPreferredTrainSignature = false,
    List<ManualTrainEntry>? manualTrains,
    BBCCampus? selectedCampus,
    bool clearSelectedCampus = false,
    CommuteLegPeriod? activePeriod,
    bool? useMorningArrivalTime,
    String? morningArrivalTime,
    bool? useEveningDepartureTime,
    String? eveningDepartureTime,
  }) {
    return CommutePreferences(
      mode: mode ?? this.mode,
      homeStation: homeStation ?? this.homeStation,
      workplaceStation: workplaceStation ?? this.workplaceStation,
      preferredTrainSignature: clearPreferredTrainSignature
          ? null
          : (preferredTrainSignature ?? this.preferredTrainSignature),
      manualTrains: manualTrains ?? List<ManualTrainEntry>.from(this.manualTrains),
      selectedCampus: clearSelectedCampus
          ? null
          : (selectedCampus ?? this.selectedCampus),
      activePeriod: activePeriod ?? this.activePeriod,
      useMorningArrivalTime:
          useMorningArrivalTime ?? this.useMorningArrivalTime,
      morningArrivalTime: morningArrivalTime ?? this.morningArrivalTime,
      useEveningDepartureTime:
          useEveningDepartureTime ?? this.useEveningDepartureTime,
      eveningDepartureTime: eveningDepartureTime ?? this.eveningDepartureTime,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.toJson(),
        'homeStation': homeStation,
        'workplaceStation': workplaceStation,
        if (preferredTrainSignature != null)
          'preferredTrainSignature': preferredTrainSignature,
        'manualTrains': manualTrains.map((t) => t.toJson()).toList(),
        if (selectedCampus != null) 'selectedCampus': selectedCampus!.toJson(),
        'activePeriod': activePeriod.toJson(),
        'useMorningArrivalTime': useMorningArrivalTime,
        'morningArrivalTime': morningArrivalTime,
        'useEveningDepartureTime': useEveningDepartureTime,
        'eveningDepartureTime': eveningDepartureTime,
      };

  factory CommutePreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CommutePreferences();

    final parsedPeriod = CommuteLegPeriod.fromJson(json['activePeriod']);
    final legacyReverse = json['reverseDirection'] as bool?;
    final activePeriod = parsedPeriod ??
        (legacyReverse == true
            ? CommuteLegPeriod.evening
            : CommuteLegPeriod.morning);

    final useMorning = (json['useMorningArrivalTime'] as bool?) ??
        (json['useTargetArrivalTime'] as bool?) ??
        true;

    final decodedMorning = (json['morningArrivalTime'] as String?)?.trim();
    final decodedLegacyTarget = (json['targetArrivalTime'] as String?)?.trim();
    final String morningArrivalTime;
    if (decodedMorning != null && decodedMorning.isNotEmpty) {
      morningArrivalTime = decodedMorning;
    } else if (decodedLegacyTarget != null && decodedLegacyTarget.isNotEmpty) {
      morningArrivalTime = decodedLegacyTarget;
    } else {
      morningArrivalTime = '07:39';
    }

    final useEvening = json['useEveningDepartureTime'] as bool? ?? true;
    final decodedEvening = (json['eveningDepartureTime'] as String?)?.trim();
    final eveningDepartureTime =
        (decodedEvening != null && decodedEvening.isNotEmpty)
            ? decodedEvening
            : '17:05';

    return CommutePreferences(
      mode: CommuteMode.fromJson(json['mode']),
      homeStation: json['homeStation'] as String? ?? '',
      workplaceStation: json['workplaceStation'] as String? ?? '',
      preferredTrainSignature: json['preferredTrainSignature'] as String?,
      manualTrains: (json['manualTrains'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ManualTrainEntry.fromJson)
          .toList(),
      selectedCampus: BBCCampus.fromJson(json['selectedCampus']),
      activePeriod: activePeriod,
      useMorningArrivalTime: useMorning,
      morningArrivalTime: morningArrivalTime,
      useEveningDepartureTime: useEvening,
      eveningDepartureTime: eveningDepartureTime,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CommutePreferences &&
          runtimeType == other.runtimeType &&
          mode == other.mode &&
          homeStation == other.homeStation &&
          workplaceStation == other.workplaceStation &&
          preferredTrainSignature == other.preferredTrainSignature &&
          _listEquals(manualTrains, other.manualTrains) &&
          selectedCampus == other.selectedCampus &&
          activePeriod == other.activePeriod &&
          useMorningArrivalTime == other.useMorningArrivalTime &&
          morningArrivalTime == other.morningArrivalTime &&
          useEveningDepartureTime == other.useEveningDepartureTime &&
          eveningDepartureTime == other.eveningDepartureTime;

  @override
  int get hashCode => Object.hash(
        mode,
        homeStation,
        workplaceStation,
        preferredTrainSignature,
        Object.hashAll(manualTrains),
        selectedCampus,
        activePeriod,
        useMorningArrivalTime,
        morningArrivalTime,
        useEveningDepartureTime,
        eveningDepartureTime,
      );
}

// MARK: - Weather (Open-Meteo + MeteoSwiss)

class SavedWeatherPlace {
  SavedWeatherPlace({
    required this.id,
    required this.name,
    this.region,
    this.countryCode,
    required this.latitude,
    required this.longitude,
    this.postalCode,
  });

  String id;
  String name;
  String? region;
  String? countryCode;
  double latitude;
  double longitude;
  String? postalCode;

  String get subtitle => [region, countryCode]
      .whereType<String>()
      .where((s) => s.isNotEmpty)
      .join(', ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (region != null) 'region': region,
        if (countryCode != null) 'countryCode': countryCode,
        'latitude': latitude,
        'longitude': longitude,
        if (postalCode != null) 'postalCode': postalCode,
      };

  factory SavedWeatherPlace.fromJson(Map<String, dynamic> json) {
    return SavedWeatherPlace(
      id: FlexibleId.parse(json['id']) ?? '',
      name: json['name'] as String? ?? '',
      region: json['region'] as String?,
      countryCode: json['countryCode'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      postalCode: json['postalCode'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedWeatherPlace &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          region == other.region &&
          countryCode == other.countryCode &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          postalCode == other.postalCode;

  @override
  int get hashCode => Object.hash(
      id, name, region, countryCode, latitude, longitude, postalCode);
}

class OpenMeteoGeocodingResult {
  const OpenMeteoGeocodingResult({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.countryCode,
    this.admin1,
    this.postcodes,
  });

  final int id;
  final String name;
  final double latitude;
  final double longitude;
  final String? countryCode;
  final String? admin1;
  final List<String>? postcodes;

  static final RegExp _fourDigits = RegExp(r'^\d{4}$');

  static bool isFourDigitSwissPostalCode(String raw) =>
      _fourDigits.hasMatch(raw.trim());

  SavedWeatherPlace toSavedPlace({String? preferredPostalCode}) {
    final isSwissOrUnspecified =
        countryCode == null || countryCode!.toUpperCase() == 'CH';
    final fourDigitCodes = (postcodes ?? const [])
        .map((c) => c.trim())
        .where(isFourDigitSwissPostalCode)
        .toList();

    String? resolvedPLZ;
    if (isSwissOrUnspecified) {
      final preferred = preferredPostalCode?.trim();
      if (preferred != null && isFourDigitSwissPostalCode(preferred)) {
        if (fourDigitCodes.contains(preferred) || fourDigitCodes.isEmpty) {
          resolvedPLZ = preferred;
        } else {
          resolvedPLZ = fourDigitCodes.isNotEmpty ? fourDigitCodes.first : null;
        }
      } else {
        resolvedPLZ = fourDigitCodes.isNotEmpty ? fourDigitCodes.first : null;
      }
    }

    return SavedWeatherPlace(
      id: '$id',
      name: name,
      region: admin1,
      countryCode: countryCode,
      latitude: latitude,
      longitude: longitude,
      postalCode: resolvedPLZ,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        if (countryCode != null) 'country_code': countryCode,
        if (admin1 != null) 'admin1': admin1,
        if (postcodes != null) 'postcodes': postcodes,
      };

  factory OpenMeteoGeocodingResult.fromJson(Map<String, dynamic> json) {
    return OpenMeteoGeocodingResult(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      countryCode: json['country_code'] as String?,
      admin1: json['admin1'] as String?,
      postcodes: (json['postcodes'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenMeteoGeocodingResult &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          countryCode == other.countryCode &&
          admin1 == other.admin1 &&
          _nullableListEquals(postcodes, other.postcodes);

  @override
  int get hashCode => Object.hash(
        id,
        name,
        latitude,
        longitude,
        countryCode,
        admin1,
        postcodes == null ? null : Object.hashAll(postcodes!),
      );
}

class OpenMeteoGeocodingResponse {
  const OpenMeteoGeocodingResponse({this.results});

  final List<OpenMeteoGeocodingResult>? results;

  factory OpenMeteoGeocodingResponse.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OpenMeteoGeocodingResponse();
    final raw = json['results'] as List<dynamic>?;
    return OpenMeteoGeocodingResponse(
      results: raw
          ?.whereType<Map<String, dynamic>>()
          .map(OpenMeteoGeocodingResult.fromJson)
          .toList(),
    );
  }
}

class OpenMeteoCurrent {
  const OpenMeteoCurrent({
    required this.temperature2m,
    this.apparentTemperature,
    required this.weatherCode,
    this.windSpeed10m,
    this.precipitation,
  });

  final double temperature2m;
  final double? apparentTemperature;
  final int weatherCode;
  final double? windSpeed10m;
  final double? precipitation;

  factory OpenMeteoCurrent.fromJson(Map<String, dynamic> json) {
    return OpenMeteoCurrent(
      temperature2m: (json['temperature_2m'] as num?)?.toDouble() ?? 0.0,
      apparentTemperature: (json['apparent_temperature'] as num?)?.toDouble(),
      weatherCode: (json['weather_code'] as num?)?.toInt() ?? 0,
      windSpeed10m: (json['wind_speed_10m'] as num?)?.toDouble(),
      precipitation: (json['precipitation'] as num?)?.toDouble(),
    );
  }
}

class OpenMeteoDaily {
  const OpenMeteoDaily({
    this.weatherCode,
    this.temperature2mMax,
    this.temperature2mMin,
    this.precipitationProbabilityMax,
  });

  final List<int>? weatherCode;
  final List<double>? temperature2mMax;
  final List<double>? temperature2mMin;
  final List<int>? precipitationProbabilityMax;

  factory OpenMeteoDaily.fromJson(Map<String, dynamic> json) {
    return OpenMeteoDaily(
      weatherCode: (json['weather_code'] as List<dynamic>?)
          ?.whereType<num>()
          .map((e) => e.toInt())
          .toList(),
      temperature2mMax: (json['temperature_2m_max'] as List<dynamic>?)
          ?.whereType<num>()
          .map((e) => e.toDouble())
          .toList(),
      temperature2mMin: (json['temperature_2m_min'] as List<dynamic>?)
          ?.whereType<num>()
          .map((e) => e.toDouble())
          .toList(),
      precipitationProbabilityMax:
          (json['precipitation_probability_max'] as List<dynamic>?)
              ?.whereType<num>()
              .map((e) => e.toInt())
              .toList(),
    );
  }
}

class OpenMeteoForecastResponse {
  const OpenMeteoForecastResponse({this.current, this.daily});

  final OpenMeteoCurrent? current;
  final OpenMeteoDaily? daily;

  factory OpenMeteoForecastResponse.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OpenMeteoForecastResponse();
    return OpenMeteoForecastResponse(
      current: json['current'] is Map<String, dynamic>
          ? OpenMeteoCurrent.fromJson(json['current'] as Map<String, dynamic>)
          : null,
      daily: json['daily'] is Map<String, dynamic>
          ? OpenMeteoDaily.fromJson(json['daily'] as Map<String, dynamic>)
          : null,
    );
  }
}

class MeteoSwissCurrentWeather {
  const MeteoSwissCurrentWeather({
    this.icon,
    this.iconV2,
    this.temperature,
  });

  final int? icon;
  final int? iconV2;
  final double? temperature;

  Map<String, dynamic> toJson() => {
        if (icon != null) 'icon': icon,
        if (iconV2 != null) 'iconV2': iconV2,
        if (temperature != null) 'temperature': temperature,
      };

  factory MeteoSwissCurrentWeather.fromJson(Map<String, dynamic> json) {
    return MeteoSwissCurrentWeather(
      icon: (json['icon'] as num?)?.toInt(),
      iconV2: (json['iconV2'] as num?)?.toInt(),
      temperature: (json['temperature'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MeteoSwissCurrentWeather &&
          runtimeType == other.runtimeType &&
          icon == other.icon &&
          iconV2 == other.iconV2 &&
          temperature == other.temperature;

  @override
  int get hashCode => Object.hash(icon, iconV2, temperature);
}

class MeteoSwissForecastDay {
  const MeteoSwissForecastDay({
    this.temperatureMin,
    this.temperatureMax,
    this.precipitation,
    this.precipitationProbability,
    this.iconDay,
    this.iconDayV2,
  });

  final double? temperatureMin;
  final double? temperatureMax;
  final double? precipitation;
  final int? precipitationProbability;
  final int? iconDay;
  final int? iconDayV2;

  Map<String, dynamic> toJson() => {
        if (temperatureMin != null) 'temperatureMin': temperatureMin,
        if (temperatureMax != null) 'temperatureMax': temperatureMax,
        if (precipitation != null) 'precipitation': precipitation,
        if (precipitationProbability != null)
          'precipitationProbability': precipitationProbability,
        if (iconDay != null) 'iconDay': iconDay,
        if (iconDayV2 != null) 'iconDayV2': iconDayV2,
      };

  factory MeteoSwissForecastDay.fromJson(Map<String, dynamic> json) {
    return MeteoSwissForecastDay(
      temperatureMin: (json['temperatureMin'] as num?)?.toDouble(),
      temperatureMax: (json['temperatureMax'] as num?)?.toDouble(),
      precipitation: (json['precipitation'] as num?)?.toDouble(),
      precipitationProbability:
          (json['precipitationProbability'] as num?)?.toInt(),
      iconDay: (json['iconDay'] as num?)?.toInt(),
      iconDayV2: (json['iconDayV2'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MeteoSwissForecastDay &&
          runtimeType == other.runtimeType &&
          temperatureMin == other.temperatureMin &&
          temperatureMax == other.temperatureMax &&
          precipitation == other.precipitation &&
          precipitationProbability == other.precipitationProbability &&
          iconDay == other.iconDay &&
          iconDayV2 == other.iconDayV2;

  @override
  int get hashCode => Object.hash(
        temperatureMin,
        temperatureMax,
        precipitation,
        precipitationProbability,
        iconDay,
        iconDayV2,
      );
}

class MeteoSwissPLZDetailResponse {
  const MeteoSwissPLZDetailResponse({
    this.currentWeather,
    this.forecast,
  });

  final MeteoSwissCurrentWeather? currentWeather;
  final List<MeteoSwissForecastDay>? forecast;

  Map<String, dynamic> toJson() => {
        if (currentWeather != null) 'currentWeather': currentWeather!.toJson(),
        if (forecast != null)
          'forecast': forecast!.map((d) => d.toJson()).toList(),
      };

  factory MeteoSwissPLZDetailResponse.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const MeteoSwissPLZDetailResponse();
    return MeteoSwissPLZDetailResponse(
      currentWeather: json['currentWeather'] is Map<String, dynamic>
          ? MeteoSwissCurrentWeather.fromJson(
              json['currentWeather'] as Map<String, dynamic>,
            )
          : null,
      forecast: (json['forecast'] as List<dynamic>?)
          ?.whereType<Map<String, dynamic>>()
          .map(MeteoSwissForecastDay.fromJson)
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MeteoSwissPLZDetailResponse &&
          runtimeType == other.runtimeType &&
          currentWeather == other.currentWeather &&
          _nullableListEquals(forecast, other.forecast);

  @override
  int get hashCode => Object.hash(
        currentWeather,
        forecast == null ? null : Object.hashAll(forecast!),
      );
}

typedef MeteoSwiss = MeteoSwissPLZDetailResponse;

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.place,
    required this.temperatureC,
    this.apparentTemperatureC,
    required this.weatherCode,
    this.highC,
    this.lowC,
    this.precipitationProbability,
    this.windSpeedKmh,
    required this.fetchedAt,
    this.sourceLabel,
  });

  final SavedWeatherPlace place;
  final double temperatureC;
  final double? apparentTemperatureC;
  final int weatherCode;
  final double? highC;
  final double? lowC;
  final int? precipitationProbability;
  final double? windSpeedKmh;
  final DateTime fetchedAt;
  final String? sourceLabel;

  Map<String, dynamic> toJson() => {
        'place': place.toJson(),
        'temperatureC': temperatureC,
        if (apparentTemperatureC != null)
          'apparentTemperatureC': apparentTemperatureC,
        'weatherCode': weatherCode,
        if (highC != null) 'highC': highC,
        if (lowC != null) 'lowC': lowC,
        if (precipitationProbability != null)
          'precipitationProbability': precipitationProbability,
        if (windSpeedKmh != null) 'windSpeedKmh': windSpeedKmh,
        'fetchedAt': FlexibleDateParser.toIsoString(fetchedAt),
        if (sourceLabel != null) 'sourceLabel': sourceLabel,
      };

  factory WeatherSnapshot.fromJson(Map<String, dynamic> json) {
    return WeatherSnapshot(
      place: json['place'] is Map<String, dynamic>
          ? SavedWeatherPlace.fromJson(json['place'] as Map<String, dynamic>)
          : SavedWeatherPlace(id: '', name: '', latitude: 0, longitude: 0),
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 0.0,
      apparentTemperatureC: (json['apparentTemperatureC'] as num?)?.toDouble(),
      weatherCode: (json['weatherCode'] as num?)?.toInt() ?? 0,
      highC: (json['highC'] as num?)?.toDouble(),
      lowC: (json['lowC'] as num?)?.toDouble(),
      precipitationProbability:
          (json['precipitationProbability'] as num?)?.toInt(),
      windSpeedKmh: (json['windSpeedKmh'] as num?)?.toDouble(),
      fetchedAt: FlexibleDateParser.parse(json['fetchedAt']) ??
          DateTime.now().toUtc(),
      sourceLabel: json['sourceLabel'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherSnapshot &&
          runtimeType == other.runtimeType &&
          place == other.place &&
          temperatureC == other.temperatureC &&
          apparentTemperatureC == other.apparentTemperatureC &&
          weatherCode == other.weatherCode &&
          highC == other.highC &&
          lowC == other.lowC &&
          precipitationProbability == other.precipitationProbability &&
          windSpeedKmh == other.windSpeedKmh &&
          fetchedAt == other.fetchedAt &&
          sourceLabel == other.sourceLabel;

  @override
  int get hashCode => Object.hash(
        place,
        temperatureC,
        apparentTemperatureC,
        weatherCode,
        highC,
        lowC,
        precipitationProbability,
        windSpeedKmh,
        fetchedAt,
        sourceLabel,
      );
}

abstract final class WeatherConditionMapper {
  /// Maps MeteoSwiss daytime (`1..42`) and nighttime (`101..142`) icon codes to WMO codes.
  static int wmoCodeFromMeteoSwissIcon(int icon) {
    final base = icon >= 100 ? icon - 100 : icon;
    switch (base) {
      case 1:
        return 0;
      case 2:
        return 1;
      case 3:
      case 4:
      case 26:
        return 2;
      case 5:
      case 35:
        return 3;
      case 27:
      case 28:
        return 45;
      case 6:
      case 9:
      case 29:
      case 32:
      case 33:
        return 80;
      case 7:
      case 10:
      case 14:
      case 15:
      case 17:
      case 18:
      case 20:
      case 21:
      case 31:
        return 61;
      case 8:
      case 11:
      case 16:
      case 30:
      case 34:
        return 71;
      case 19:
      case 22:
        return 73;
      case 12:
      case 13:
      case 23:
      case 24:
      case 25:
      case 36:
      case 37:
      case 38:
      case 39:
      case 40:
      case 41:
      case 42:
        return 95;
      default:
        return 3;
    }
  }

  static String sfSymbolFor(int code) {
    switch (code) {
      case 0:
        return 'sun.max.fill';
      case 1:
      case 2:
        return 'cloud.sun.fill';
      case 3:
        return 'cloud.fill';
      case 45:
      case 48:
        return 'cloud.fog.fill';
      case 51:
      case 53:
      case 55:
      case 56:
      case 57:
        return 'cloud.drizzle.fill';
      case 61:
      case 63:
      case 65:
      case 66:
      case 67:
      case 80:
      case 81:
      case 82:
        return 'cloud.rain.fill';
      case 71:
      case 73:
      case 75:
      case 77:
      case 85:
      case 86:
        return 'cloud.snow.fill';
      case 95:
      case 96:
      case 99:
        return 'cloud.bolt.rain.fill';
      default:
        return 'cloud.fill';
    }
  }

  static String descriptionFor(int code, AppLanguage language) {
    switch (code) {
      case 0:
        return language == AppLanguage.german ? 'Klar' : 'Clear';
      case 1:
        return language == AppLanguage.german
            ? 'Überwiegend klar'
            : 'Mainly clear';
      case 2:
        return language == AppLanguage.german
            ? 'Teilweise bewölkt'
            : 'Partly cloudy';
      case 3:
        return language == AppLanguage.german ? 'Bewölkt' : 'Overcast';
      case 45:
      case 48:
        return language == AppLanguage.german ? 'Nebel' : 'Fog';
      case 51:
      case 53:
      case 55:
      case 56:
      case 57:
        return language == AppLanguage.german ? 'Nieselregen' : 'Drizzle';
      case 61:
      case 63:
      case 65:
      case 66:
      case 67:
        return language == AppLanguage.german ? 'Regen' : 'Rain';
      case 71:
      case 73:
      case 75:
      case 77:
      case 85:
      case 86:
        return language == AppLanguage.german ? 'Schnee' : 'Snow';
      case 80:
      case 81:
      case 82:
        return language == AppLanguage.german ? 'Regenschauer' : 'Showers';
      case 95:
      case 96:
      case 99:
        return language == AppLanguage.german ? 'Gewitter' : 'Thunderstorm';
      default:
        return language == AppLanguage.german ? 'Wechselhaft' : 'Variable';
    }
  }
}

class WeatherPreferences {
  WeatherPreferences({
    this.homePlace,
    this.workplacePlace,
  });

  SavedWeatherPlace? homePlace;
  SavedWeatherPlace? workplacePlace;

  WeatherPreferences copyWith({
    SavedWeatherPlace? homePlace,
    bool clearHomePlace = false,
    SavedWeatherPlace? workplacePlace,
    bool clearWorkplacePlace = false,
  }) {
    return WeatherPreferences(
      homePlace: clearHomePlace ? null : (homePlace ?? this.homePlace),
      workplacePlace:
          clearWorkplacePlace ? null : (workplacePlace ?? this.workplacePlace),
    );
  }

  Map<String, dynamic> toJson() => {
        if (homePlace != null) 'homePlace': homePlace!.toJson(),
        if (workplacePlace != null) 'workplacePlace': workplacePlace!.toJson(),
      };

  factory WeatherPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return WeatherPreferences();
    return WeatherPreferences(
      homePlace: json['homePlace'] is Map<String, dynamic>
          ? SavedWeatherPlace.fromJson(
              json['homePlace'] as Map<String, dynamic>,
            )
          : null,
      workplacePlace: json['workplacePlace'] is Map<String, dynamic>
          ? SavedWeatherPlace.fromJson(
              json['workplacePlace'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeatherPreferences &&
          runtimeType == other.runtimeType &&
          homePlace == other.homePlace &&
          workplacePlace == other.workplacePlace;

  @override
  int get hashCode => Object.hash(homePlace, workplacePlace);
}

// MARK: - TAM Intranet (Sek II Kanton Zürich)

class TAMSchool {
  const TAMSchool({
    required this.slug,
    required this.name,
    required this.category,
  });

  final String slug;
  final String name;
  final String category;

  String get id => slug;

  Uri? get baseURL => Uri.tryParse('https://intranet.tam.ch/$slug/');

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'category': category,
      };

  factory TAMSchool.fromJson(Map<String, dynamic> json) {
    return TAMSchool(
      slug: json['slug'] as String? ?? 'bmz',
      name: json['name'] as String? ?? '',
      category: json['category'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TAMSchool &&
          runtimeType == other.runtimeType &&
          slug == other.slug &&
          name == other.name &&
          category == other.category;

  @override
  int get hashCode => Object.hash(slug, name, category);
}

abstract final class TAMSchoolCatalog {
  static const List<TAMSchool> berufsfachschulen = [
    TAMSchool(
        slug: 'bmz',
        name: 'Berufsmaturitätsschule Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'tbz',
        name: 'Technische Berufsschule Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bbw', name: 'BBW Winterthur', category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bzu',
        name: 'Bildungszentrum Uster',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bzz',
        name: 'Bildungszentrum Zürichsee',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bsb',
        name: 'Berufsschule Bülach',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bzlt',
        name: 'Bildungszentrum Limmattal',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bfs',
        name: 'Berufsfachschule Winterthur',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bsr', name: 'Berufsschule Rüti', category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'gbw',
        name: 'Gewerbliche Berufsschule Wetzikon',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'abs',
        name: 'Allgemeine Berufsschule Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bbz',
        name: 'Baugewerbliche Berufsschule Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'dhz',
        name: 'Berufsschule für Detailhandel und Pharmazie Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bsmg',
        name: 'Berufsschule Mode und Gestaltung',
        category: 'Berufsfachschulen'),
    TAMSchool(slug: 'ebz', name: 'EB-Zürich', category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'bgz',
        name: 'Schule für Gestaltung Zürich',
        category: 'Berufsfachschulen'),
    TAMSchool(slug: 'lss', name: 'Strickhof', category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'usos',
        name: 'United School of Sports',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'wskvw',
        name: 'Wirtschaftsschule KV Winterthur',
        category: 'Berufsfachschulen'),
    TAMSchool(
        slug: 'zag',
        name: 'Zentrum für Ausbildung im Gesundheitswesen',
        category: 'Berufsfachschulen'),
  ];

  static const List<TAMSchool> mittelschulen = [
    TAMSchool(
        slug: 'kzn',
        name: 'Kantonsschule Zürich Nord',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'ksh', name: 'Kantonsschule Hottingen', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kfr',
        name: 'Kantonsschule Freudenberg',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'ken', name: 'Kantonsschule Enge', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kue',
        name: 'Kantonsschule Uetikon am See',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kbw', name: 'Kantonsschule Büelrain', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kwi', name: 'Kantonsschule Wiedikon', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'krl',
        name: 'Literargymnasium Rämibühl',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'krm',
        name: 'Math.-Naturw. Gymnasium Rämibühl',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'krr',
        name: 'Realgymnasium Rämibühl',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kkn', name: 'Kantonsschule Küsnacht', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'ksl', name: 'Kantonsschule Limmattal', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'krw',
        name: 'Kantonsschule Rychenberg',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kst',
        name: 'Kantonsschule Stadelhofen',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kus', name: 'Kantonsschule Uster', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'klw', name: 'Kantonsschule Im Lee', category: 'Mittelschulen'),
    TAMSchool(
        slug: 'khp',
        name: 'Kantonsschule Hohe Promenade',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kzi',
        name: 'Kantonsschule Zimmerberg',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kzo',
        name: 'Kantonsschule Zürcher Oberland',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kzu',
        name: 'Kantonsschule Zürcher Unterland',
        category: 'Mittelschulen'),
    TAMSchool(
        slug: 'kme',
        name: 'Kantonale Maturitätsschule für Erwachsene',
        category: 'Mittelschulen'),
  ];

  static final List<TAMSchool> allSchools = [
    ...berufsfachschulen,
    ...mittelschulen,
  ];

  static String normalizedSlug(String rawSlug) {
    var cleaned = rawSlug.trim().toLowerCase();
    const httpsPrefix = 'https://intranet.tam.ch/';
    const httpPrefix = 'http://intranet.tam.ch/';
    if (cleaned.startsWith(httpsPrefix)) {
      cleaned = cleaned.substring(httpsPrefix.length);
    } else if (cleaned.startsWith(httpPrefix)) {
      cleaned = cleaned.substring(httpPrefix.length);
    }
    cleaned = cleaned.split('/').firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final safe = cleaned.replaceAll(RegExp(r'[^a-z0-9_-]'), '');
    return safe.isEmpty ? 'bmz' : safe;
  }

  static TAMSchool schoolForSlug(String slug) {
    final normalized = normalizedSlug(slug);
    for (final school in allSchools) {
      if (school.slug.toLowerCase() == normalized) return school;
    }
    return TAMSchool(
      slug: normalized,
      name: 'TAM (${normalized.toUpperCase()})',
      category: 'Custom',
    );
  }
}

class OutlookCalendarChoice {
  OutlookCalendarChoice({
    required this.id,
    required this.name,
    this.colorHex,
    this.isSelected = false,
    this.accountEmail,
  });

  final String id;
  String name;
  String? colorHex;
  bool isSelected;
  String? accountEmail;

  OutlookCalendarChoice copyWith({
    String? id,
    String? name,
    String? colorHex,
    bool clearColorHex = false,
    bool? isSelected,
    String? accountEmail,
    bool clearAccountEmail = false,
  }) {
    return OutlookCalendarChoice(
      id: id ?? this.id,
      name: name ?? this.name,
      colorHex: clearColorHex ? null : (colorHex ?? this.colorHex),
      isSelected: isSelected ?? this.isSelected,
      accountEmail:
          clearAccountEmail ? null : (accountEmail ?? this.accountEmail),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (colorHex != null) 'colorHex': colorHex,
        'isSelected': isSelected,
        if (accountEmail != null) 'accountEmail': accountEmail,
      };

  factory OutlookCalendarChoice.fromJson(Map<String, dynamic> json) {
    return OutlookCalendarChoice(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      colorHex: json['colorHex'] as String?,
      isSelected: json['isSelected'] as bool? ?? false,
      accountEmail: json['accountEmail'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutlookCalendarChoice &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          colorHex == other.colorHex &&
          isSelected == other.isSelected &&
          accountEmail == other.accountEmail;

  @override
  int get hashCode =>
      Object.hash(id, name, colorHex, isSelected, accountEmail);
}

class TAMPreferences {
  TAMPreferences({
    this.schoolSlug = 'bmz',
    this.stundenplanICSURL = '',
    this.isConnected = false,
    this.vocationalSchoolSlug = 'tbz',
    this.vocationalICSURL = '',
    this.vocationalIsConnected = false,
    this.bmsGradePageURL = '',
    this.vocationalGradePageURL = '',
  });

  String schoolSlug;
  String stundenplanICSURL;
  bool isConnected;
  String vocationalSchoolSlug;
  String vocationalICSURL;
  bool vocationalIsConnected;
  String bmsGradePageURL;
  String vocationalGradePageURL;

  TAMPreferences copyWith({
    String? schoolSlug,
    String? stundenplanICSURL,
    bool? isConnected,
    String? vocationalSchoolSlug,
    String? vocationalICSURL,
    bool? vocationalIsConnected,
    String? bmsGradePageURL,
    String? vocationalGradePageURL,
  }) {
    return TAMPreferences(
      schoolSlug: schoolSlug ?? this.schoolSlug,
      stundenplanICSURL: stundenplanICSURL ?? this.stundenplanICSURL,
      isConnected: isConnected ?? this.isConnected,
      vocationalSchoolSlug: vocationalSchoolSlug ?? this.vocationalSchoolSlug,
      vocationalICSURL: vocationalICSURL ?? this.vocationalICSURL,
      vocationalIsConnected:
          vocationalIsConnected ?? this.vocationalIsConnected,
      bmsGradePageURL: bmsGradePageURL ?? this.bmsGradePageURL,
      vocationalGradePageURL:
          vocationalGradePageURL ?? this.vocationalGradePageURL,
    );
  }

  Map<String, dynamic> toJson() => {
        'schoolSlug': schoolSlug,
        'stundenplanICSURL': stundenplanICSURL,
        'isConnected': isConnected,
        'vocationalSchoolSlug': vocationalSchoolSlug,
        'vocationalICSURL': vocationalICSURL,
        'vocationalIsConnected': vocationalIsConnected,
        'bmsGradePageURL': bmsGradePageURL,
        'vocationalGradePageURL': vocationalGradePageURL,
      };

  factory TAMPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return TAMPreferences();
    final rawSlug = (json['schoolSlug'] as String?) ?? 'bmz';
    final rawVocSlug = (json['vocationalSchoolSlug'] as String?) ?? 'tbz';
    return TAMPreferences(
      schoolSlug: rawSlug.trim().isEmpty ? 'bmz' : rawSlug,
      stundenplanICSURL: (json['stundenplanICSURL'] as String?) ?? '',
      isConnected: (json['isConnected'] as bool?) ?? false,
      vocationalSchoolSlug: rawVocSlug.trim().isEmpty ? 'tbz' : rawVocSlug,
      vocationalICSURL: (json['vocationalICSURL'] as String?) ?? '',
      vocationalIsConnected:
          (json['vocationalIsConnected'] as bool?) ?? false,
      bmsGradePageURL: (json['bmsGradePageURL'] as String?) ?? '',
      vocationalGradePageURL:
          (json['vocationalGradePageURL'] as String?) ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TAMPreferences &&
          runtimeType == other.runtimeType &&
          schoolSlug == other.schoolSlug &&
          stundenplanICSURL == other.stundenplanICSURL &&
          isConnected == other.isConnected &&
          vocationalSchoolSlug == other.vocationalSchoolSlug &&
          vocationalICSURL == other.vocationalICSURL &&
          vocationalIsConnected == other.vocationalIsConnected &&
          bmsGradePageURL == other.bmsGradePageURL &&
          vocationalGradePageURL == other.vocationalGradePageURL;

  @override
  int get hashCode => Object.hash(
        schoolSlug,
        stundenplanICSURL,
        isConnected,
        vocationalSchoolSlug,
        vocationalICSURL,
        vocationalIsConnected,
        bmsGradePageURL,
        vocationalGradePageURL,
      );
}

// MARK: - Personal Reminders & Notifications

class PersonalReminder {
  PersonalReminder({
    String? id,
    required this.title,
    this.notes,
    required this.dueDate,
    this.isCompleted = false,
    this.notifyAtDeadline = true,
    this.subject,
  }) : id = id ?? 'reminder-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  String title;
  String? notes;
  DateTime dueDate;
  bool isCompleted;
  bool notifyAtDeadline;
  String? subject;

  PersonalReminder copyWith({
    String? id,
    String? title,
    String? notes,
    bool clearNotes = false,
    DateTime? dueDate,
    bool? isCompleted,
    bool? notifyAtDeadline,
    String? subject,
    bool clearSubject = false,
  }) {
    return PersonalReminder(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: clearNotes ? null : (notes ?? this.notes),
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      notifyAtDeadline: notifyAtDeadline ?? this.notifyAtDeadline,
      subject: clearSubject ? null : (subject ?? this.subject),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (notes != null) 'notes': notes,
        'dueDate': FlexibleDateParser.toIsoString(dueDate),
        'isCompleted': isCompleted,
        'notifyAtDeadline': notifyAtDeadline,
        if (subject != null) 'subject': subject,
      };

  factory PersonalReminder.fromJson(Map<String, dynamic> json) {
    return PersonalReminder(
      id: json['id'] as String?,
      title: json['title'] as String? ?? '',
      notes: json['notes'] as String?,
      dueDate:
          FlexibleDateParser.parse(json['dueDate']) ?? DateTime.now().toUtc(),
      isCompleted: json['isCompleted'] as bool? ?? false,
      notifyAtDeadline: json['notifyAtDeadline'] as bool? ?? true,
      subject: json['subject'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PersonalReminder &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          notes == other.notes &&
          dueDate == other.dueDate &&
          isCompleted == other.isCompleted &&
          notifyAtDeadline == other.notifyAtDeadline &&
          subject == other.subject;

  @override
  int get hashCode => Object.hash(
      id, title, notes, dueDate, isCompleted, notifyAtDeadline, subject);
}

class NotificationPreferences {
  NotificationPreferences({
    this.isEnabled = false,
    this.notifyNewGrades = true,
    this.notifyCancelledSchoolLessons = true,
    this.notifyCancelledTrains = true,
    this.notifyExtranetApprovals = true,
    this.notifyMonthlyTimeSubmission = true,
    this.notifyPersonalReminders = true,
    this.showLockScreenLiveCard = false,
  });

  bool isEnabled;
  bool notifyNewGrades;
  bool notifyCancelledSchoolLessons;
  bool notifyCancelledTrains;
  bool notifyExtranetApprovals;
  bool notifyMonthlyTimeSubmission;
  bool notifyPersonalReminders;
  bool showLockScreenLiveCard;

  NotificationPreferences copyWith({
    bool? isEnabled,
    bool? notifyNewGrades,
    bool? notifyCancelledSchoolLessons,
    bool? notifyCancelledTrains,
    bool? notifyExtranetApprovals,
    bool? notifyMonthlyTimeSubmission,
    bool? notifyPersonalReminders,
    bool? showLockScreenLiveCard,
  }) {
    return NotificationPreferences(
      isEnabled: isEnabled ?? this.isEnabled,
      notifyNewGrades: notifyNewGrades ?? this.notifyNewGrades,
      notifyCancelledSchoolLessons:
          notifyCancelledSchoolLessons ?? this.notifyCancelledSchoolLessons,
      notifyCancelledTrains:
          notifyCancelledTrains ?? this.notifyCancelledTrains,
      notifyExtranetApprovals:
          notifyExtranetApprovals ?? this.notifyExtranetApprovals,
      notifyMonthlyTimeSubmission:
          notifyMonthlyTimeSubmission ?? this.notifyMonthlyTimeSubmission,
      notifyPersonalReminders:
          notifyPersonalReminders ?? this.notifyPersonalReminders,
      showLockScreenLiveCard:
          showLockScreenLiveCard ?? this.showLockScreenLiveCard,
    );
  }

  Map<String, dynamic> toJson() => {
        'isEnabled': isEnabled,
        'notifyNewGrades': notifyNewGrades,
        'notifyCancelledSchoolLessons': notifyCancelledSchoolLessons,
        'notifyCancelledTrains': notifyCancelledTrains,
        'notifyExtranetApprovals': notifyExtranetApprovals,
        'notifyMonthlyTimeSubmission': notifyMonthlyTimeSubmission,
        'notifyPersonalReminders': notifyPersonalReminders,
        'showLockScreenLiveCard': showLockScreenLiveCard,
      };

  factory NotificationPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return NotificationPreferences();
    return NotificationPreferences(
      isEnabled: json['isEnabled'] as bool? ?? false,
      notifyNewGrades: json['notifyNewGrades'] as bool? ?? true,
      notifyCancelledSchoolLessons:
          json['notifyCancelledSchoolLessons'] as bool? ?? true,
      notifyCancelledTrains: json['notifyCancelledTrains'] as bool? ?? true,
      notifyExtranetApprovals:
          json['notifyExtranetApprovals'] as bool? ?? true,
      notifyMonthlyTimeSubmission:
          json['notifyMonthlyTimeSubmission'] as bool? ?? true,
      notifyPersonalReminders:
          json['notifyPersonalReminders'] as bool? ?? true,
      showLockScreenLiveCard: json['showLockScreenLiveCard'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPreferences &&
          runtimeType == other.runtimeType &&
          isEnabled == other.isEnabled &&
          notifyNewGrades == other.notifyNewGrades &&
          notifyCancelledSchoolLessons == other.notifyCancelledSchoolLessons &&
          notifyCancelledTrains == other.notifyCancelledTrains &&
          notifyExtranetApprovals == other.notifyExtranetApprovals &&
          notifyMonthlyTimeSubmission == other.notifyMonthlyTimeSubmission &&
          notifyPersonalReminders == other.notifyPersonalReminders &&
          showLockScreenLiveCard == other.showLockScreenLiveCard;

  @override
  int get hashCode => Object.hash(
        isEnabled,
        notifyNewGrades,
        notifyCancelledSchoolLessons,
        notifyCancelledTrains,
        notifyExtranetApprovals,
        notifyMonthlyTimeSubmission,
        notifyPersonalReminders,
        showLockScreenLiveCard,
      );
}

// MARK: - Manual Grades

class ManualGradeEntry {
  ManualGradeEntry({
    String? id,
    required this.school,
    required this.subject,
    this.title = '',
    required this.grade,
    this.weightDisplay = '1',
    DateTime? date,
  })  : id = id ?? 'manual-entry-${++_idCounter}',
        date = (date ?? DateTime.now()).toUtc();

  static int _idCounter = 0;

  final String id;
  SchoolGradeCategory school;
  String subject;
  String title;
  double grade;
  String weightDisplay;
  DateTime date;

  ExtranetGrade toExtranetGrade() {
    final trimmedWeight = weightDisplay.trim();
    final effectiveWeightDisplay = trimmedWeight.isEmpty ? '1' : trimmedWeight;
    return ExtranetGrade(
      id: 'manual-$id',
      personID: 'local',
      moduleID: subject,
      gradeBookID: 'manual-${school.rawValue}',
      grade: grade,
      weight: GradeWeight.parse(effectiveWeightDisplay),
      weightDisplay: effectiveWeightDisplay,
      comment: title,
      createdAt: date,
      moduleName: subject,
      institutionName: school.institutionTag,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'school': school.toJson(),
        'subject': subject,
        'title': title,
        'grade': grade,
        'weightDisplay': weightDisplay,
        'date': FlexibleDateParser.toIsoString(date),
      };

  factory ManualGradeEntry.fromJson(Map<String, dynamic> json) {
    return ManualGradeEntry(
      id: json['id'] as String?,
      school: SchoolGradeCategory.fromJson(json['school']),
      subject: json['subject'] as String? ?? '',
      title: json['title'] as String? ?? '',
      grade: (json['grade'] as num?)?.toDouble() ?? 4.0,
      weightDisplay: json['weightDisplay'] as String? ?? '1',
      date: FlexibleDateParser.parse(json['date']) ?? DateTime.now().toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ManualGradeEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          school == other.school &&
          subject == other.subject &&
          title == other.title &&
          grade == other.grade &&
          weightDisplay == other.weightDisplay &&
          date == other.date;

  @override
  int get hashCode =>
      Object.hash(id, school, subject, title, grade, weightDisplay, date);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _nullableListEquals<T>(List<T>? a, List<T>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return a == null && b == null;
  return _listEquals(a, b);
}
