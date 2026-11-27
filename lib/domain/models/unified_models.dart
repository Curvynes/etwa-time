import '../../core/app_strings.dart';
import '../../core/flexible_parsing.dart';
import '../../core/zurich_time.dart';
import 'commute_weather_models.dart';
import 'extranet_models.dart';
import 'sync_metadata.dart';

export '../logic/grade_calculations.dart'
    show GradeWeightingSummary, SubjectAverageSummary, SubjectGradeSummary;

// MARK: - Calendar Domain

enum CalendarEventCategory {
  lesson('lesson', 'Lesson'),
  schoolDay('schoolDay', 'School Day'),
  deadline('deadline', 'Deadline'),
  exam('exam', 'Exam'),
  event('event', 'Event');

  const CalendarEventCategory(this.rawValue, this.displayLabel);

  final String rawValue;
  final String displayLabel;

  String toJson() => rawValue;

  static CalendarEventCategory fromJson(dynamic value) {
    if (value is String) {
      for (final cat in CalendarEventCategory.values) {
        if (cat.rawValue == value) return cat;
      }
    }
    return CalendarEventCategory.event;
  }
}

class UnifiedCalendarEvent {
  const UnifiedCalendarEvent({
    required this.id,
    required this.title,
    this.subtitle,
    this.location,
    required this.startDate,
    required this.endDate,
    required this.isAllDay,
    required this.source,
    required this.category,
    this.courseID,
    this.url,
    this.isCancelled = false,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? location;
  final DateTime startDate;
  final DateTime endDate;
  final bool isAllDay;
  final DataSourceKind source;
  final CalendarEventCategory category;
  final int? courseID;
  final String? url;
  final bool isCancelled;

  UnifiedCalendarEvent copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? location,
    DateTime? startDate,
    DateTime? endDate,
    bool? isAllDay,
    DataSourceKind? source,
    CalendarEventCategory? category,
    int? courseID,
    String? url,
    bool? isCancelled,
  }) {
    return UnifiedCalendarEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      location: location ?? this.location,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isAllDay: isAllDay ?? this.isAllDay,
      source: source ?? this.source,
      category: category ?? this.category,
      courseID: courseID ?? this.courseID,
      url: url ?? this.url,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        if (location != null) 'location': location,
        'startDate': FlexibleDateParser.toIsoString(startDate),
        'endDate': FlexibleDateParser.toIsoString(endDate),
        'isAllDay': isAllDay,
        'source': source.toJson(),
        'category': category.toJson(),
        if (courseID != null) 'courseID': courseID,
        if (url != null) 'url': url,
        'isCancelled': isCancelled,
      };

  factory UnifiedCalendarEvent.fromJson(Map<String, dynamic> json) {
    final start = FlexibleDateParser.parse(json['startDate']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final end = FlexibleDateParser.parse(json['endDate']) ?? start;
    return UnifiedCalendarEvent(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      location: json['location'] as String?,
      startDate: start,
      endDate: end,
      isAllDay: json['isAllDay'] as bool? ?? false,
      source: DataSourceKind.fromJson(json['source']),
      category: CalendarEventCategory.fromJson(json['category']),
      courseID: (json['courseID'] as num?)?.toInt(),
      url: json['url'] as String?,
      isCancelled: json['isCancelled'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UnifiedCalendarEvent &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          subtitle == other.subtitle &&
          location == other.location &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          isAllDay == other.isAllDay &&
          source == other.source &&
          category == other.category &&
          courseID == other.courseID &&
          url == other.url &&
          isCancelled == other.isCancelled;

  @override
  int get hashCode => Object.hash(id, title, subtitle, location, startDate,
      endDate, isAllDay, source, category, courseID, url, isCancelled);
}

// MARK: - Working Hours Summary

class WorkingHoursSummary {
  const WorkingHoursSummary({
    required this.todayMinutes,
    required this.hasOpenIntervalToday,
    required this.weekMinutes,
    required this.monthMinutes,
    this.activeCalculationBase,
    this.latestCompletion,
    this.currentMonthFlextimeSeconds,
  });

  /// Standard BBCAG 41h/week apprentice target (`8h 12m` = 492 minutes/day).
  static const int defaultDailyTargetMinutes = 492;
  static const int defaultWeeklyTargetMinutes = 2460;

  final int todayMinutes;
  final bool hasOpenIntervalToday;
  final int weekMinutes;
  final int monthMinutes;
  final CalculationBase? activeCalculationBase;
  final MonthlyCompletion? latestCompletion;
  final double? currentMonthFlextimeSeconds;

  int? get dailyTargetMinutes => activeCalculationBase?.dailyTargetMinutes;

  int? get weeklyTargetMinutes => activeCalculationBase?.weeklyTargetMinutes;

  int get effectiveDailyTargetMinutes =>
      activeCalculationBase?.dailyTargetMinutes ?? defaultDailyTargetMinutes;

  int get effectiveWeeklyTargetMinutes =>
      activeCalculationBase?.weeklyTargetMinutes ?? defaultWeeklyTargetMinutes;

  /// Flextime balance in seconds from current-month calculation or latest monthly completion's `worktime` account.
  double? get flextimeSeconds =>
      currentMonthFlextimeSeconds ??
      latestCompletion?.workTimeAccount?.computedSeconds;

  /// Remaining vacation balance in seconds from the latest monthly completion's `vacation` account.
  double? get vacationSeconds =>
      latestCompletion?.vacationAccount?.computedSeconds;

  /// Compensation days balance in seconds from the latest monthly completion's `compensation` account.
  double? get compensationSeconds =>
      latestCompletion?.compensationAccount?.computedSeconds;

  static String formatMinutes(int minutes) {
    final sign = minutes < 0 ? '-' : '';
    final absMins = minutes.abs();
    final hours = absMins ~/ 60;
    final mins = absMins % 60;
    return '$sign${hours}h ${mins.toString().padLeft(2, '0')}m';
  }

  static String formatSeconds(double seconds, {bool showPlusSign = true}) {
    if (!seconds.isFinite) return '0h 00m';
    const maxSafe = 1073741823.0;
    final clamped = seconds.roundToDouble().clamp(-maxSafe, maxSafe);
    final roundedSeconds = clamped.toInt();
    final String sign;
    if (roundedSeconds < 0) {
      sign = '-';
    } else if (showPlusSign && roundedSeconds > 0) {
      sign = '+';
    } else {
      sign = '';
    }
    final absMinutes = roundedSeconds.abs() ~/ 60;
    final hours = absMinutes ~/ 60;
    final mins = absMinutes % 60;
    return '$sign${hours}h ${mins.toString().padLeft(2, '0')}m';
  }

  static String formatDays(
    double seconds, {
    AppLanguage language = AppLanguage.english,
  }) {
    final singular = language == AppLanguage.german ? 'Tag' : 'day';
    final plural = language == AppLanguage.german ? 'Tage' : 'days';
    if (!seconds.isFinite) return '0 $plural';
    final days = seconds / 86400.0;
    const maxSafe = 1073741823.0;
    if ((days - days.roundToDouble()).abs() < 0.05 && days.abs() < maxSafe) {
      final rounded = days.round();
      return '$rounded ${rounded.abs() == 1 ? singular : plural}';
    }
    return '${days.toStringAsFixed(1)} $plural';
  }

  Map<String, dynamic> toJson() => {
        'todayMinutes': todayMinutes,
        'hasOpenIntervalToday': hasOpenIntervalToday,
        'weekMinutes': weekMinutes,
        'monthMinutes': monthMinutes,
        if (activeCalculationBase != null)
          'activeCalculationBase': activeCalculationBase!.toJson(),
        if (latestCompletion != null)
          'latestCompletion': latestCompletion!.toJson(),
        if (currentMonthFlextimeSeconds != null)
          'currentMonthFlextimeSeconds': currentMonthFlextimeSeconds,
      };

  factory WorkingHoursSummary.fromJson(Map<String, dynamic> json) {
    return WorkingHoursSummary(
      todayMinutes: (json['todayMinutes'] as num?)?.toInt() ?? 0,
      hasOpenIntervalToday: json['hasOpenIntervalToday'] as bool? ?? false,
      weekMinutes: (json['weekMinutes'] as num?)?.toInt() ?? 0,
      monthMinutes: (json['monthMinutes'] as num?)?.toInt() ?? 0,
      activeCalculationBase:
          json['activeCalculationBase'] is Map<String, dynamic>
              ? CalculationBase.fromJson(
                  json['activeCalculationBase'] as Map<String, dynamic>,
                )
              : null,
      latestCompletion: json['latestCompletion'] is Map<String, dynamic>
          ? MonthlyCompletion.fromJson(
              json['latestCompletion'] as Map<String, dynamic>,
            )
          : null,
      currentMonthFlextimeSeconds:
          (json['currentMonthFlextimeSeconds'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkingHoursSummary &&
          runtimeType == other.runtimeType &&
          todayMinutes == other.todayMinutes &&
          hasOpenIntervalToday == other.hasOpenIntervalToday &&
          weekMinutes == other.weekMinutes &&
          monthMinutes == other.monthMinutes &&
          activeCalculationBase == other.activeCalculationBase &&
          latestCompletion == other.latestCompletion &&
          currentMonthFlextimeSeconds == other.currentMonthFlextimeSeconds;

  @override
  int get hashCode => Object.hash(
        todayMinutes,
        hasOpenIntervalToday,
        weekMinutes,
        monthMinutes,
        activeCalculationBase,
        latestCompletion,
        currentMonthFlextimeSeconds,
      );
}

// MARK: - Display Preferences

enum AppearancePreference {
  system('system'),
  light('light'),
  dark('dark');

  const AppearancePreference(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  String displayLabel([AppLanguage language = AppLanguage.english]) {
    switch (this) {
      case AppearancePreference.system:
        return 'System';
      case AppearancePreference.light:
        return language == AppLanguage.german ? 'Hell' : 'Light';
      case AppearancePreference.dark:
        return language == AppLanguage.german ? 'Dunkel' : 'Dark';
    }
  }

  String toJson() => rawValue;

  static AppearancePreference fromJson(dynamic value) {
    if (value is String) {
      for (final pref in AppearancePreference.values) {
        if (pref.rawValue == value) return pref;
      }
    }
    return AppearancePreference.system;
  }
}

enum AppSurfaceStyle {
  material('material'),
  liquidGlass('liquidGlass');

  const AppSurfaceStyle(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  String displayLabel([AppLanguage language = AppLanguage.english]) {
    switch (this) {
      case AppSurfaceStyle.material:
        return 'Material Design';
      case AppSurfaceStyle.liquidGlass:
        return 'Liquid Glass';
    }
  }

  String toJson() => rawValue;

  static AppSurfaceStyle fromJson(dynamic value) {
    if (value is String) {
      for (final style in AppSurfaceStyle.values) {
        if (style.rawValue == value) return style;
      }
    }
    return AppSurfaceStyle.material;
  }
}

enum CalendarViewMode {
  agenda('agenda'),
  week('week'),
  month('month');

  const CalendarViewMode(this.rawValue);

  final String rawValue;

  String get id => rawValue;

  String displayLabel([AppLanguage language = AppLanguage.english]) {
    switch (this) {
      case CalendarViewMode.agenda:
        return 'Agenda';
      case CalendarViewMode.week:
        return language == AppLanguage.german ? 'Woche' : 'Week';
      case CalendarViewMode.month:
        return language == AppLanguage.german ? 'Monat' : 'Month';
    }
  }

  String toJson() => rawValue;

  static CalendarViewMode fromJson(dynamic value) {
    if (value is String) {
      for (final mode in CalendarViewMode.values) {
        if (mode.rawValue == value) return mode;
      }
    }
    return CalendarViewMode.agenda;
  }
}

/// School-year quarter interval helper.
class SchoolQuarterInterval {
  const SchoolQuarterInterval({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime date) =>
      !date.isBefore(start) && date.isBefore(end);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SchoolQuarterInterval &&
          runtimeType == other.runtimeType &&
          start == other.start &&
          end == other.end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// School-year boundaries, independently editable from calendar-year quarters.
abstract final class SchoolQuarterCalendar {
  // Calendar quarters until the student supplies class-specific quarter dates.
  static List<DateTime> get defaultStarts {
    final year = ZurichTime.toZurich(DateTime.now()).year;
    final starts = <DateTime>[];
    for (var y = year - 1; y <= year + 2; y++) {
      for (final m in const [1, 4, 7, 10]) {
        starts.add(ZurichTime.wallClockToUtc(y, m, 1));
      }
    }
    return starts;
  }

  static SchoolQuarterInterval? interval({
    required DateTime containing,
    required List<DateTime> starts,
  }) {
    final dates = starts.map((d) => d.toUtc()).toSet().toList()..sort();
    for (var i = 0; i + 1 < dates.length; i++) {
      final start = dates[i];
      final end = dates[i + 1];
      if (!containing.isBefore(start) && containing.isBefore(end)) {
        return SchoolQuarterInterval(start: start, end: end);
      }
    }
    return null;
  }
}

class DisplayPreferences {
  DisplayPreferences({
    this.language = AppLanguage.german,
    this.appearance = AppearancePreference.system,
    this.surfaceStyle = AppSurfaceStyle.material,
    this.defaultCalendarMode = CalendarViewMode.agenda,
    this.icsTimetableURL = '',
    this.showExtranetSchoolDays = true,
    this.bmsRoundToHalfGrade = true,
    List<String>? bmsIncludedSubjects,
    List<String>? bmsExcludedSubjects,
    Map<String, String>? customWeightsByGradeID,
    List<DashboardWidgetConfig>? dashboardWidgets,
    List<String>? selectedDeviceCalendarIDs,
    this.hasConfiguredDeviceCalendars = false,
    List<CalendarFeedConfig>? outlookCalendarFeeds,
    CommutePreferences? commute,
    WeatherPreferences? weather,
    List<ManualExamEntry>? manualExams,
    this.hasCompletedOnboarding = false,
    TAMPreferences? tam,
    List<int>? schoolWeekdays,
    this.smartWeekdayCalendarSplit = true,
    List<DateTime>? timetableQuarterStarts,
    List<String>? berufsschuleIncludedSubjects,
    List<String>? berufsschuleExcludedSubjects,
    List<String>? bbcIncludedSubjects,
    List<String>? bbcExcludedSubjects,
    this.showBMSTab = true,
    List<ManualGradeEntry>? manualGrades,
    List<PersonalReminder>? reminders,
    NotificationPreferences? notifications,
    this.userDisplayName = '',
    this.useTamGradesForBms = false,
    this.useTamGradesForBerufsschule = false,
    this.enableTamToExtranetAutoTransfer = false,
    int tamBackgroundSyncIntervalMinutes = 30,
    this.isOutlookConnected = false,
    this.outlookAccountEmail = '',
    List<OutlookCalendarChoice>? outlookCalendars,
  })  : bmsIncludedSubjects = bmsIncludedSubjects ?? [],
        bmsExcludedSubjects = bmsExcludedSubjects ?? [],
        customWeightsByGradeID = customWeightsByGradeID ?? {},
        dashboardWidgets = _mergedWidgets(
          dashboardWidgets ??
              DashboardWidgetKind.defaultOrder
                  .map((k) => DashboardWidgetConfig(kind: k, isEnabled: true))
                  .toList(),
        ),
        selectedDeviceCalendarIDs = selectedDeviceCalendarIDs ?? [],
        outlookCalendarFeeds = outlookCalendarFeeds ?? [],
        commute = commute ?? CommutePreferences(),
        weather = weather ?? WeatherPreferences(),
        manualExams = manualExams ?? [],
        tam = tam ?? TAMPreferences(),
        schoolWeekdays =
            (schoolWeekdays == null || schoolWeekdays.isEmpty)
                ? [2, 3]
                : schoolWeekdays,
        timetableQuarterStarts =
            timetableQuarterStarts ?? SchoolQuarterCalendar.defaultStarts,
        berufsschuleIncludedSubjects = berufsschuleIncludedSubjects ?? [],
        berufsschuleExcludedSubjects = berufsschuleExcludedSubjects ?? [],
        bbcIncludedSubjects = bbcIncludedSubjects ?? [],
        bbcExcludedSubjects = bbcExcludedSubjects ?? [],
        manualGrades = manualGrades ?? [],
        reminders = reminders ?? [],
        notifications = notifications ?? NotificationPreferences(),
        tamBackgroundSyncIntervalMinutes =
            normalizeTamSyncInterval(tamBackgroundSyncIntervalMinutes),
        outlookCalendars = outlookCalendars ?? [];

  static const List<int> supportedSyncIntervals = [1, 5, 10, 30, 60];

  static int normalizeTamSyncInterval(int? minutes) =>
      supportedSyncIntervals.contains(minutes) ? minutes! : 30;

  AppLanguage language;
  AppearancePreference appearance;
  AppSurfaceStyle surfaceStyle;
  CalendarViewMode defaultCalendarMode;
  String icsTimetableURL;
  bool showExtranetSchoolDays;
  bool bmsRoundToHalfGrade;
  List<String> bmsIncludedSubjects;
  List<String> bmsExcludedSubjects;
  Map<String, String> customWeightsByGradeID;
  List<DashboardWidgetConfig> dashboardWidgets;
  List<String> selectedDeviceCalendarIDs;
  bool hasConfiguredDeviceCalendars;
  List<CalendarFeedConfig> outlookCalendarFeeds;
  CommutePreferences commute;
  WeatherPreferences weather;
  List<ManualExamEntry> manualExams;
  bool hasCompletedOnboarding;
  TAMPreferences tam;
  List<int> schoolWeekdays;
  bool smartWeekdayCalendarSplit;
  List<DateTime> timetableQuarterStarts;
  List<String> berufsschuleIncludedSubjects;
  List<String> berufsschuleExcludedSubjects;
  List<String> bbcIncludedSubjects;
  List<String> bbcExcludedSubjects;
  bool showBMSTab;
  List<ManualGradeEntry> manualGrades;
  List<PersonalReminder> reminders;
  NotificationPreferences notifications;
  String userDisplayName;
  bool useTamGradesForBms;
  bool useTamGradesForBerufsschule;
  bool enableTamToExtranetAutoTransfer;
  int tamBackgroundSyncIntervalMinutes;
  bool isOutlookConnected;
  String outlookAccountEmail;
  List<OutlookCalendarChoice> outlookCalendars;

  static List<DashboardWidgetConfig> _mergedWidgets(
    List<DashboardWidgetConfig> existing,
  ) {
    final seen = <DashboardWidgetKind>{};
    final result = <DashboardWidgetConfig>[];
    for (final item in existing) {
      if (seen.add(item.kind)) {
        result.add(item);
      }
    }
    for (final kind in DashboardWidgetKind.defaultOrder) {
      if (!seen.contains(kind)) {
        result.add(DashboardWidgetConfig(kind: kind, isEnabled: true));
      }
    }
    return result;
  }

  DisplayPreferences copyWith({
    AppLanguage? language,
    AppearancePreference? appearance,
    AppSurfaceStyle? surfaceStyle,
    CalendarViewMode? defaultCalendarMode,
    String? icsTimetableURL,
    bool? showExtranetSchoolDays,
    bool? bmsRoundToHalfGrade,
    List<String>? bmsIncludedSubjects,
    List<String>? bmsExcludedSubjects,
    Map<String, String>? customWeightsByGradeID,
    List<DashboardWidgetConfig>? dashboardWidgets,
    List<String>? selectedDeviceCalendarIDs,
    bool? hasConfiguredDeviceCalendars,
    List<CalendarFeedConfig>? outlookCalendarFeeds,
    CommutePreferences? commute,
    WeatherPreferences? weather,
    List<ManualExamEntry>? manualExams,
    bool? hasCompletedOnboarding,
    TAMPreferences? tam,
    List<int>? schoolWeekdays,
    bool? smartWeekdayCalendarSplit,
    List<DateTime>? timetableQuarterStarts,
    List<String>? berufsschuleIncludedSubjects,
    List<String>? berufsschuleExcludedSubjects,
    List<String>? bbcIncludedSubjects,
    List<String>? bbcExcludedSubjects,
    bool? showBMSTab,
    List<ManualGradeEntry>? manualGrades,
    List<PersonalReminder>? reminders,
    NotificationPreferences? notifications,
    String? userDisplayName,
    bool? useTamGradesForBms,
    bool? useTamGradesForBerufsschule,
    bool? enableTamToExtranetAutoTransfer,
    int? tamBackgroundSyncIntervalMinutes,
    bool? isOutlookConnected,
    String? outlookAccountEmail,
    List<OutlookCalendarChoice>? outlookCalendars,
  }) {
    return DisplayPreferences(
      language: language ?? this.language,
      appearance: appearance ?? this.appearance,
      surfaceStyle: surfaceStyle ?? this.surfaceStyle,
      defaultCalendarMode: defaultCalendarMode ?? this.defaultCalendarMode,
      icsTimetableURL: icsTimetableURL ?? this.icsTimetableURL,
      showExtranetSchoolDays:
          showExtranetSchoolDays ?? this.showExtranetSchoolDays,
      bmsRoundToHalfGrade: bmsRoundToHalfGrade ?? this.bmsRoundToHalfGrade,
      bmsIncludedSubjects:
          bmsIncludedSubjects ?? List<String>.from(this.bmsIncludedSubjects),
      bmsExcludedSubjects:
          bmsExcludedSubjects ?? List<String>.from(this.bmsExcludedSubjects),
      customWeightsByGradeID: customWeightsByGradeID ??
          Map<String, String>.from(this.customWeightsByGradeID),
      dashboardWidgets: dashboardWidgets ??
          this.dashboardWidgets.map((w) => w.copyWith()).toList(),
      selectedDeviceCalendarIDs: selectedDeviceCalendarIDs ??
          List<String>.from(this.selectedDeviceCalendarIDs),
      hasConfiguredDeviceCalendars:
          hasConfiguredDeviceCalendars ?? this.hasConfiguredDeviceCalendars,
      outlookCalendarFeeds:
          outlookCalendarFeeds ?? List<CalendarFeedConfig>.from(this.outlookCalendarFeeds),
      commute: commute ?? this.commute.copyWith(),
      weather: weather ?? this.weather.copyWith(),
      manualExams: manualExams ?? List<ManualExamEntry>.from(this.manualExams),
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      tam: tam ?? this.tam.copyWith(),
      schoolWeekdays:
          schoolWeekdays ?? List<int>.from(this.schoolWeekdays),
      smartWeekdayCalendarSplit:
          smartWeekdayCalendarSplit ?? this.smartWeekdayCalendarSplit,
      timetableQuarterStarts: timetableQuarterStarts ??
          List<DateTime>.from(this.timetableQuarterStarts),
      berufsschuleIncludedSubjects: berufsschuleIncludedSubjects ??
          List<String>.from(this.berufsschuleIncludedSubjects),
      berufsschuleExcludedSubjects: berufsschuleExcludedSubjects ??
          List<String>.from(this.berufsschuleExcludedSubjects),
      bbcIncludedSubjects:
          bbcIncludedSubjects ?? List<String>.from(this.bbcIncludedSubjects),
      bbcExcludedSubjects:
          bbcExcludedSubjects ?? List<String>.from(this.bbcExcludedSubjects),
      showBMSTab: showBMSTab ?? this.showBMSTab,
      manualGrades: manualGrades ?? List<ManualGradeEntry>.from(this.manualGrades),
      reminders: reminders ?? List<PersonalReminder>.from(this.reminders),
      notifications: notifications ?? this.notifications.copyWith(),
      userDisplayName: userDisplayName ?? this.userDisplayName,
      useTamGradesForBms: useTamGradesForBms ?? this.useTamGradesForBms,
      useTamGradesForBerufsschule:
          useTamGradesForBerufsschule ?? this.useTamGradesForBerufsschule,
      enableTamToExtranetAutoTransfer: enableTamToExtranetAutoTransfer ??
          this.enableTamToExtranetAutoTransfer,
      tamBackgroundSyncIntervalMinutes: normalizeTamSyncInterval(
        tamBackgroundSyncIntervalMinutes ??
            this.tamBackgroundSyncIntervalMinutes,
      ),
      isOutlookConnected: isOutlookConnected ?? this.isOutlookConnected,
      outlookAccountEmail: outlookAccountEmail ?? this.outlookAccountEmail,
      outlookCalendars: outlookCalendars ??
          this.outlookCalendars.map((c) => c.copyWith()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'language': language.toJson(),
        'appearance': appearance.toJson(),
        'surfaceStyle': surfaceStyle.toJson(),
        'defaultCalendarMode': defaultCalendarMode.toJson(),
        'icsTimetableURL': icsTimetableURL,
        'showExtranetSchoolDays': showExtranetSchoolDays,
        'bmsRoundToHalfGrade': bmsRoundToHalfGrade,
        'bmsIncludedSubjects': bmsIncludedSubjects,
        'bmsExcludedSubjects': bmsExcludedSubjects,
        'customWeightsByGradeID': customWeightsByGradeID,
        'dashboardWidgets': dashboardWidgets.map((w) => w.toJson()).toList(),
        'selectedDeviceCalendarIDs': selectedDeviceCalendarIDs,
        'hasConfiguredDeviceCalendars': hasConfiguredDeviceCalendars,
        'outlookCalendarFeeds':
            outlookCalendarFeeds.map((f) => f.toJson()).toList(),
        'commute': commute.toJson(),
        'weather': weather.toJson(),
        'manualExams': manualExams.map((e) => e.toJson()).toList(),
        'hasCompletedOnboarding': hasCompletedOnboarding,
        'tam': tam.toJson(),
        'schoolWeekdays': schoolWeekdays,
        'smartWeekdayCalendarSplit': smartWeekdayCalendarSplit,
        'timetableQuarterStarts': timetableQuarterStarts
            .map((d) => FlexibleDateParser.toIsoString(d))
            .whereType<String>()
            .toList(),
        'berufsschuleIncludedSubjects': berufsschuleIncludedSubjects,
        'berufsschuleExcludedSubjects': berufsschuleExcludedSubjects,
        'bbcIncludedSubjects': bbcIncludedSubjects,
        'bbcExcludedSubjects': bbcExcludedSubjects,
        'showBMSTab': showBMSTab,
        'manualGrades': manualGrades.map((g) => g.toJson()).toList(),
        'reminders': reminders.map((r) => r.toJson()).toList(),
        'notifications': notifications.toJson(),
        'userDisplayName': userDisplayName,
        'useTamGradesForBms': useTamGradesForBms,
        'useTamGradesForBerufsschule': useTamGradesForBerufsschule,
        'enableTamToExtranetAutoTransfer': enableTamToExtranetAutoTransfer,
        'tamBackgroundSyncIntervalMinutes':
            normalizeTamSyncInterval(tamBackgroundSyncIntervalMinutes),
        'isOutlookConnected': isOutlookConnected,
        'outlookAccountEmail': outlookAccountEmail,
        'outlookCalendars': outlookCalendars.map((c) => c.toJson()).toList(),
      };

  factory DisplayPreferences.fromJson(Map<String, dynamic>? json) {
    if (json == null) return DisplayPreferences();

    List<String> stringList(String key) =>
        (json[key] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList();

    final rawWidgets = (json['dashboardWidgets'] as List<dynamic>?)
        ?.whereType<Map<String, dynamic>>()
        .map(DashboardWidgetConfig.fromJson)
        .whereType<DashboardWidgetConfig>()
        .toList();

    final rawWeights =
        json['customWeightsByGradeID'] as Map<String, dynamic>? ?? const {};
    final customWeights = <String, String>{};
    rawWeights.forEach((k, v) {
      if (v is String) customWeights[k] = v;
    });

    final decodedWeekdays = (json['schoolWeekdays'] as List<dynamic>?)
        ?.whereType<num>()
        .map((e) => e.toInt())
        .toList();

    final decodedQuarters = (json['timetableQuarterStarts'] as List<dynamic>?)
        ?.map(FlexibleDateParser.parse)
        .whereType<DateTime>()
        .toList();

    return DisplayPreferences(
      language: AppLanguage.fromJson(json['language']),
      appearance: AppearancePreference.fromJson(json['appearance']),
      surfaceStyle: AppSurfaceStyle.fromJson(json['surfaceStyle']),
      defaultCalendarMode:
          CalendarViewMode.fromJson(json['defaultCalendarMode']),
      icsTimetableURL: json['icsTimetableURL'] as String? ?? '',
      showExtranetSchoolDays:
          json['showExtranetSchoolDays'] as bool? ?? true,
      bmsRoundToHalfGrade: json['bmsRoundToHalfGrade'] as bool? ?? true,
      bmsIncludedSubjects: stringList('bmsIncludedSubjects'),
      bmsExcludedSubjects: stringList('bmsExcludedSubjects'),
      customWeightsByGradeID: customWeights,
      dashboardWidgets: rawWidgets,
      selectedDeviceCalendarIDs: stringList('selectedDeviceCalendarIDs'),
      hasConfiguredDeviceCalendars:
          json['hasConfiguredDeviceCalendars'] as bool? ?? false,
      outlookCalendarFeeds:
          (json['outlookCalendarFeeds'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(CalendarFeedConfig.fromJson)
              .toList(),
      commute: CommutePreferences.fromJson(
        json['commute'] as Map<String, dynamic>?,
      ),
      weather: WeatherPreferences.fromJson(
        json['weather'] as Map<String, dynamic>?,
      ),
      manualExams: (json['manualExams'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ManualExamEntry.fromJson)
          .toList(),
      hasCompletedOnboarding:
          json['hasCompletedOnboarding'] as bool? ?? false,
      tam: TAMPreferences.fromJson(json['tam'] as Map<String, dynamic>?),
      schoolWeekdays: decodedWeekdays,
      smartWeekdayCalendarSplit:
          json['smartWeekdayCalendarSplit'] as bool? ?? true,
      timetableQuarterStarts: decodedQuarters,
      berufsschuleIncludedSubjects: stringList('berufsschuleIncludedSubjects'),
      berufsschuleExcludedSubjects: stringList('berufsschuleExcludedSubjects'),
      bbcIncludedSubjects: stringList('bbcIncludedSubjects'),
      bbcExcludedSubjects: stringList('bbcExcludedSubjects'),
      showBMSTab: json['showBMSTab'] as bool? ?? true,
      manualGrades: (json['manualGrades'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ManualGradeEntry.fromJson)
          .toList(),
      reminders: (json['reminders'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PersonalReminder.fromJson)
          .toList(),
      notifications: NotificationPreferences.fromJson(
        json['notifications'] as Map<String, dynamic>?,
      ),
      userDisplayName: json['userDisplayName'] as String? ?? '',
      useTamGradesForBms: json['useTamGradesForBms'] as bool? ?? false,
      useTamGradesForBerufsschule:
          json['useTamGradesForBerufsschule'] as bool? ?? false,
      enableTamToExtranetAutoTransfer:
          json['enableTamToExtranetAutoTransfer'] as bool? ?? false,
      tamBackgroundSyncIntervalMinutes: normalizeTamSyncInterval(
        (json['tamBackgroundSyncIntervalMinutes'] as num?)?.toInt(),
      ),
      isOutlookConnected: json['isOutlookConnected'] as bool? ?? false,
      outlookAccountEmail: json['outlookAccountEmail'] as String? ?? '',
      outlookCalendars:
          (json['outlookCalendars'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(OutlookCalendarChoice.fromJson)
              .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DisplayPreferences &&
          runtimeType == other.runtimeType &&
          language == other.language &&
          appearance == other.appearance &&
          surfaceStyle == other.surfaceStyle &&
          defaultCalendarMode == other.defaultCalendarMode &&
          icsTimetableURL == other.icsTimetableURL &&
          showExtranetSchoolDays == other.showExtranetSchoolDays &&
          bmsRoundToHalfGrade == other.bmsRoundToHalfGrade &&
          _listEquals(bmsIncludedSubjects, other.bmsIncludedSubjects) &&
          _listEquals(bmsExcludedSubjects, other.bmsExcludedSubjects) &&
          _mapEquals(customWeightsByGradeID, other.customWeightsByGradeID) &&
          _listEquals(dashboardWidgets, other.dashboardWidgets) &&
          _listEquals(
              selectedDeviceCalendarIDs, other.selectedDeviceCalendarIDs) &&
          hasConfiguredDeviceCalendars == other.hasConfiguredDeviceCalendars &&
          _listEquals(outlookCalendarFeeds, other.outlookCalendarFeeds) &&
          commute == other.commute &&
          weather == other.weather &&
          _listEquals(manualExams, other.manualExams) &&
          hasCompletedOnboarding == other.hasCompletedOnboarding &&
          tam == other.tam &&
          _listEquals(schoolWeekdays, other.schoolWeekdays) &&
          smartWeekdayCalendarSplit == other.smartWeekdayCalendarSplit &&
          _listEquals(timetableQuarterStarts, other.timetableQuarterStarts) &&
          _listEquals(
              berufsschuleIncludedSubjects, other.berufsschuleIncludedSubjects) &&
          _listEquals(
              berufsschuleExcludedSubjects, other.berufsschuleExcludedSubjects) &&
          _listEquals(bbcIncludedSubjects, other.bbcIncludedSubjects) &&
          _listEquals(bbcExcludedSubjects, other.bbcExcludedSubjects) &&
          showBMSTab == other.showBMSTab &&
          _listEquals(manualGrades, other.manualGrades) &&
          _listEquals(reminders, other.reminders) &&
          notifications == other.notifications &&
          userDisplayName == other.userDisplayName &&
          useTamGradesForBms == other.useTamGradesForBms &&
          useTamGradesForBerufsschule == other.useTamGradesForBerufsschule &&
          enableTamToExtranetAutoTransfer ==
              other.enableTamToExtranetAutoTransfer &&
          tamBackgroundSyncIntervalMinutes ==
              other.tamBackgroundSyncIntervalMinutes &&
          isOutlookConnected == other.isOutlookConnected &&
          outlookAccountEmail == other.outlookAccountEmail &&
          _listEquals(outlookCalendars, other.outlookCalendars);

  @override
  int get hashCode => Object.hashAll([
        language,
        appearance,
        surfaceStyle,
        defaultCalendarMode,
        icsTimetableURL,
        showExtranetSchoolDays,
        bmsRoundToHalfGrade,
        Object.hashAll(bmsIncludedSubjects),
        Object.hashAll(bmsExcludedSubjects),
        Object.hashAll(dashboardWidgets),
        Object.hashAll(selectedDeviceCalendarIDs),
        hasConfiguredDeviceCalendars,
        Object.hashAll(outlookCalendarFeeds),
        commute,
        weather,
        Object.hashAll(manualExams),
        hasCompletedOnboarding,
        tam,
        Object.hashAll(schoolWeekdays),
        smartWeekdayCalendarSplit,
        Object.hashAll(timetableQuarterStarts),
        Object.hashAll(berufsschuleIncludedSubjects),
        Object.hashAll(berufsschuleExcludedSubjects),
        Object.hashAll(bbcIncludedSubjects),
        Object.hashAll(bbcExcludedSubjects),
        showBMSTab,
        Object.hashAll(manualGrades),
        Object.hashAll(reminders),
        notifications,
        userDisplayName,
        useTamGradesForBms,
        useTamGradesForBerufsschule,
        enableTamToExtranetAutoTransfer,
        tamBackgroundSyncIntervalMinutes,
        isOutlookConnected,
        outlookAccountEmail,
        Object.hashAll(outlookCalendars),
      ]);
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || b[key] != a[key]) return false;
  }
  return true;
}
