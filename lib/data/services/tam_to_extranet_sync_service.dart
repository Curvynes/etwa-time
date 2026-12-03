import '../../domain/domain.dart';

enum TamSyncUncertainty {
  unclearCategory,
  missingWeight,
  invalidGrade,
}

class ExtranetModuleTarget {
  const ExtranetModuleTarget({
    required this.moduleId,
    required this.moduleName,
    this.moduleNumber,
    this.gradeBookId,
    this.gradeBookName,
  });

  final String moduleId;
  final String moduleName;
  final String? moduleNumber;
  final String? gradeBookId;
  final String? gradeBookName;
}

class TamGradeManualOverride {
  const TamGradeManualOverride({
    this.target,
    this.customModuleName,
    this.weight,
    this.weightDisplay,
    this.grade,
    this.comment,
    this.createdAt,
    this.semester,
  });

  final ExtranetModuleTarget? target;
  final String? customModuleName;
  final double? weight;
  final String? weightDisplay;
  final double? grade;
  final String? comment;
  final DateTime? createdAt;
  final String? semester;
}

class TamSyncCandidate {
  const TamSyncCandidate({
    required this.tamGrade,
    required this.subjectName,
    required this.target,
    required this.resolvedWeight,
    required this.uncertainties,
  });

  final ExtranetGrade tamGrade;
  final String subjectName;
  final ExtranetModuleTarget? target;
  final double? resolvedWeight;
  final List<TamSyncUncertainty> uncertainties;

  bool get isReady => uncertainties.isEmpty && target != null && resolvedWeight != null;
}

class TamSyncExistingMatch {
  const TamSyncExistingMatch({
    required this.tamGrade,
    required this.extranetGrade,
    required this.subjectName,
  });

  final ExtranetGrade tamGrade;
  final ExtranetGrade extranetGrade;
  final String subjectName;
}

class TamToExtranetPlan {
  const TamToExtranetPlan({
    required this.ready,
    required this.needsManual,
    this.alreadySynced = const [],
    this.availableTargets = const [],
    int? alreadySyncedCount,
  }) : _alreadySyncedCount = alreadySyncedCount;

  final List<TamSyncCandidate> ready;
  final List<TamSyncCandidate> needsManual;
  final List<TamSyncExistingMatch> alreadySynced;
  final List<ExtranetModuleTarget> availableTargets;
  final int? _alreadySyncedCount;

  int get alreadySyncedCount => _alreadySyncedCount ?? alreadySynced.length;

  bool get isEmpty => ready.isEmpty && needsManual.isEmpty;
}

class TamGradeSubmitResult {
  const TamGradeSubmitResult({
    required this.candidate,
    required this.success,
    this.alreadyExists = false,
    this.errorMessage,
  });

  final TamSyncCandidate candidate;
  final bool success;
  final bool alreadyExists;
  final String? errorMessage;
}

/// Compares imported TAM grades against existing Extranet grades/modules and strictly separates
/// already-synced entries (`alreadySynced`), unambiguous entries (`ready`), and uncertain ones
/// (`needsManual`) that require manual entry.
abstract final class TamToExtranetMatcher {
  static TamToExtranetPlan analyze({
    required List<ExtranetGrade> tamGrades,
    required List<ExtranetGrade> extranetGrades,
    required List<ExtranetGradeBook> gradeBooks,
    Map<String, String> customWeights = const {},
    Map<String, TamGradeManualOverride> manualOverrides = const {},
  }) {
    final booksById = _gradeBooksById(gradeBooks);
    final targets = _collectTargets(
      extranetGrades: extranetGrades,
      booksById: booksById,
    );
    final sortedTargets = List<ExtranetModuleTarget>.from(targets)
      ..sort(
        (a, b) => a.moduleName.toLowerCase().compareTo(b.moduleName.toLowerCase()),
      );

    // Build consumable multiset of existing Extranet grades so duplicates are matched 1-to-1.
    final remainingExtranet = List<ExtranetGrade>.from(extranetGrades);
    final alreadySynced = <TamSyncExistingMatch>[];
    final ready = <TamSyncCandidate>[];
    final needsManual = <TamSyncCandidate>[];

    for (final rawTam in tamGrades) {
      final override = manualOverrides[rawTam.id];
      final effectiveModuleName =
          override?.target?.moduleName ??
          ((override?.customModuleName ?? '').trim().isNotEmpty
              ? override!.customModuleName!.trim()
              : rawTam.moduleName);
      final tam = override == null
          ? rawTam
          : rawTam.copyWith(
              grade: override.grade,
              comment: override.comment,
              weight: override.weight,
              weightDisplay: override.weightDisplay,
              moduleName: effectiveModuleName,
              createdAt: override.createdAt,
              semester: override.semester,
            );
      final subjectName = GradeAggregationHelper.subjectName(tam);
      final existingIdx = _findBestExistingMatchIndex(
        tam: tam,
        pool: remainingExtranet,
        booksById: booksById,
        customWeights: customWeights,
      );
      if (existingIdx >= 0) {
        final matched = remainingExtranet.removeAt(existingIdx);
        alreadySynced.add(
          TamSyncExistingMatch(
            tamGrade: tam,
            extranetGrade: matched,
            subjectName: subjectName,
          ),
        );
        continue;
      }

      final uncertainties = <TamSyncUncertainty>[];

      // 1. Validate Swiss grade value strictly (1.0 .. 6.0).
      final validGrade = tam.grade.isFinite && tam.grade >= 1.0 && tam.grade <= 6.0;
      if (!validGrade) {
        uncertainties.add(TamSyncUncertainty.invalidGrade);
      }

      // 2. Match unambiguous Extranet module + gradebook category (or apply user manual fix).
      ExtranetModuleTarget? matchedTarget = override?.target;
      if (matchedTarget == null &&
          (override?.customModuleName ?? '').trim().isNotEmpty) {
        final customName = override!.customModuleName!.trim();
        matchedTarget = ExtranetModuleTarget(
          moduleId: 'custom:$customName',
          moduleName: customName,
          moduleNumber: GradeAggregationHelper.extractModuleNumber(customName),
        );
      }
      matchedTarget ??= _matchUniqueTarget(tam: tam, targets: targets);
      if (matchedTarget == null) {
        uncertainties.add(TamSyncUncertainty.unclearCategory);
      }

      // 3. Validate explicit positive weight (manual override, custom override, or parsed weight).
      double? resolvedWeight =
          (override?.weight != null &&
                  override!.weight!.isFinite &&
                  override.weight! > 0)
              ? override.weight
              : null;
      if (resolvedWeight == null &&
          (override?.weightDisplay ?? '').trim().isNotEmpty) {
        resolvedWeight = GradeWeight.parse(override!.weightDisplay!.trim());
      }
      resolvedWeight ??= _resolveWeight(tam, customWeights: customWeights);
      if (resolvedWeight == null || !resolvedWeight.isFinite || resolvedWeight <= 0) {
        uncertainties.add(TamSyncUncertainty.missingWeight);
        resolvedWeight = null;
      }

      final candidate = TamSyncCandidate(
        tamGrade: tam,
        subjectName: subjectName,
        target: matchedTarget,
        resolvedWeight: resolvedWeight,
        uncertainties: uncertainties,
      );

      if (candidate.isReady) {
        ready.add(candidate);
      } else {
        needsManual.add(candidate);
      }
    }

    return TamToExtranetPlan(
      ready: ready,
      needsManual: needsManual,
      alreadySynced: alreadySynced,
      availableTargets: sortedTargets,
    );
  }

  /// Checks whether a single TAM grade entry already matches at least one grade currently stored
  /// in the user's Extranet snapshot.
  static bool existsInExtranet({
    required ExtranetGrade tam,
    required List<ExtranetGrade> extranetGrades,
    required List<ExtranetGradeBook> gradeBooks,
    Map<String, String> customWeights = const {},
  }) {
    if (extranetGrades.isEmpty) return false;
    final booksById = _gradeBooksById(gradeBooks);
    return _findBestExistingMatchIndex(
          tam: tam,
          pool: extranetGrades,
          booksById: booksById,
          customWeights: customWeights,
        ) >=
        0;
  }

  static Map<String, String> _gradeBooksById(List<ExtranetGradeBook> gradeBooks) {
    final booksById = <String, String>{};
    for (final b in gradeBooks) {
      final name = b.name?.trim();
      if (name != null && name.isNotEmpty) {
        booksById[b.id] = name;
      }
    }
    return booksById;
  }

  static List<ExtranetModuleTarget> _collectTargets({
    required List<ExtranetGrade> extranetGrades,
    required Map<String, String> booksById,
  }) {
    final seenKeys = <String>{};
    final out = <ExtranetModuleTarget>[];
    for (final g in extranetGrades) {
      if (g.moduleID.trim().isEmpty) continue;
      final gbId = g.gradeBookID?.trim();
      final key = '${g.moduleID}|${gbId ?? ''}';
      if (!seenKeys.add(key)) continue;

      final modName = GradeAggregationHelper.subjectName(g);
      final gbName = gbId != null ? (booksById[gbId] ?? g.institutionName) : g.institutionName;
      out.add(
        ExtranetModuleTarget(
          moduleId: g.moduleID,
          moduleName: modName,
          moduleNumber: GradeAggregationHelper.extractModuleNumber(modName),
          gradeBookId: gbId,
          gradeBookName: gbName,
        ),
      );
    }
    return out;
  }

  static ExtranetModuleTarget? _matchUniqueTarget({
    required ExtranetGrade tam,
    required List<ExtranetModuleTarget> targets,
  }) {
    if (targets.isEmpty) return null;

    final subject = GradeAggregationHelper.subjectName(tam);
    final modNum = GradeAggregationHelper.extractModuleNumber(subject);
    if (modNum != null) {
      final numMatches = targets.where((t) => t.moduleNumber == modNum).toList();
      if (numMatches.length == 1) return numMatches.first;
      if (numMatches.length > 1) return _narrowByInstitution(tam, numMatches);
    }

    final normSubject = _canonicalSubjectKey(subject);
    if (normSubject.isEmpty) return null;

    final exactMatches = targets
        .where((t) => _canonicalSubjectKey(t.moduleName) == normSubject)
        .toList();
    if (exactMatches.length == 1) return exactMatches.first;
    if (exactMatches.length > 1) return _narrowByInstitution(tam, exactMatches);

    return null;
  }

  static ExtranetModuleTarget? _narrowByInstitution(
    ExtranetGrade tam,
    List<ExtranetModuleTarget> candidates,
  ) {
    final inst = (tam.institutionName ?? '').toLowerCase();
    final wantsBms = inst.contains('bms');
    final wantsVoc = inst.contains('berufsschule');
    if (!wantsBms && !wantsVoc) return null;

    final narrowed = candidates.where((t) {
      final book = (t.gradeBookName ?? '').toLowerCase();
      if (wantsBms) return book.contains('bms');
      if (wantsVoc) {
        return book.contains('berufsschule') || book.contains('bf') || book.contains('bb');
      }
      return false;
    }).toList();

    return narrowed.length == 1 ? narrowed.first : null;
  }

  static int _findBestExistingMatchIndex({
    required ExtranetGrade tam,
    required List<ExtranetGrade> pool,
    required Map<String, String> booksById,
    required Map<String, String> customWeights,
  }) {
    final tamName = GradeAggregationHelper.subjectName(tam);
    final tamNum = GradeAggregationHelper.extractModuleNumber(tamName);
    final tamKey = _canonicalSubjectKey(tamName);
    final tamSchool = _schoolKind(tam.institutionName);
    final tamWeight = _resolveWeight(tam, customWeights: customWeights);
    final tamComment = _normalizeName(tam.comment ?? '');
    final tamSemester = (tam.semester ?? '').trim().toLowerCase();

    var bestIdx = -1;
    var bestScore = -1;

    for (var i = 0; i < pool.length; i++) {
      final ex = pool[i];
      if ((tam.grade - ex.grade).abs() > 0.05) continue;

      final exName = GradeAggregationHelper.subjectName(ex);
      final exNum = GradeAggregationHelper.extractModuleNumber(exName);
      final exKey = _canonicalSubjectKey(exName);
      final subjectMatches = (tamNum != null && exNum != null)
          ? tamNum == exNum
          : (tamKey.isNotEmpty && tamKey == exKey);
      if (!subjectMatches) continue;

      final exBookName = ex.gradeBookID != null ? booksById[ex.gradeBookID!] : null;
      final exSchool = _schoolKind('${ex.institutionName ?? ''} ${exBookName ?? ''}');
      if (tamSchool != null && exSchool != null && tamSchool != exSchool) {
        continue;
      }

      var score = 1;
      final exComment = _normalizeName(ex.comment ?? '');
      if (tamComment.isNotEmpty && exComment.isNotEmpty) {
        if (tamComment == exComment) {
          score += 4;
        } else if (exComment.contains(tamComment) || tamComment.contains(exComment)) {
          score += 2;
        }
      }

      final exWeight = _resolveWeight(ex, customWeights: customWeights);
      if (tamWeight != null && exWeight != null && (tamWeight - exWeight).abs() <= 0.02) {
        score += 2;
      }

      final exSemester = (ex.semester ?? '').trim().toLowerCase();
      if (tamSemester.isNotEmpty && exSemester.isNotEmpty && tamSemester == exSemester) {
        score += 1;
      }

      final tamDate = tam.createdAt;
      final exDate = ex.createdAt;
      if (tamDate != null && exDate != null) {
        final sameCalendarDay = tamDate.year == exDate.year &&
            tamDate.month == exDate.month &&
            tamDate.day == exDate.day;
        if (sameCalendarDay) {
          score += 3;
        } else {
          final diffSecs = exDate.difference(tamDate).inSeconds;
          if (diffSecs >= -86400 && diffSecs <= 180 * 86400) {
            score += 2;
          }
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  static double? _resolveWeight(
    ExtranetGrade grade, {
    required Map<String, String> customWeights,
  }) {
    double? resolved;
    final customRaw = customWeights[grade.id];
    if (customRaw != null) {
      resolved = GradeWeight.parse(customRaw);
    }
    if (resolved == null && grade.weight != null && grade.weight! > 0) {
      resolved = grade.weight;
    }
    if (resolved == null && grade.weightDisplay != null) {
      resolved = GradeWeight.parse(grade.weightDisplay!);
    }
    if (resolved == null || !resolved.isFinite || resolved <= 0) {
      return null;
    }
    return resolved;
  }

  static String? _schoolKind(String? raw) {
    final lower = (raw ?? '').toLowerCase();
    if (lower.contains('bms')) return 'bms';
    if (lower.contains('berufsschule') ||
        lower.contains('bb') ||
        lower.contains('bf')) {
      return 'vocational';
    }
    return null;
  }

  static String _canonicalSubjectKey(String raw) {
    return _normalizeName(TAMSubjectNormalizer.canonicalSubject(raw));
  }

  static String _normalizeName(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9äöü]+'), ' ')
        .trim();
  }
}
