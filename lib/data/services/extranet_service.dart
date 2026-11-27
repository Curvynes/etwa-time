import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';
import 'extranet_api_client.dart';
import 'extranet_auth_service.dart';

class _SectionResult<T> {
  const _SectionResult({this.value, this.error});
  final T? value;
  final Object? error;
}

/// Fetches student profile, grades, modules, timesheet records, monthly completions, calculation bases,
/// and notifications from the verified BBCAG Extranet REST endpoints.
class ExtranetService {
  ExtranetService({
    required ExtranetAPIClient apiClient,
    required ExtranetAuthService authService,
  })  : _apiClient = apiClient,
        _authService = authService;

  final ExtranetAPIClient _apiClient;
  final ExtranetAuthService _authService;

  Future<ExtranetDashboardSnapshot> fetchSnapshot() async {
    await _authService.validAccessToken();
    final personID = (await _authService.currentToken())?.personID;
    if (personID == null || personID.isEmpty) {
      throw const HttpError.decodingFailed(
        "Missing 'extra_person' claim in Extranet access token.",
      );
    }

    final results = await Future.wait([
      _capture(() => fetchPersonProfile(personID)),
      _capture(() => fetchGradeBooks(personID)),
      _capture(() => _fetchGradesWithModules(personID, knownGradeBooks: const [])),
      _capture(fetchTodaysRecords),
      _capture(() => fetchCurrentMonthAndWeekRecords(personID)),
      _capture(() => fetchMonthlyCompletions(personID)),
      _capture(() => fetchCalculationBases(personID)),
      _capture(fetchNotifications),
    ]);

    final profileRes = results[0] as _SectionResult<ExtranetPersonProfile>;
    final gradeBooksRes = results[1] as _SectionResult<List<ExtranetGradeBook>>;
    final gradesRes = results[2] as _SectionResult<List<ExtranetGrade>>;
    final todayRecordsRes = results[3] as _SectionResult<List<TimesheetRecord>>;
    final periodRecordsRes = results[4] as _SectionResult<List<TimesheetRecord>>;
    final completionsRes = results[5] as _SectionResult<List<MonthlyCompletion>>;
    final calcBasesRes = results[6] as _SectionResult<List<CalculationBase>>;
    final notificationsRes = results[7] as _SectionResult<List<ExtranetNotification>>;

    final allErrors = results.map((r) => r.error).toList();
    final cancelErr = _firstCancellationError(allErrors);
    if (cancelErr != null) throw cancelErr;
    final authErr = _firstAuthError(allErrors);
    if (authErr != null) throw authErr;

    final warnings = <String>[];
    if (profileRes.error != null) {
      warnings.add('Profile: ${profileRes.error}');
    }

    final gradeBooks = gradeBooksRes.value ?? const <ExtranetGradeBook>[];
    if (gradeBooksRes.error != null && !_isForbidden(gradeBooksRes.error!)) {
      warnings.add('GradeBooks: ${gradeBooksRes.error}');
    }

    final grades = enrichGrades(
      gradesRes.value ?? const <ExtranetGrade>[],
      gradeBooks,
    );
    if (gradesRes.error != null && !_isForbidden(gradesRes.error!)) {
      warnings.add('Grades: ${gradesRes.error}');
    }

    final todayRecords = todayRecordsRes.value ?? const <TimesheetRecord>[];
    if (todayRecordsRes.error != null && !_isForbidden(todayRecordsRes.error!)) {
      warnings.add("Today's records: ${todayRecordsRes.error}");
    }

    final periodRecords = periodRecordsRes.value ?? const <TimesheetRecord>[];
    if (periodRecordsRes.error != null && !_isForbidden(periodRecordsRes.error!)) {
      warnings.add('Period records: ${periodRecordsRes.error}');
    }

    final completions = completionsRes.value ?? const <MonthlyCompletion>[];
    if (completionsRes.error != null && !_isForbidden(completionsRes.error!)) {
      warnings.add('Monthly completions: ${completionsRes.error}');
    }

    final calcBases = calcBasesRes.value ?? const <CalculationBase>[];
    if (calcBasesRes.error != null && !_isForbidden(calcBasesRes.error!)) {
      warnings.add('Calculation bases: ${calcBasesRes.error}');
    }

    final notifications = notificationsRes.value ?? const <ExtranetNotification>[];
    if (notificationsRes.error != null && !_isForbidden(notificationsRes.error!)) {
      warnings.add('Notifications: ${notificationsRes.error}');
    }

    return ExtranetDashboardSnapshot(
      profile: profileRes.value,
      grades: grades,
      gradeBooks: gradeBooks,
      todayRecords: todayRecords,
      periodRecords: periodRecords,
      monthlyCompletions: completions,
      calculationBases: calcBases,
      notifications: notifications,
      partialWarnings: warnings,
    );
  }

  /// Fetches only grade and/or approval alert endpoints for background refresh,
  /// merging into any cached snapshot.
  Future<ExtranetDashboardSnapshot> fetchBackgroundAlertSnapshot({
    required bool includeGrades,
    required bool includeApprovals,
    ExtranetDashboardSnapshot? existing,
  }) async {
    if (!includeGrades && !includeApprovals) {
      return existing ?? const ExtranetDashboardSnapshot();
    }

    await _authService.validAccessToken();
    final personID = (await _authService.currentToken())?.personID;
    if (personID == null || personID.isEmpty) {
      throw const HttpError.decodingFailed(
        "Missing 'extra_person' claim in Extranet access token.",
      );
    }

    final results = await Future.wait([
      _captureOptional(includeGrades, () => fetchGradeBooks(personID)),
      _captureOptional(
        includeGrades,
        () => _fetchGradesWithModules(personID, knownGradeBooks: const []),
      ),
      _captureOptional(includeApprovals, () => fetchMonthlyCompletions(personID)),
      _captureOptional(includeApprovals, fetchNotifications),
    ]);

    final gradeBooksRes = results[0] as _SectionResult<List<ExtranetGradeBook>>?;
    final gradesRes = results[1] as _SectionResult<List<ExtranetGrade>>?;
    final completionsRes = results[2] as _SectionResult<List<MonthlyCompletion>>?;
    final notificationsRes = results[3] as _SectionResult<List<ExtranetNotification>>?;

    final attemptedErrors = [
      gradeBooksRes?.error,
      gradesRes?.error,
      completionsRes?.error,
      notificationsRes?.error,
    ];
    final cancelErr = _firstCancellationError(attemptedErrors);
    if (cancelErr != null) throw cancelErr;
    final authErr = _firstAuthError(attemptedErrors);
    if (authErr != null) throw authErr;

    final noAttemptSucceeded = gradeBooksRes?.value == null &&
        gradesRes?.value == null &&
        completionsRes?.value == null &&
        notificationsRes?.value == null;
    if (noAttemptSucceeded) {
      final candidateErrors = [
        gradesRes?.error,
        completionsRes?.error,
        notificationsRes?.error,
        gradeBooksRes?.error,
      ].whereType<Object>().where((e) => !_isForbidden(e)).toList();
      if (candidateErrors.isNotEmpty) {
        throw candidateErrors.first;
      }
    }

    final warnings = <String>[];
    final List<ExtranetGradeBook> gradeBooks;
    final List<ExtranetGrade> grades;
    if (includeGrades) {
      gradeBooks = _resolveSection(
        gradeBooksRes,
        fallback: existing?.gradeBooks ?? const [],
        label: 'GradeBooks',
        warnings: warnings,
      );
      final fetchedGrades = _resolveNullableSection(
        gradesRes,
        label: 'Grades',
        warnings: warnings,
      );
      grades = fetchedGrades != null
          ? enrichGrades(fetchedGrades, gradeBooks)
          : (existing?.grades ?? const []);
    } else {
      gradeBooks = existing?.gradeBooks ?? const [];
      grades = existing?.grades ?? const [];
    }

    final List<MonthlyCompletion> completions;
    final List<ExtranetNotification> notifications;
    if (includeApprovals) {
      completions = _resolveSection(
        completionsRes,
        fallback: existing?.monthlyCompletions ?? const [],
        label: 'Monthly completions',
        warnings: warnings,
      );
      notifications = _resolveSection(
        notificationsRes,
        fallback: existing?.notifications ?? const [],
        label: 'Notifications',
        warnings: warnings,
      );
    } else {
      completions = existing?.monthlyCompletions ?? const [];
      notifications = existing?.notifications ?? const [];
    }

    return ExtranetDashboardSnapshot(
      profile: existing?.profile,
      grades: grades,
      gradeBooks: gradeBooks,
      todayRecords: existing?.todayRecords ?? const [],
      periodRecords: existing?.periodRecords ?? const [],
      monthlyCompletions: completions,
      calculationBases: existing?.calculationBases ?? const [],
      notifications: notifications,
      partialWarnings: warnings,
    );
  }

  // MARK: - Verified Endpoints

  Future<ExtranetPersonProfile> fetchPersonProfile(String personID) {
    return _apiClient.get(
      '/api/person/v1/person/$personID',
      (json) => ExtranetPersonProfile.fromJson(json as Map<String, dynamic>),
      queryParameters: const {'expand': 'relatedResources,additionalInformation'},
    );
  }

  /// Creates a grade entry on BBCAG Extranet (`POST /api/gradebook/v1/grade`) on the user's own risk.
  Future<ExtranetGrade> createGrade({
    required String personID,
    required String moduleID,
    String? gradeBookID,
    required double grade,
    required double weight,
    String? semester,
    String? comment,
  }) {
    final sixtiethWeight = (weight * 60.0).round().clamp(1, 6000);
    final payload = <String, dynamic>{
      'personId': int.tryParse(personID) ?? personID,
      'moduleId': int.tryParse(moduleID) ?? moduleID,
      if (gradeBookID != null && gradeBookID.trim().isNotEmpty)
        'gradeBookId': int.tryParse(gradeBookID) ?? gradeBookID,
      'grade': grade,
      'weight': sixtiethWeight,
      if (semester != null && semester.trim().isNotEmpty) 'semester': semester.trim(),
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    };

    return _apiClient.post(
      '/api/gradebook/v1/grade',
      payload,
      (json) {
        if (json is Map<String, dynamic>) {
          return ExtranetGrade.fromJson(json, fromExtranetApi: true);
        }
        return ExtranetGrade(
          id: 'created-${DateTime.now().microsecondsSinceEpoch}',
          personID: personID,
          moduleID: moduleID,
          gradeBookID: gradeBookID,
          grade: grade,
          weight: weight,
          semester: semester,
          comment: comment,
        );
      },
    );
  }

  Future<List<ExtranetGradeBook>> fetchGradeBooks(String personID) {
    return _apiClient.get(
      '/api/gradebook/v1/gradebook',
      (json) => _decodeList(json, ExtranetGradeBook.fromJson),
      queryParameters: {
        'personId': personID,
        'per_page': '100',
      },
    );
  }

  Future<List<ExtranetGrade>> fetchGradesWithModules(String personID) {
    return _fetchGradesWithModules(personID, knownGradeBooks: null);
  }

  Future<List<ExtranetGrade>> _fetchGradesWithModules(
    String personID, {
    List<ExtranetGradeBook>? knownGradeBooks,
  }) async {
    final grades = await _apiClient.get(
      '/api/gradebook/v1/grade',
      (json) => _decodeList(
        json,
        (item) => ExtranetGrade.fromJson(item, fromExtranetApi: true),
      ),
      queryParameters: {
        'personId': personID,
        'per_page': '200',
      },
    );

    final moduleIDs =
        grades.map((g) => g.moduleID).where((id) => id.isNotEmpty).toSet().toList();
    final moduleNamesByID = <String, String>{};

    const chunkSize = 50;
    for (var start = 0; start < moduleIDs.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, moduleIDs.length);
      final chunk = moduleIDs.sublist(start, end);
      try {
        final modules = await _apiClient.get(
          '/api/gradebook/v1/module',
          (json) => _decodeList(json, ExtranetModule.fromJson),
          queryParameters: {'pids': chunk.join(',')},
        );
        for (final module in modules) {
          final code = (module.code ?? '').trim();
          moduleNamesByID[module.id] =
              code.isEmpty || module.name.contains(code)
                  ? module.name
                  : 'Modul $code: ${module.name}';
        }
      } catch (_) {
        // Non-fatal: fallback to Module <id> if module names lookup fails.
      }
    }

    var resolvedGradeBooks = knownGradeBooks;
    final needsInstitutionLookup = grades.any(
      (g) =>
          (g.institutionName ?? '').trim().isEmpty &&
          (g.gradeBookID ?? '').isNotEmpty,
    );
    if (resolvedGradeBooks == null && needsInstitutionLookup) {
      try {
        resolvedGradeBooks = await fetchGradeBooks(personID);
      } catch (_) {}
    }

    final moduleEnriched = grades.map((grade) {
      if (grade.moduleName == null || grade.moduleName!.isEmpty) {
        return grade.copyWith(
          moduleName: moduleNamesByID[grade.moduleID] ?? 'Module ${grade.moduleID}',
        );
      }
      return grade;
    }).toList();

    final enriched = enrichGrades(moduleEnriched, resolvedGradeBooks ?? const []);
    enriched.sort((a, b) {
      final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return enriched;
  }

  static List<ExtranetGrade> enrichGrades(
    List<ExtranetGrade> grades,
    List<ExtranetGradeBook> gradeBooks,
  ) {
    final bookNamesByID = <String, String>{};
    final bookByID = <String, ExtranetGradeBook>{};
    for (final book in gradeBooks) {
      bookByID.putIfAbsent(book.id, () => book);
      final name = book.name?.trim();
      if (name != null && name.isNotEmpty) {
        bookNamesByID.putIfAbsent(book.id, () => name);
      }
    }

    return grades.map((grade) {
      final book = grade.gradeBookID != null ? bookByID[grade.gradeBookID!] : null;
      var semester = grade.semester;
      if (book != null && book.semester != null) {
        semester = ExtranetGrade.semesterLabel(book.semester.toString()) ?? semester;
      }
      semester = ExtranetGrade.semesterLabel(semester);

      var institution = grade.institutionName;
      if ((institution ?? '').trim().isEmpty && grade.gradeBookID != null) {
        final bookName = bookNamesByID[grade.gradeBookID!];
        if (bookName != null) {
          institution = bookName;
        }
      }

      return grade.copyWith(
        semester: semester,
        institutionName: institution,
      );
    }).toList();
  }

  Future<List<TimesheetRecord>> fetchTodaysRecords() {
    return _apiClient.get(
      '/api/timesheet/v1/records/today',
      (json) => _decodeList(json, TimesheetRecord.fromJson),
    );
  }

  Future<List<TimesheetRecord>> fetchCurrentMonthAndWeekRecords(
    String personID, {
    DateTime? now,
  }) async {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final zNow = ZurichTime.toZurich(referenceNow);

    // Start of week (Monday = 1 in Dart weekday) in Europe/Zurich
    final startOfWeek = ZurichTime.wallClockToUtc(
      zNow.year,
      zNow.month,
      zNow.day - (zNow.weekday - 1),
    );
    final startOfMonth = ZurichTime.wallClockToUtc(zNow.year, zNow.month, 1);
    final windowStart =
        startOfWeek.isBefore(startOfMonth) ? startOfWeek : startOfMonth;
    final windowEnd = ZurichTime.addZurichDays(
      ZurichTime.startOfDayUtc(referenceNow),
      1,
    );

    final startIso = windowStart.toIso8601String();
    final endIso = windowEnd.toIso8601String();

    final records = <TimesheetRecord>[];
    final seen = <String>{};
    var page = 1;

    while (true) {
      final batch = await _apiClient.get(
        '/api/timesheet/v1/records',
        (json) => _decodeList(json, TimesheetRecord.fromJson),
        queryParameters: {
          'personId': personID,
          'startTime': startIso,
          'endTime': endIso,
          'per_page': '200',
          'page': '$page',
        },
      );
      final unique = batch.where((r) => seen.add(r.id)).toList();
      if (unique.isEmpty) break;
      records.addAll(unique);
      page++;
    }

    return records;
  }

  Future<List<MonthlyCompletion>> fetchMonthlyCompletions(
    String personID,
  ) async {
    final completions = await _apiClient.get(
      '/api/timesheet/v1/completion',
      (json) => _decodeList(json, MonthlyCompletion.fromJson),
      queryParameters: {
        'userId': personID,
        'expand': 'accounts',
        'sort_by': 'affectingDate',
        'sort_order': 'DESC',
        'per_page': '200',
      },
    );
    completions.sort((a, b) {
      final da = a.affectingDate ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.affectingDate ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return completions;
  }

  Future<List<CalculationBase>> fetchCalculationBases(String personID) async {
    final timesheets = await _apiClient.get(
      '/api/timesheet/v1/timesheet',
      (json) => _decodeList(json, ExtranetTimesheetInfo.fromJson),
      queryParameters: {
        'personId': personID,
        'expand': 'lastreleased,unreleased',
        'per_page': '20',
      },
    );
    if (timesheets.isEmpty) return const [];
    final primaryID = timesheets.first.id;
    return _apiClient.get(
      '/api/timesheet/v1/timesheet/$primaryID/calculationbase',
      (json) => _decodeList(json, CalculationBase.fromJson),
    );
  }

  Future<List<ExtranetNotification>> fetchNotifications() {
    return _apiClient.get(
      '/api/person/v1/notification',
      (json) => _decodeList(json, ExtranetNotification.fromJson),
      queryParameters: const {'page': '1', 'per_page': '25'},
    );
  }

  // MARK: - Domain Aggregation Helpers

  static WorkingHoursSummary summarizeWorkingHours(
    ExtranetDashboardSnapshot snapshot, {
    DateTime? now,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final zNow = ZurichTime.toZurich(referenceNow);

    int? recordedMinutes(TimesheetRecord record) {
      final refDate = record.date ?? referenceNow;
      CalculationBase? base;
      for (final b in snapshot.calculationBases) {
        if (b.isActive(on: refDate)) {
          base = b;
          break;
        }
      }
      return record.durationMinutes(
        referenceNow: referenceNow,
        dailyTargetMinutes:
            base?.dailyTargetMinutes ?? WorkingHoursSummary.defaultDailyTargetMinutes,
      );
    }

    // The /today endpoint contains punches, while day-based school credits can appear only in /records.
    // Deduplicate by record ID, preferring a closed record over a stale open one.
    final todayRecords = mergeTodayRecords(snapshot, now: referenceNow);

    var todayMinutes = 0;
    for (final r in todayRecords) {
      todayMinutes += recordedMinutes(r) ?? 0;
    }
    final hasOpenToday = todayRecords.any(
      (r) =>
          r.isOpenInterval &&
          (r.date == null || ZurichTime.isSameZurichDay(r.date!, referenceNow)),
    );

    final weekStart = ZurichTime.wallClockToUtc(
      zNow.year,
      zNow.month,
      zNow.day - (zNow.weekday - 1),
    );
    final weekEnd = ZurichTime.addZurichDays(weekStart, 7);

    final monthStart = ZurichTime.wallClockToUtc(zNow.year, zNow.month, 1);
    final monthEnd = ZurichTime.addZurichMonths(monthStart, 1);

    // Avoid double-counting today if periodRecords also includes today.
    final nonTodayPeriodRecords = snapshot.periodRecords.where((record) {
      final date = record.date;
      if (date == null) return true;
      return !date.isAfter(referenceNow) &&
          !ZurichTime.isSameZurichDay(date, referenceNow);
    }).toList();

    var weekMinutesFromPeriod = 0;
    var monthMinutesFromPeriod = 0;
    for (final record in nonTodayPeriodRecords) {
      final date = record.date;
      if (date == null) continue;
      final mins = recordedMinutes(record) ?? 0;
      if (!date.isBefore(weekStart) && date.isBefore(weekEnd)) {
        weekMinutesFromPeriod += mins;
      }
      if (!date.isBefore(monthStart) && date.isBefore(monthEnd)) {
        monthMinutesFromPeriod += mins;
      }
    }

    CalculationBase? activeBase;
    for (final b in snapshot.calculationBases) {
      if (b.isActive(on: referenceNow)) {
        activeBase = b;
        break;
      }
    }
    activeBase ??=
        snapshot.calculationBases.isNotEmpty ? snapshot.calculationBases.first : null;

    final visibleCompletions = visibleMonthlyCompletions(
      snapshot.monthlyCompletions,
      now: referenceNow,
    );
    final latestCompletion =
        visibleCompletions.isNotEmpty ? visibleCompletions.first : null;

    double? throughTodayBalance;
    if (latestCompletion != null &&
        latestCompletion.state == MonthlyCompletionState.open &&
        latestCompletion.affectingDate != null) {
      final completionDate = latestCompletion.affectingDate!;
      if (!completionDate.isBefore(monthStart) &&
          completionDate.isBefore(monthEnd)) {
        MonthlyCompletion? previous;
        for (final c in visibleCompletions) {
          if (c.affectingDate != null && c.affectingDate!.isBefore(monthStart)) {
            previous = c;
            break;
          }
        }
        final openingBalance = previous?.workTimeAccount?.computedSeconds ?? 0.0;
        var targetMinutes = 0;
        var day = monthStart;
        final todayStart = ZurichTime.startOfDayUtc(referenceNow);
        while (!day.isAfter(todayStart)) {
          final wd = ZurichTime.gregorianWeekday(day);
          if (wd >= 2 && wd <= 6) {
            CalculationBase? dayBase;
            for (final b in snapshot.calculationBases) {
              if (b.isActive(on: day)) {
                dayBase = b;
                break;
              }
            }
            targetMinutes += dayBase?.dailyTargetMinutes ??
                WorkingHoursSummary.defaultDailyTargetMinutes;
          }
          day = ZurichTime.addZurichDays(day, 1);
        }
        throughTodayBalance = openingBalance +
            (monthMinutesFromPeriod + todayMinutes - targetMinutes) * 60.0;
      }
    }

    return WorkingHoursSummary(
      todayMinutes: todayMinutes,
      hasOpenIntervalToday: hasOpenToday,
      weekMinutes: weekMinutesFromPeriod + todayMinutes,
      monthMinutes: monthMinutesFromPeriod + todayMinutes,
      activeCalculationBase: activeBase,
      latestCompletion: latestCompletion,
      currentMonthFlextimeSeconds: throughTodayBalance,
    );
  }

  static List<TimesheetRecord> mergeTodayRecords(
    ExtranetDashboardSnapshot snapshot, {
    DateTime? now,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final byId = <String, TimesheetRecord>{};
    final order = <String>[];

    void addCandidate(TimesheetRecord candidate) {
      final existing = byId[candidate.id];
      if (existing == null) {
        byId[candidate.id] = candidate;
        order.add(candidate.id);
        return;
      }
      // Prefer a closed punch or one with finalized duration over a stale open interval.
      if (existing.isOpenInterval && !candidate.isOpenInterval) {
        byId[candidate.id] = candidate;
      }
    }

    for (final record in snapshot.todayRecords) {
      addCandidate(record);
    }
    for (final record in snapshot.periodRecords) {
      final date = record.date;
      if (date == null || !ZurichTime.isSameZurichDay(date, referenceNow)) {
        continue;
      }
      addCandidate(record);
    }

    return [for (final id in order) byId[id]!];
  }

  static List<MonthlyCompletion> visibleMonthlyCompletions(
    List<MonthlyCompletion> completions, {
    DateTime? now,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final zNow = ZurichTime.toZurich(referenceNow);
    final monthStart = ZurichTime.wallClockToUtc(zNow.year, zNow.month, 1);
    final monthEnd = ZurichTime.addZurichMonths(monthStart, 1);

    final filtered = completions
        .where((c) => c.affectingDate != null && c.affectingDate!.isBefore(monthEnd))
        .toList();
    filtered.sort((a, b) {
      final da = a.affectingDate ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.affectingDate ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      return db.compareTo(da);
    });
    return filtered;
  }

  // MARK: - Helpers

  static List<T> _decodeList<T>(
    dynamic json,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (json is! List<dynamic>) {
      throw const HttpError.decodingFailed('Expected JSON array.');
    }
    return json.whereType<Map<String, dynamic>>().map(fromJson).toList();
  }

  Future<_SectionResult<T>> _capture<T>(Future<T> Function() work) async {
    try {
      return _SectionResult<T>(value: await work());
    } catch (e) {
      return _SectionResult<T>(error: e);
    }
  }

  Future<_SectionResult<T>?> _captureOptional<T>(
    bool enabled,
    Future<T> Function() work,
  ) async {
    if (!enabled) return null;
    return _capture(work);
  }

  T _resolveSection<T>(
    _SectionResult<T>? result, {
    required T fallback,
    required String label,
    required List<String> warnings,
  }) {
    if (result?.error != null && !_isForbidden(result!.error!)) {
      warnings.add('$label: ${result.error}');
    }
    return result?.value ?? fallback;
  }

  T? _resolveNullableSection<T>(
    _SectionResult<T>? result, {
    required String label,
    required List<String> warnings,
  }) {
    if (result?.error != null && !_isForbidden(result!.error!)) {
      warnings.add('$label: ${result.error}');
    }
    return result?.value;
  }

  Object? _firstAuthError(List<Object?> errors) {
    for (final error in errors.whereType<Object>()) {
      if (error is HttpError && error.kind == HttpErrorKind.unauthorized) {
        return error;
      }
      if (error is ExtranetAuthError &&
          error.kind == ExtranetAuthErrorKind.missingRefreshToken) {
        return error;
      }
    }
    return null;
  }

  Object? _firstCancellationError(List<Object?> errors) {
    for (final error in errors.whereType<Object>()) {
      if (error is HttpError && error.kind == HttpErrorKind.cancelled) {
        return error;
      }
    }
    return null;
  }

  bool _isForbidden(Object error) =>
      error is HttpError && error.kind == HttpErrorKind.forbidden;
}
