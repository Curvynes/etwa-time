import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';

/// Top-level school tabs inside [GradesView].
enum GradesSectionTab {
  berufsschule,
  bbc,
  bms;

  String get id => name;

  SchoolGradeCategory get schoolCategory {
    switch (this) {
      case GradesSectionTab.berufsschule:
        return SchoolGradeCategory.berufsschule;
      case GradesSectionTab.bbc:
        return SchoolGradeCategory.bbc;
      case GradesSectionTab.bms:
        return SchoolGradeCategory.bms;
    }
  }

  String title(L10n l10n) {
    switch (this) {
      case GradesSectionTab.berufsschule:
        return l10n.segBerufsschule;
      case GradesSectionTab.bbc:
        return l10n.segBbcGrades;
      case GradesSectionTab.bms:
        return l10n.segBMS;
    }
  }
}

/// Unified subject summary card model across Berufsschule, Bbc, and BMS tabs.
class SubjectCardItem {
  const SubjectCardItem({
    required this.subjectName,
    required this.grades,
    required this.exactAverage,
    required this.roundedAverage,
    required this.displayGrade,
    required this.isPassing,
    required this.usedDefaultEqualWeights,
  });

  final String subjectName;
  final List<ExtranetGrade> grades;
  final double exactAverage;
  final double roundedAverage;
  final double displayGrade;
  final bool isPassing;
  final bool usedDefaultEqualWeights;

  String get id => subjectName;
}

/// Per-school summary metrics for Berufsschule and Bbc hero cards.
class SchoolTabSummary {
  const SchoolTabSummary({
    required this.subjects,
    this.overallAverage,
    required this.gradeCount,
    required this.passingCount,
    required this.failingCount,
  });

  final List<SubjectCardItem> subjects;
  final double? overallAverage;
  final int gradeCount;
  final int passingCount;
  final int failingCount;
}

/// View-model driving [GradesView] and [GradeCalculatorView].
class GradesViewModel {
  const GradesViewModel(this.store);

  final AppStore store;

  L10n get l10n => L10n(store.preferences.language);

  bool get usesTamForBms => store.preferences.useTamGradesForBms;
  bool get usesTamForBerufsschule => store.preferences.useTamGradesForBerufsschule;

  String bmsSourceBadge(AppLanguage language) {
    final isDe = language == AppLanguage.german;
    return usesTamForBms
        ? (isDe ? 'TAM · Experimentell' : 'TAM · Experimental')
        : 'Extranet';
  }

  String berufsschuleSourceBadge(AppLanguage language) {
    final isDe = language == AppLanguage.german;
    return usesTamForBerufsschule
        ? (isDe
            ? 'TAM · Experimentell · ICT / ABU'
            : 'TAM · Experimental · ICT / ABU')
        : 'Extranet · ICT / ABU';
  }

  List<GradesSectionTab> get visibleTabs => store.preferences.showBMSTab
      ? const [
          GradesSectionTab.berufsschule,
          GradesSectionTab.bbc,
          GradesSectionTab.bms,
        ]
      : const [
          GradesSectionTab.berufsschule,
          GradesSectionTab.bbc,
        ];

  /// Combines synced Extranet grades, TAM imported grades, and user-entered manual grades, newest first.
  List<ExtranetGrade> get combinedGrades => store.combinedGrades;

  List<String> get distinctSubjectNames =>
      BMSPromotionEvaluator.distinctSubjectNames(combinedGrades);

  SchoolTabSummary get berufsschuleSummary {
    final result = BerufsschuleGradeEvaluator.evaluate(
      grades: combinedGrades,
      includedSubjects: store.preferences.berufsschuleIncludedSubjects.toSet(),
      excludedSubjects: store.preferences.berufsschuleExcludedSubjects.toSet(),
      customWeightsByGradeID: store.preferences.customWeightsByGradeID,
    );
    return SchoolTabSummary(
      subjects: _cardItems(result.subjects),
      overallAverage: result.overallAverage,
      gradeCount: result.gradeCount,
      passingCount: result.passingCount,
      failingCount: result.failingCount,
    );
  }

  Set<String> get activeBerufsschuleSubjectSet =>
      BerufsschuleGradeEvaluator.resolvedSubjectNames(
        grades: combinedGrades,
        includedSubjects: store.preferences.berufsschuleIncludedSubjects.toSet(),
        excludedSubjects: store.preferences.berufsschuleExcludedSubjects.toSet(),
      );

  SchoolCategoryEvaluationResult get bbcEvaluation =>
      BBCGradeEvaluator.evaluate(
        grades: combinedGrades,
        includedSubjects: store.preferences.bbcIncludedSubjects.toSet(),
        excludedSubjects: store.preferences.bbcExcludedSubjects.toSet(),
        customWeightsByGradeID: store.preferences.customWeightsByGradeID,
      );

  SchoolTabSummary get bbcSummary {
    final result = bbcEvaluation;
    return SchoolTabSummary(
      subjects: _cardItems(result.subjects),
      overallAverage: result.overallAverage,
      gradeCount: result.gradeCount,
      passingCount: result.passingCount,
      failingCount: result.failingCount,
    );
  }

  Set<String> get activeBBCSubjectSet =>
      BBCGradeEvaluator.resolvedSubjectNames(
        grades: combinedGrades,
        includedSubjects: store.preferences.bbcIncludedSubjects.toSet(),
        excludedSubjects: store.preferences.bbcExcludedSubjects.toSet(),
      );

  BMSPromotionResult get bmsEvaluation => store.bmsPromotionResult;

  Set<String> get activeBMSSubjectSet =>
      BMSPromotionEvaluator.resolvedBMSSubjectNames(
        grades: combinedGrades,
        includedSubjects: store.preferences.bmsIncludedSubjects.toSet(),
        excludedSubjects: store.preferences.bmsExcludedSubjects.toSet(),
      );

  List<SubjectCardItem> subjectItems(
    GradesSectionTab tab, {
    required String searchQuery,
  }) {
    final List<SubjectCardItem> items;
    switch (tab) {
      case GradesSectionTab.berufsschule:
        items = berufsschuleSummary.subjects;
      case GradesSectionTab.bbc:
        items = bbcSummary.subjects;
      case GradesSectionTab.bms:
        items = bmsEvaluation.subjects
            .map(
              (s) => SubjectCardItem(
                subjectName: s.subjectName,
                grades: s.grades,
                exactAverage: s.exactAverage,
                roundedAverage: s.roundedAverage,
                displayGrade: s.effectiveGrade,
                isPassing: s.isPassing,
                usedDefaultEqualWeights: s.usedDefaultEqualWeights,
              ),
            )
            .toList();
    }

    final trimmed = searchQuery.trim().toLowerCase();
    if (trimmed.isEmpty) return items;

    return items.where((subject) {
      if (subject.subjectName.toLowerCase().contains(trimmed)) return true;
      return subject.grades.any(
        (g) =>
            (g.comment ?? '').toLowerCase().contains(trimmed) ||
            (g.semester ?? '').toLowerCase().contains(trimmed),
      );
    }).toList();
  }

  List<MoodleCourseGrade> get moodleCourseGrades {
    return (store.moodleSnapshot?.courseGrades ?? const <MoodleCourseGrade>[])
        .where((g) {
      final text = (g.grade ?? '').trim();
      return text.isNotEmpty && text != '-';
    }).toList();
  }

  String? effectiveWeightLabel(ExtranetGrade grade) {
    final custom = store.preferences.customWeightsByGradeID[grade.id];
    if (custom != null) {
      final parsed = GradeWeight.parse(custom);
      if (parsed != null) {
        return GradeWeight.format(parsed, rawDisplay: custom);
      }
    }
    final weight = grade.weight;
    if (weight != null && weight > 0) {
      return GradeWeight.format(weight, rawDisplay: grade.weightDisplay);
    }
    return null;
  }

  static List<SubjectCardItem> _cardItems(List<SubjectAverageSummary> subjects) {
    return subjects
        .map(
          (s) => SubjectCardItem(
            subjectName: s.subjectName,
            grades: s.grades,
            exactAverage: s.exactAverage,
            roundedAverage: s.roundedAverage,
            displayGrade: s.exactAverage,
            isPassing: s.isPassing,
            usedDefaultEqualWeights: s.usedDefaultEqualWeights,
          ),
        )
        .toList();
  }
}
