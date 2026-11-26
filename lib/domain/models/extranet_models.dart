import 'dart:math';

import '../../core/flexible_parsing.dart';
import '../../core/zurich_time.dart';
import '../logic/grade_calculations.dart';

// MARK: - Person & School Day

class ExtranetSchoolDay {
  const ExtranetSchoolDay({
    this.id,
    this.technicalName,
    this.name,
  });

  final String? id;
  final String? technicalName;
  final String? name;

  /// Maps verified BBCAG Extranet technical school day codes (`MON_TUE`, `THU_FRI`, `BBC`)
  /// to Gregorian weekday indices (`1 = Sun ... 7 = Sat`).
  List<int> get weekdays {
    switch ((technicalName ?? name ?? '').toUpperCase()) {
      case 'MON_TUE':
        return const [2, 3]; // Monday, Tuesday
      case 'THU_FRI':
        return const [5, 6]; // Thursday, Friday
      default:
        return const [];
    }
  }

  String get displayLabel {
    switch ((technicalName ?? name ?? '').toUpperCase()) {
      case 'MON_TUE':
        return 'Berufsschule (Mon / Tue)';
      case 'THU_FRI':
        return 'Berufsschule (Thu / Fri)';
      case 'BBC':
        return 'Bbc Basislehrjahr';
      default:
        return name ?? technicalName ?? 'School Day';
    }
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (technicalName != null) 'technicalName': technicalName,
        if (name != null) 'name': name,
      };

  static ExtranetSchoolDay? fromJson(dynamic raw) {
    if (raw == null) return null;
    if (raw is String) {
      return ExtranetSchoolDay(technicalName: raw, name: raw);
    }
    if (raw is! Map<String, dynamic>) return null;
    return ExtranetSchoolDay(
      id: FlexibleId.parse(raw['pid']) ?? FlexibleId.parse(raw['id']),
      technicalName: raw['technicalName'] as String?,
      name: (raw['name'] as String?) ?? (raw['label'] as String?),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetSchoolDay &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          technicalName == other.technicalName &&
          name == other.name;

  @override
  int get hashCode => Object.hash(id, technicalName, name);
}

class ExtranetPersonProfile {
  const ExtranetPersonProfile({
    required this.id,
    this.forename = '',
    this.surname = '',
    this.type,
    this.bbcLocation,
    this.apprenticeshipYear,
    this.schoolDay,
    this.gradebookURL,
  });

  final String id;
  final String forename;
  final String surname;
  final String? type;
  final String? bbcLocation;
  final int? apprenticeshipYear;
  final ExtranetSchoolDay? schoolDay;
  final String? gradebookURL;

  String get fullName => '$forename $surname'.trim();

  Map<String, dynamic> toJson() => {
        'id': id,
        'forename': forename,
        'surname': surname,
        if (type != null) 'type': type,
        if (bbcLocation != null) 'bbcLocation': bbcLocation,
        if (apprenticeshipYear != null)
          'apprenticeshipYear': apprenticeshipYear,
        if (schoolDay != null) 'schoolDay': schoolDay!.toJson(),
        if (gradebookURL != null)
          'relatedResources': {'gradebookUrl': gradebookURL},
      };

  factory ExtranetPersonProfile.fromJson(Map<String, dynamic> json) {
    final rr = json['relatedResources'];
    final String? gradebookUrl;
    if (rr is Map<String, dynamic>) {
      gradebookUrl = rr['gradebookUrl'] as String?;
    } else {
      gradebookUrl = json['gradebookURL'] as String? ??
          json['gradebookUrl'] as String?;
    }
    return ExtranetPersonProfile(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          '',
      forename: json['forename'] as String? ?? '',
      surname: json['surname'] as String? ?? '',
      type: json['type'] as String?,
      bbcLocation: json['bbcLocation'] as String?,
      apprenticeshipYear: (json['apprenticeshipYear'] as num?)?.toInt(),
      schoolDay: ExtranetSchoolDay.fromJson(json['schoolDay']),
      gradebookURL: gradebookUrl,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetPersonProfile &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          forename == other.forename &&
          surname == other.surname &&
          type == other.type &&
          bbcLocation == other.bbcLocation &&
          apprenticeshipYear == other.apprenticeshipYear &&
          schoolDay == other.schoolDay &&
          gradebookURL == other.gradebookURL;

  @override
  int get hashCode => Object.hash(id, forename, surname, type, bbcLocation,
      apprenticeshipYear, schoolDay, gradebookURL);
}

// MARK: - GradeBook

class ExtranetModule {
  const ExtranetModule({
    required this.id,
    required this.name,
    this.code,
    this.description,
  });

  final String id;
  final String name;
  final String? code;
  final String? description;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (code != null) 'code': code,
        if (description != null) 'description': description,
      };

  factory ExtranetModule.fromJson(Map<String, dynamic> json) {
    return ExtranetModule(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          '',
      name: json['name'] as String? ?? 'Module',
      code: (json['code'] as String?) ?? (json['number'] as String?),
      description: json['description'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetModule &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          code == other.code &&
          description == other.description;

  @override
  int get hashCode => Object.hash(id, name, code, description);
}

class ExtranetGradeBook {
  const ExtranetGradeBook({
    required this.id,
    this.personID,
    this.name,
    this.semester,
    this.average,
  });

  final String id;
  final String? personID;
  final String? name;
  final int? semester;
  final double? average;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (personID != null) 'personId': personID,
        if (name != null) 'name': name,
        if (semester != null) 'semester': semester,
        if (average != null) 'average': average,
      };

  factory ExtranetGradeBook.fromJson(Map<String, dynamic> json) {
    return ExtranetGradeBook(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          '',
      personID:
          FlexibleId.parse(json['personId']) ?? FlexibleId.parse(json['personID']),
      name: json['name'] as String?,
      semester: (json['semester'] as num?)?.toInt(),
      average: (json['average'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetGradeBook &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          personID == other.personID &&
          name == other.name &&
          semester == other.semester &&
          average == other.average;

  @override
  int get hashCode => Object.hash(id, personID, name, semester, average);
}

class ExtranetGrade {
  ExtranetGrade({
    required this.id,
    this.personID = '',
    this.moduleID = '',
    this.gradeBookID,
    required this.grade,
    this.weight,
    this.weightDisplay,
    this.semester,
    this.comment,
    this.createdAt,
    this.moduleName,
    this.institutionName,
  });

  final String id;
  final String personID;
  final String moduleID;
  final String? gradeBookID;
  final double grade;
  double? weight;
  String? weightDisplay;
  String? semester;
  final String? comment;
  final DateTime? createdAt;
  String? moduleName;
  String? institutionName;

  bool get isPassing => grade >= 4.0;

  ExtranetGrade copyWith({
    String? id,
    String? personID,
    String? moduleID,
    String? gradeBookID,
    double? grade,
    double? weight,
    bool clearWeight = false,
    String? weightDisplay,
    bool clearWeightDisplay = false,
    String? semester,
    String? comment,
    DateTime? createdAt,
    String? moduleName,
    String? institutionName,
  }) {
    return ExtranetGrade(
      id: id ?? this.id,
      personID: personID ?? this.personID,
      moduleID: moduleID ?? this.moduleID,
      gradeBookID: gradeBookID ?? this.gradeBookID,
      grade: grade ?? this.grade,
      weight: clearWeight ? null : (weight ?? this.weight),
      weightDisplay:
          clearWeightDisplay ? null : (weightDisplay ?? this.weightDisplay),
      semester: semester ?? this.semester,
      comment: comment ?? this.comment,
      createdAt: createdAt ?? this.createdAt,
      moduleName: moduleName ?? this.moduleName,
      institutionName: institutionName ?? this.institutionName,
    );
  }

  static String? semesterLabel(String? raw) {
    if (raw == null) return null;
    final text = raw.trim();
    final withoutWord = text.replaceAll(
      RegExp('semester', caseSensitive: false),
      '',
    );
    final digits = withoutWord.replaceAll(RegExp(r'^[\s.]+|[\s.]+$'), '');
    final number = int.tryParse(digits);
    if (number == null || number < 1 || number > 12) return null;
    return 'Semester $number';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personId': personID,
        'moduleId': moduleID,
        if (gradeBookID != null) 'gradeBookId': gradeBookID,
        'grade': grade,
        'weightEncodingVersion': 1,
        if (weight != null) 'weight': weight,
        if (weightDisplay != null) 'weightDisplay': weightDisplay,
        if (semester != null) 'semester': semester,
        if (comment != null) 'comment': comment,
        if (createdAt != null)
          'createdAt': FlexibleDateParser.toIsoString(createdAt),
        if (moduleName != null) 'moduleName': moduleName,
        if (institutionName != null) 'institutionName': institutionName,
      };

  factory ExtranetGrade.fromJson(
    Map<String, dynamic> json, {
    bool fromExtranetApi = false,
  }) {
    final id = FlexibleId.parse(json['id']) ??
        FlexibleId.parse(json['pid']) ??
        '';
    final personID = FlexibleId.parse(json['personId']) ??
        FlexibleId.parse(json['personID']) ??
        '';
    final moduleID = FlexibleId.parse(json['moduleId']) ??
        FlexibleId.parse(json['moduleID']) ??
        '';
    final gradeBookID = FlexibleId.parse(json['gradeBookId']) ??
        FlexibleId.parse(json['gradeBookID']);

    final rawGrade = json['grade'];
    final double grade;
    if (rawGrade is num) {
      grade = rawGrade.toDouble();
    } else if (rawGrade is String) {
      grade = double.tryParse(rawGrade.replaceAll(',', '.')) ?? 0.0;
    } else {
      grade = 0.0;
    }

    double? parsedWeight;
    var parsedWeightDisplay = json['weightDisplay'] as String?;
    final hasEncodingVersion = json.containsKey('weightEncodingVersion');

    for (final key in const ['weight', 'weighting', 'factor']) {
      final rawVal = json[key];
      if (rawVal is num) {
        final numVal = rawVal.toDouble();
        if (numVal > 0) {
          // Extranet stores weight in sixtieths: 60 = 1.0, 30 = 0.5.
          final usesTicks =
              key == 'weight' && fromExtranetApi && !hasEncodingVersion;
          parsedWeight = usesTicks ? numVal / 60.0 : numVal;
          break;
        }
      } else if (rawVal is String) {
        final parsed = GradeWeight.parse(rawVal);
        if (parsed != null) {
          final usesTicks =
              key == 'weight' && fromExtranetApi && !hasEncodingVersion;
          parsedWeight = usesTicks ? parsed / 60.0 : parsed;
          if (parsedWeightDisplay == null && !usesTicks) {
            parsedWeightDisplay = rawVal.trim();
          }
          break;
        }
      }
    }

    final resolvedWeight = parsedWeight ??
        (parsedWeightDisplay != null
            ? GradeWeight.parse(parsedWeightDisplay)
            : null);

    String? parsedSemester;
    final rawSemester = json['semester'];
    if (rawSemester is String) {
      parsedSemester = semesterLabel(rawSemester);
    } else if (rawSemester is num) {
      parsedSemester = semesterLabel(rawSemester.toInt().toString());
    } else if (rawSemester is Map<String, dynamic>) {
      parsedSemester = semesterLabel(
        (rawSemester['name'] as String?) ??
            (rawSemester['label'] as String?) ??
            FlexibleId.parse(rawSemester['number']),
      );
    }

    final comment =
        (json['comment'] as String?) ?? (json['description'] as String?);
    final dateStr = json['createdAt'] ?? json['date'];
    final createdAt = FlexibleDateParser.parse(dateStr);

    return ExtranetGrade(
      id: id,
      personID: personID,
      moduleID: moduleID,
      gradeBookID: gradeBookID,
      grade: grade,
      weight: resolvedWeight,
      weightDisplay: parsedWeightDisplay,
      semester: parsedSemester,
      comment: comment,
      createdAt: createdAt,
      moduleName: json['moduleName'] as String?,
      institutionName: json['institutionName'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetGrade &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          personID == other.personID &&
          moduleID == other.moduleID &&
          gradeBookID == other.gradeBookID &&
          grade == other.grade &&
          weight == other.weight &&
          weightDisplay == other.weightDisplay &&
          semester == other.semester &&
          comment == other.comment &&
          createdAt == other.createdAt &&
          moduleName == other.moduleName &&
          institutionName == other.institutionName;

  @override
  int get hashCode => Object.hash(
        id,
        personID,
        moduleID,
        gradeBookID,
        grade,
        weight,
        weightDisplay,
        semester,
        comment,
        createdAt,
        moduleName,
        institutionName,
      );
}

// MARK: - Timesheet & Working Hours

class TimesheetInterval {
  const TimesheetInterval({
    this.from,
    this.to,
    this.manualFrom,
    this.manualTo,
    this.type,
    this.amount,
  });

  final String? from;
  final String? to;
  final bool? manualFrom;
  final bool? manualTo;
  final String? type;
  final double? amount;

  Map<String, dynamic> toJson() => {
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (manualFrom != null) 'manualFrom': manualFrom,
        if (manualTo != null) 'manualTo': manualTo,
        if (type != null) 'type': type,
        if (amount != null) 'amount': amount,
      };

  factory TimesheetInterval.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const TimesheetInterval();
    String? cleanTime(dynamic raw) {
      if (raw is! String) return null;
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return TimesheetInterval(
      from: cleanTime(json['from']) ??
          cleanTime(json['start']) ??
          cleanTime(json['fromTime']),
      to: cleanTime(json['to']) ??
          cleanTime(json['end']) ??
          cleanTime(json['until']) ??
          cleanTime(json['toTime']),
      manualFrom: json['manualFrom'] as bool?,
      manualTo: json['manualTo'] as bool?,
      type: json['type'] as String?,
      amount: (json['amount'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimesheetInterval &&
          runtimeType == other.runtimeType &&
          from == other.from &&
          to == other.to &&
          manualFrom == other.manualFrom &&
          manualTo == other.manualTo &&
          type == other.type &&
          amount == other.amount;

  @override
  int get hashCode =>
      Object.hash(from, to, manualFrom, manualTo, type, amount);
}

class TimesheetRecord {
  const TimesheetRecord({
    required this.id,
    this.date,
    required this.interval,
    this.category,
    this.durationSeconds,
  });

  final String id;
  final DateTime? date;
  final TimesheetInterval interval;
  final String? category;
  final int? durationSeconds;

  static const int _defaultDailyTargetMinutes = 492;
  static int _fallbackCounter = 0;

  bool get isOpenInterval {
    final hasFrom = (interval.from ?? '').trim().isNotEmpty;
    final hasTo = (interval.to ?? '').trim().isNotEmpty;
    final hasFinalDuration = durationSeconds != null && durationSeconds! > 0;
    return hasFrom && !hasTo && !hasFinalDuration;
  }

  /// Computes recorded duration in minutes using `interval.from`/`to`
  /// (or open punch against `referenceNow`), falling back to `durationSeconds`
  /// and then `interval.amount` (`days`, `hours`, `minutes`).
  int? durationMinutes({
    DateTime? referenceNow,
    int dailyTargetMinutes = _defaultDailyTargetMinutes,
  }) {
    final now = (referenceNow ?? DateTime.now()).toUtc();
    final fromMins = minutesOfDay(interval.from);
    if (fromMins != null) {
      final toMins = minutesOfDay(interval.to);
      if (toMins != null) {
        return max(0, toMins - fromMins);
      }
      if (durationSeconds != null && durationSeconds! > 0) {
        return max(0, durationSeconds! ~/ 60);
      }
      // Open interval: only estimate elapsed time if the record belongs to today.
      if (date != null && ZurichTime.isSameZurichDay(date!, now)) {
        final zNow = ZurichTime.toZurich(now);
        final nowMins = zNow.hour * 60 + zNow.minute;
        return max(0, nowMins - fromMins);
      }
    }
    if (durationSeconds != null) {
      return max(0, durationSeconds! ~/ 60);
    }
    final amount = interval.amount;
    if (amount != null && amount.isFinite && amount >= 0) {
      final double minutes;
      switch (interval.type?.toLowerCase()) {
        case 'days':
          minutes = amount * dailyTargetMinutes;
        case 'hours':
          minutes = amount * 60;
        case 'minutes':
          minutes = amount;
        default:
          return null;
      }
      if (minutes >= 2147483647) return null;
      return minutes.round();
    }
    return null;
  }

  static int? minutesOfDay(String? timeString) {
    final raw = timeString?.trim();
    if (raw == null || raw.isEmpty) return null;

    if (raw.contains('T')) {
      final parsed = FlexibleDateParser.parse(raw);
      if (parsed != null) {
        final z = ZurichTime.toZurich(parsed);
        return z.hour * 60 + z.minute;
      }
    }

    final segments = raw.split(':');
    if (segments.length < 2) return null;
    final hourMatch = RegExp(r'^\d+').firstMatch(segments[0]);
    final minuteMatch = RegExp(r'^\d+').firstMatch(segments[1]);
    if (hourMatch == null || minuteMatch == null) return null;
    final hours = int.tryParse(hourMatch.group(0)!);
    final minutes = int.tryParse(minuteMatch.group(0)!);
    if (hours == null || minutes == null) return null;
    if (hours == 24 && minutes == 0) return 24 * 60;
    if (hours < 0 || hours >= 24 || minutes < 0 || minutes >= 60) return null;
    return hours * 60 + minutes;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (date != null) 'date': FlexibleDateParser.toIsoString(date),
        'interval': interval.toJson(),
        if (category != null) 'category': category,
        if (durationSeconds != null) 'durationInSeconds': durationSeconds,
      };

  factory TimesheetRecord.fromJson(Map<String, dynamic> json) {
    final id = FlexibleId.parse(json['id']) ??
        FlexibleId.parse(json['pid']) ??
        'record-${++_fallbackCounter}';

    final dateRaw = json['date'] ?? json['affectingDate'] ?? json['createdAt'];
    final date = FlexibleDateParser.parse(dateRaw);

    final TimesheetInterval interval;
    if (json['interval'] is Map<String, dynamic>) {
      interval = TimesheetInterval.fromJson(
        json['interval'] as Map<String, dynamic>,
      );
    } else {
      interval = TimesheetInterval.fromJson(json);
    }

    return TimesheetRecord(
      id: id,
      date: date,
      interval: interval,
      category: json['category'] as String?,
      durationSeconds: (json['durationInSeconds'] as num?)?.toInt() ??
          (json['durationSeconds'] as num?)?.toInt() ??
          (json['duration'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimesheetRecord &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          date == other.date &&
          interval == other.interval &&
          category == other.category &&
          durationSeconds == other.durationSeconds;

  @override
  int get hashCode =>
      Object.hash(id, date, interval, category, durationSeconds);
}

enum TimesheetAccountType {
  worktime('worktime'),
  vacation('vacation'),
  compensation('compensation'),
  unknown('unknown');

  const TimesheetAccountType(this.rawValue);

  final String rawValue;

  String toJson() => rawValue;

  static TimesheetAccountType fromJson(dynamic value) {
    if (value is String) {
      final lower = value.toLowerCase();
      for (final type in TimesheetAccountType.values) {
        if (type.rawValue == lower) return type;
      }
    }
    return TimesheetAccountType.unknown;
  }
}

class TimesheetAccount {
  const TimesheetAccount({
    this.id,
    required this.type,
    required this.computedSeconds,
    this.correctionsCount = 0,
  });

  final String? id;
  final TimesheetAccountType type;

  /// Verified from BBCAG Extranet frontend: `computed` is returned in SECONDS.
  final double computedSeconds;
  final int correctionsCount;

  Map<String, dynamic> toJson() => {
        if (id != null) 'pid': id,
        'type': type.toJson(),
        'computed': computedSeconds,
        if (correctionsCount > 0) 'correctionsCount': correctionsCount,
      };

  factory TimesheetAccount.fromJson(Map<String, dynamic> json) {
    final corrections = json['corrections'];
    final int corrCount;
    if (corrections is List) {
      corrCount = corrections.length;
    } else {
      corrCount = (json['correctionsCount'] as num?)?.toInt() ?? 0;
    }
    return TimesheetAccount(
      id: FlexibleId.parse(json['pid']) ?? FlexibleId.parse(json['id']),
      type: TimesheetAccountType.fromJson(json['type']),
      computedSeconds: (json['computed'] as num?)?.toDouble() ??
          (json['computedSeconds'] as num?)?.toDouble() ??
          0.0,
      correctionsCount: corrCount,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TimesheetAccount &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type &&
          computedSeconds == other.computedSeconds &&
          correctionsCount == other.correctionsCount;

  @override
  int get hashCode =>
      Object.hash(id, type, computedSeconds, correctionsCount);
}

enum MonthlyCompletionState {
  open('open', 'Open'),
  completed('completed', 'Submitted'),
  rejected('rejected', 'Rejected'),
  released('released', 'Released'),
  unknown('unknown', 'Status');

  const MonthlyCompletionState(this.rawValue, this.displayLabel);

  final String rawValue;
  final String displayLabel;

  String toJson() => rawValue;

  static MonthlyCompletionState fromJson(dynamic value) {
    if (value is String) {
      final lower = value.toLowerCase();
      for (final state in MonthlyCompletionState.values) {
        if (state.rawValue == lower) return state;
      }
    }
    return MonthlyCompletionState.unknown;
  }
}

class MonthlyCompletion {
  const MonthlyCompletion({
    required this.id,
    this.affectingDate,
    this.rawAffectingDate,
    required this.state,
    this.completedAt,
    this.releasedAt,
    this.frontendURL,
    this.reportURL,
    this.accounts = const [],
  });

  final String id;
  final DateTime? affectingDate;
  final String? rawAffectingDate;
  final MonthlyCompletionState state;
  final DateTime? completedAt;
  final DateTime? releasedAt;
  final String? frontendURL;
  final String? reportURL;
  final List<TimesheetAccount> accounts;

  static int _fallbackCounter = 0;

  TimesheetAccount? get workTimeAccount {
    for (final account in accounts) {
      if (account.type == TimesheetAccountType.worktime) return account;
    }
    return null;
  }

  TimesheetAccount? get vacationAccount {
    for (final account in accounts) {
      if (account.type == TimesheetAccountType.vacation) return account;
    }
    return null;
  }

  TimesheetAccount? get compensationAccount {
    for (final account in accounts) {
      if (account.type == TimesheetAccountType.compensation) return account;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (rawAffectingDate != null)
          'affectingDate': rawAffectingDate
        else if (affectingDate != null)
          'affectingDate': FlexibleDateParser.toIsoString(affectingDate),
        'state': state.toJson(),
        if (completedAt != null)
          'completedAt': FlexibleDateParser.toIsoString(completedAt),
        if (releasedAt != null)
          'releasedAt': FlexibleDateParser.toIsoString(releasedAt),
        if (frontendURL != null) 'frontendUrl': frontendURL,
        if (reportURL != null) 'reportUrl': reportURL,
        'accounts': accounts.map((a) => a.toJson()).toList(),
      };

  factory MonthlyCompletion.fromJson(Map<String, dynamic> json) {
    final affStr = json['affectingDate'] as String?;
    return MonthlyCompletion(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          'completion-${++_fallbackCounter}',
      rawAffectingDate: affStr,
      affectingDate: FlexibleDateParser.parse(affStr),
      state: MonthlyCompletionState.fromJson(json['state'] ?? json['status']),
      completedAt: FlexibleDateParser.parse(json['completedAt']),
      releasedAt: FlexibleDateParser.parse(json['releasedAt']),
      frontendURL:
          json['frontendUrl'] as String? ?? json['frontendURL'] as String?,
      reportURL: json['reportUrl'] as String? ?? json['reportURL'] as String?,
      accounts: (json['accounts'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TimesheetAccount.fromJson)
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MonthlyCompletion &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          affectingDate == other.affectingDate &&
          rawAffectingDate == other.rawAffectingDate &&
          state == other.state &&
          completedAt == other.completedAt &&
          releasedAt == other.releasedAt &&
          frontendURL == other.frontendURL &&
          reportURL == other.reportURL &&
          _listEquals(accounts, other.accounts);

  @override
  int get hashCode => Object.hash(
        id,
        affectingDate,
        rawAffectingDate,
        state,
        completedAt,
        releasedAt,
        frontendURL,
        reportURL,
        Object.hashAll(accounts),
      );
}

class CalculationBase {
  const CalculationBase({
    required this.id,
    this.validFrom,
    this.validUntil,
    this.workModelName,
    this.calendarName,
    this.workTimePercentage,
    this.timebaseInMinutes,
    this.numberOfVacationDaysPerYear,
    this.startOfYearMonth,
  });

  final String id;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final String? workModelName;
  final String? calendarName;
  final double? workTimePercentage;
  final int? timebaseInMinutes;
  final double? numberOfVacationDaysPerYear;
  final int? startOfYearMonth;

  static int _fallbackCounter = 0;

  int? get dailyTargetMinutes => timebaseInMinutes;

  /// Extranet calculates weekly hours as `timebaseInMinutes * 5`.
  int? get weeklyTargetMinutes =>
      timebaseInMinutes != null ? timebaseInMinutes! * 5 : null;

  bool isActive({DateTime? on}) {
    final date = (on ?? DateTime.now()).toUtc();
    if (validFrom != null && date.isBefore(validFrom!.toUtc())) return false;
    if (validUntil != null && date.isAfter(validUntil!.toUtc())) return false;
    return true;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (validFrom != null)
          'validFrom': FlexibleDateParser.toIsoString(validFrom),
        if (validUntil != null)
          'validUntil': FlexibleDateParser.toIsoString(validUntil),
        if (workModelName != null) 'workModelName': workModelName,
        if (calendarName != null) 'calendarName': calendarName,
        if (workTimePercentage != null)
          'workTimePercentage': workTimePercentage,
        if (timebaseInMinutes != null) 'timebaseInMinutes': timebaseInMinutes,
        if (numberOfVacationDaysPerYear != null)
          'numberOfVacationDaysPerYear': numberOfVacationDaysPerYear,
        if (startOfYearMonth != null) 'startOfYearMonth': startOfYearMonth,
      };

  factory CalculationBase.fromJson(Map<String, dynamic> json) {
    return CalculationBase(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          'calcbase-${++_fallbackCounter}',
      validFrom: FlexibleDateParser.parse(json['validFrom']),
      validUntil: FlexibleDateParser.parse(json['validUntil']),
      workModelName: json['workModelName'] as String?,
      calendarName: json['calendarName'] as String?,
      workTimePercentage: (json['workTimePercentage'] as num?)?.toDouble(),
      timebaseInMinutes: (json['timebaseInMinutes'] as num?)?.toInt(),
      numberOfVacationDaysPerYear:
          (json['numberOfVacationDaysPerYear'] as num?)?.toDouble(),
      startOfYearMonth: (json['startOfYearMonth'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CalculationBase &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          validFrom == other.validFrom &&
          validUntil == other.validUntil &&
          workModelName == other.workModelName &&
          calendarName == other.calendarName &&
          workTimePercentage == other.workTimePercentage &&
          timebaseInMinutes == other.timebaseInMinutes &&
          numberOfVacationDaysPerYear == other.numberOfVacationDaysPerYear &&
          startOfYearMonth == other.startOfYearMonth;

  @override
  int get hashCode => Object.hash(
        id,
        validFrom,
        validUntil,
        workModelName,
        calendarName,
        workTimePercentage,
        timebaseInMinutes,
        numberOfVacationDaysPerYear,
        startOfYearMonth,
      );
}

class ExtranetTimesheetInfo {
  const ExtranetTimesheetInfo({
    required this.id,
    this.personID,
  });

  final String id;
  final String? personID;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (personID != null) 'personId': personID,
      };

  factory ExtranetTimesheetInfo.fromJson(Map<String, dynamic> json) {
    return ExtranetTimesheetInfo(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          '',
      personID:
          FlexibleId.parse(json['personId']) ?? FlexibleId.parse(json['personID']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetTimesheetInfo &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          personID == other.personID;

  @override
  int get hashCode => Object.hash(id, personID);
}

// MARK: - Notifications

class ExtranetNotification {
  const ExtranetNotification({
    required this.id,
    required this.title,
    required this.message,
    this.createdAt,
    this.seen = false,
    this.type,
    this.level,
    this.url,
  });

  final String id;
  final String title;
  final String message;
  final DateTime? createdAt;
  final bool seen;
  final String? type;
  final String? level;
  final String? url;

  static int _fallbackCounter = 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'message': message,
        if (createdAt != null)
          'createdAt': FlexibleDateParser.toIsoString(createdAt),
        'seen': seen,
        if (type != null) 'type': type,
        if (level != null) 'level': level,
        if (url != null) 'url': url,
      };

  factory ExtranetNotification.fromJson(Map<String, dynamic> json) {
    return ExtranetNotification(
      id: FlexibleId.parse(json['id']) ??
          FlexibleId.parse(json['pid']) ??
          'notif-${++_fallbackCounter}',
      title: json['title'] as String? ?? 'Notification',
      message: json['message'] as String? ?? '',
      createdAt: FlexibleDateParser.parse(json['createdAt']),
      seen: json['seen'] as bool? ?? false,
      type: json['type'] as String?,
      level: json['level'] as String?,
      url: json['url'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetNotification &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          message == other.message &&
          createdAt == other.createdAt &&
          seen == other.seen &&
          type == other.type &&
          level == other.level &&
          url == other.url;

  @override
  int get hashCode =>
      Object.hash(id, title, message, createdAt, seen, type, level, url);
}

// MARK: - Snapshot

class ExtranetDashboardSnapshot {
  const ExtranetDashboardSnapshot({
    this.profile,
    this.grades = const [],
    this.gradeBooks = const [],
    this.todayRecords = const [],
    this.periodRecords = const [],
    this.monthlyCompletions = const [],
    this.calculationBases = const [],
    this.notifications = const [],
    this.partialWarnings = const [],
  });

  final ExtranetPersonProfile? profile;
  final List<ExtranetGrade> grades;
  final List<ExtranetGradeBook> gradeBooks;
  final List<TimesheetRecord> todayRecords;
  final List<TimesheetRecord> periodRecords;
  final List<MonthlyCompletion> monthlyCompletions;
  final List<CalculationBase> calculationBases;
  final List<ExtranetNotification> notifications;
  final List<String> partialWarnings;

  Map<String, dynamic> toJson() => {
        if (profile != null) 'profile': profile!.toJson(),
        'grades': grades.map((g) => g.toJson()).toList(),
        'gradeBooks': gradeBooks.map((b) => b.toJson()).toList(),
        'todayRecords': todayRecords.map((r) => r.toJson()).toList(),
        'periodRecords': periodRecords.map((r) => r.toJson()).toList(),
        'monthlyCompletions':
            monthlyCompletions.map((c) => c.toJson()).toList(),
        'calculationBases': calculationBases.map((b) => b.toJson()).toList(),
        'notifications': notifications.map((n) => n.toJson()).toList(),
        'partialWarnings': partialWarnings,
      };

  factory ExtranetDashboardSnapshot.fromJson(
    Map<String, dynamic>? json, {
    bool fromExtranetApi = false,
  }) {
    if (json == null) return const ExtranetDashboardSnapshot();
    return ExtranetDashboardSnapshot(
      profile: json['profile'] is Map<String, dynamic>
          ? ExtranetPersonProfile.fromJson(
              json['profile'] as Map<String, dynamic>,
            )
          : null,
      grades: (json['grades'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((g) => ExtranetGrade.fromJson(g, fromExtranetApi: fromExtranetApi))
          .toList(),
      gradeBooks: (json['gradeBooks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExtranetGradeBook.fromJson)
          .toList(),
      todayRecords: (json['todayRecords'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TimesheetRecord.fromJson)
          .toList(),
      periodRecords: (json['periodRecords'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TimesheetRecord.fromJson)
          .toList(),
      monthlyCompletions:
          (json['monthlyCompletions'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(MonthlyCompletion.fromJson)
              .toList(),
      calculationBases:
          (json['calculationBases'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(CalculationBase.fromJson)
              .toList(),
      notifications: (json['notifications'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ExtranetNotification.fromJson)
          .toList(),
      partialWarnings: (json['partialWarnings'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetDashboardSnapshot &&
          runtimeType == other.runtimeType &&
          profile == other.profile &&
          _listEquals(grades, other.grades) &&
          _listEquals(gradeBooks, other.gradeBooks) &&
          _listEquals(todayRecords, other.todayRecords) &&
          _listEquals(periodRecords, other.periodRecords) &&
          _listEquals(monthlyCompletions, other.monthlyCompletions) &&
          _listEquals(calculationBases, other.calculationBases) &&
          _listEquals(notifications, other.notifications) &&
          _listEquals(partialWarnings, other.partialWarnings);

  @override
  int get hashCode => Object.hash(
        profile,
        Object.hashAll(grades),
        Object.hashAll(gradeBooks),
        Object.hashAll(todayRecords),
        Object.hashAll(periodRecords),
        Object.hashAll(monthlyCompletions),
        Object.hashAll(calculationBases),
        Object.hashAll(notifications),
        Object.hashAll(partialWarnings),
      );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
