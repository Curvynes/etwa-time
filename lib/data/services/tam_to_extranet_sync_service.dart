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

class TamToExtranetPlan {
  const TamToExtranetPlan({
    required this.ready,
    required this.needsManual,
    required this.alreadySyncedCount,
  });

  final List<TamSyncCandidate> ready;
  final List<TamSyncCandidate> needsManual;
  final int alreadySyncedCount;

  bool get isEmpty => ready.isEmpty && needsManual.isEmpty;
}

class TamGradeSubmitResult {
  const TamGradeSubmitResult({
    required this.candidate,
    required this.success,
    this.errorMessage,
  });

  final TamSyncCandidate candidate;
  final bool success;
  final String? errorMessage;
}

/// Compares imported TAM grades against existing Extranet grades/modules and strictly separates
/// unambiguous entries (`ready`) from uncertain ones (`needsManual`) that require manual entry.
abstract final class TamToExtranetMatcher {
  static TamToExtranetPlan analyze({
    required List<ExtranetGrade> tamGrades,
    required List<ExtranetGrade> extranetGrades,
    required List<ExtranetGradeBook> gradeBooks,
    Map<String, String> customWeights = const {},
  }) {
    final targets = _collectTargets(
      extranetGrades: extranetGrades,
      gradeBooks: gradeBooks,
    );

    // Build consumable multiset of existing Extranet grade signatures to avoid duplicates.
    final remainingExtranet = List<ExtranetGrade>.from(extranetGrades);
    var alreadySynced = 0;
    final ready = <TamSyncCandidate>[];
    final needsManual = <TamSyncCandidate>[];

    for (final tam in tamGrades) {
      final subjectName = GradeAggregationHelper.subjectName(tam);
      final existingIdx = remainingExtranet.indexWhere(
        (ex) => _isSameGradeEntry(tam: tam, ex: ex),
      );
      if (existingIdx >= 0) {
        remainingExtranet.removeAt(existingIdx);
        alreadySynced++;
        continue;
      }

      final uncertainties = <TamSyncUncertainty>[];

      // 1. Validate Swiss grade value strictly (1.0 .. 6.0).
      final validGrade = tam.grade.isFinite && tam.grade >= 1.0 && tam.grade <= 6.0;
      if (!validGrade) {
        uncertainties.add(TamSyncUncertainty.invalidGrade);
      }

      // 2. Match unambiguous Extranet module + gradebook category.
      final matchedTarget = _matchUniqueTarget(tam: tam, targets: targets);
      if (matchedTarget == null) {
        uncertainties.add(TamSyncUncertainty.unclearCategory);
      }

      // 3. Validate explicit positive weight (custom override or parsed weight).
      double? resolvedWeight;
      final customRaw = customWeights[tam.id];
      if (customRaw != null) {
        resolvedWeight = GradeWeight.parse(customRaw);
      }
      if (resolvedWeight == null && tam.weight != null && tam.weight! > 0) {
        resolvedWeight = tam.weight;
      }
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
      alreadySyncedCount: alreadySynced,
    );
  }

  static List<ExtranetModuleTarget> _collectTargets({
    required List<ExtranetGrade> extranetGrades,
    required List<ExtranetGradeBook> gradeBooks,
  }) {
    final booksById = <String, String>{};
    for (final b in gradeBooks) {
      final name = b.name?.trim();
      if (name != null && name.isNotEmpty) {
        booksById[b.id] = name;
      }
    }

    final seenKeys = <String>{};
    final out = <ExtranetModuleTarget>[];
    for (final g in extranetGrades) {
      if (g.moduleID.trim().isEmpty) continue;
      final gbId = g.gradeBookID?.trim();
      final key = '${g.moduleID}|${gbId ?? ''}';
      if (!seenKeys.add(key)) continue;

      final modName = GradeAggregationHelper.subjectName(g);
      final gbName = gbId != null ? booksById[gbId] : g.institutionName;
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

    final normSubject = _normalizeName(subject);
    if (normSubject.isEmpty) return null;

    final exactMatches = targets
        .where((t) => _normalizeName(t.moduleName) == normSubject)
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

  static bool _isSameGradeEntry({
    required ExtranetGrade tam,
    required ExtranetGrade ex,
  }) {
    if ((tam.grade - ex.grade).abs() > 0.05) return false;
    final tamName = GradeAggregationHelper.subjectName(tam);
    final exName = GradeAggregationHelper.subjectName(ex);
    final tamNum = GradeAggregationHelper.extractModuleNumber(tamName);
    final exNum = GradeAggregationHelper.extractModuleNumber(exName);
    if (tamNum != null && exNum != null) {
      return tamNum == exNum;
    }
    return _normalizeName(tamName) == _normalizeName(exName);
  }

  static String _normalizeName(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9äöü]+'), ' ')
        .trim();
  }
}
