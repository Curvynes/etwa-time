import '../../core/app_strings.dart';
import '../models/extranet_models.dart';

// MARK: - Swiss Grade Weight Parsing & Formatting

abstract final class GradeWeight {
  /// Parses integers (`"1"`), decimals (`"0.5"`, `"0,25"`), percentages (`"25%"`),
  /// or fractions (`"1/20"`, `"1/3"`).
  static double? parse(String raw) {
    final trimmed = raw.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;

    if (trimmed.endsWith('%')) {
      final inner = trimmed.substring(0, trimmed.length - 1).trim();
      final value = double.tryParse(inner);
      if (value == null || !value.isFinite || value <= 0) return null;
      return value / 100.0;
    }

    if (trimmed.contains('/')) {
      final parts = trimmed.split('/');
      if (parts.length != 2) return null;
      final numerator = double.tryParse(parts[0].trim());
      final denominator = double.tryParse(parts[1].trim());
      if (numerator == null ||
          denominator == null ||
          !numerator.isFinite ||
          !denominator.isFinite ||
          denominator <= 0) {
        return null;
      }
      final result = numerator / denominator;
      return (result.isFinite && result > 0) ? result : null;
    }

    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite || value <= 0) return null;
    return value;
  }

  /// Formats a numeric weight cleanly as integer, decimal, or fraction (`"1"`, `"0.5"`, `"1/20"`).
  static String format(double value, {String? rawDisplay}) {
    final trimmedDisplay = rawDisplay?.trim();
    if (trimmedDisplay != null &&
        trimmedDisplay.isNotEmpty &&
        parse(trimmedDisplay) != null) {
      return trimmedDisplay;
    }

    if (!value.isFinite || value <= 0) return '1';

    // Preserve clean reduced fractions (e.g. 1/3, 2/3, 1/6, 1/8, 1/20, 3/20)
    // while keeping clean decimals (0.5, 0.25, 0.75, 0.1, 0.2, 0.4, 0.6, 0.8) in decimal form.
    const knownDenominators = [2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25];
    const decimalPreferredDenominators = {2, 4, 5, 10};

    if (value < 1.0) {
      for (final denom in knownDenominators) {
        final n = (value * denom).round();
        if (n < 1 || n >= denom || gcd(n, denom) != 1) continue;
        if ((value - (n / denom)).abs() < 0.0005) {
          if (decimalPreferredDenominators.contains(denom)) {
            break;
          }
          return '$n/$denom';
        }
      }
    }

    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.0005 && rounded < 1073741823.0) {
      return rounded.toInt().toString();
    }

    return value
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static int gcd(int a, int b) {
    var x = a.abs();
    var y = b.abs();
    while (y != 0) {
      final remainder = x % y;
      x = y;
      y = remainder;
    }
    return x < 1 ? 1 : x;
  }
}

// MARK: - Strict Grade Weighting

class GradeWeightingSummary {
  const GradeWeightingSummary({
    required this.weightedAverage,
    required this.gradeCount,
    required this.basisExplanation,
  });

  final double? weightedAverage;
  final int gradeCount;
  final String basisExplanation;

  /// Computes a weighted average ONLY when every grade in the scope carries an explicit positive weight
  /// (from the API or user-specified local weight overrides). Never invents equal weights.
  static GradeWeightingSummary evaluate(
    List<ExtranetGrade> grades, {
    Map<String, String> customWeights = const {},
  }) {
    if (grades.isEmpty) {
      return const GradeWeightingSummary(
        weightedAverage: null,
        gradeCount: 0,
        basisExplanation: 'No grades available.',
      );
    }

    final validEntries = <(double grade, double weight)>[];
    for (final grade
        in ImportedGradeWeights.resolved(grades, customWeights: customWeights)) {
      final rawCustom = customWeights[grade.id];
      if (rawCustom != null) {
        final parsedCustom = GradeWeight.parse(rawCustom);
        if (parsedCustom != null) {
          validEntries.add((grade.grade, parsedCustom));
          continue;
        }
      }
      final w = grade.weight;
      if (w != null && w > 0) {
        validEntries.add((grade.grade, w));
      }
    }

    if (validEntries.length != grades.length) {
      return GradeWeightingSummary(
        weightedAverage: null,
        gradeCount: grades.length,
        basisExplanation:
            'Average hidden: weighting rules missing for some grades.',
      );
    }

    var totalWeight = 0.0;
    var weightedSum = 0.0;
    for (final (g, w) in validEntries) {
      totalWeight += w;
      weightedSum += g * w;
    }
    if (totalWeight <= 0) {
      return GradeWeightingSummary(
        weightedAverage: null,
        gradeCount: grades.length,
        basisExplanation: 'Average unavailable: total weight is zero.',
      );
    }

    return GradeWeightingSummary(
      weightedAverage: weightedSum / totalWeight,
      gradeCount: grades.length,
      basisExplanation: 'Weighted across ${grades.length} grades.',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GradeWeightingSummary &&
          runtimeType == other.runtimeType &&
          weightedAverage == other.weightedAverage &&
          gradeCount == other.gradeCount &&
          basisExplanation == other.basisExplanation;

  @override
  int get hashCode =>
      Object.hash(weightedAverage, gradeCount, basisExplanation);
}

// MARK: - Grade Calculator

class WeightedGradeInput {
  WeightedGradeInput({
    String? id,
    this.label = '',
    this.gradeText = '',
    this.weightText = '1',
  }) : id = id ?? 'wgi-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  String label;
  String gradeText;
  String weightText;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WeightedGradeInput &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          label == other.label &&
          gradeText == other.gradeText &&
          weightText == other.weightText;

  @override
  int get hashCode => Object.hash(id, label, gradeText, weightText);
}

enum RequiredGradeOutcomeKind {
  needed,
  alreadySecured,
  impossible,
}

class RequiredGradeOutcome {
  const RequiredGradeOutcome._(this.kind, this.value);

  const RequiredGradeOutcome.needed(double value)
      : this._(RequiredGradeOutcomeKind.needed, value);

  const RequiredGradeOutcome.alreadySecured(double value)
      : this._(RequiredGradeOutcomeKind.alreadySecured, value);

  const RequiredGradeOutcome.impossible(double value)
      : this._(RequiredGradeOutcomeKind.impossible, value);

  final RequiredGradeOutcomeKind kind;
  final double value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RequiredGradeOutcome &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          value == other.value;

  @override
  int get hashCode => Object.hash(kind, value);
}

abstract final class GradeCalculator {
  /// Swiss BMV half-grade rounding (`0.5` steps, midpoint rounds away from zero).
  static double roundToHalfGrade(double value) {
    if (!value.isFinite) return value;
    // Dart's `double.round()` rounds halfway away from zero!
    return (value * 2.0).round() / 2.0;
  }

  static double? weightedAverage(List<(double grade, double weight)> entries) {
    var totalWeight = 0.0;
    var sum = 0.0;
    for (final (grade, weight) in entries) {
      if (weight.isFinite &&
          weight > 0 &&
          grade.isFinite &&
          grade >= 1.0 &&
          grade <= 6.0) {
        totalWeight += weight;
        sum += grade * weight;
      }
    }
    if (!totalWeight.isFinite || totalWeight <= 0 || !sum.isFinite) {
      return null;
    }
    return sum / totalWeight;
  }

  /// Solves: `(sum(g_i * w_i) + x * w_next) / (sum(w_i) + w_next) = targetAverage`.
  static RequiredGradeOutcome? requiredGrade({
    required List<(double grade, double weight)> currentEntries,
    required double targetAverage,
    required double nextWeight,
  }) {
    if (!nextWeight.isFinite ||
        nextWeight <= 0 ||
        !targetAverage.isFinite ||
        targetAverage < 1.0 ||
        targetAverage > 6.0) {
      return null;
    }

    var currentWeight = 0.0;
    var currentWeightedSum = 0.0;
    for (final (grade, weight) in currentEntries) {
      if (weight.isFinite && weight > 0 && grade.isFinite) {
        currentWeight += weight;
        currentWeightedSum += grade * weight;
      }
    }

    final totalWeight = currentWeight + nextWeight;
    if (!currentWeight.isFinite ||
        !currentWeightedSum.isFinite ||
        !totalWeight.isFinite) {
      return null;
    }

    final required =
        (targetAverage * totalWeight - currentWeightedSum) / nextWeight;
    if (!required.isFinite) return null;

    if (required <= 1.0) {
      return RequiredGradeOutcome.alreadySecured(
        required > 1.0 ? required : 1.0,
      );
    }
    if (required > 6.0) {
      return RequiredGradeOutcome.impossible(required);
    }
    return RequiredGradeOutcome.needed(required);
  }
}

// MARK: - BMS Semester Promotion Evaluator

class BMSSubjectAverage {
  const BMSSubjectAverage({
    required this.subjectName,
    required this.grades,
    required this.exactAverage,
    required this.roundedAverage,
    required this.effectiveGrade,
    required this.usedDefaultEqualWeights,
  });

  final String subjectName;
  final List<ExtranetGrade> grades;
  final double exactAverage;
  final double roundedAverage;
  final double effectiveGrade;
  final bool usedDefaultEqualWeights;

  String get id => subjectName;

  double get deficit => effectiveGrade < 4.0 ? (4.0 - effectiveGrade) : 0.0;

  bool get isPassing => effectiveGrade >= 4.0 - 1e-9;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BMSSubjectAverage &&
          runtimeType == other.runtimeType &&
          subjectName == other.subjectName &&
          _listEquals(grades, other.grades) &&
          exactAverage == other.exactAverage &&
          roundedAverage == other.roundedAverage &&
          effectiveGrade == other.effectiveGrade &&
          usedDefaultEqualWeights == other.usedDefaultEqualWeights;

  @override
  int get hashCode => Object.hash(
        subjectName,
        Object.hashAll(grades),
        exactAverage,
        roundedAverage,
        effectiveGrade,
        usedDefaultEqualWeights,
      );
}

class BMSPromotionResult {
  const BMSPromotionResult({
    required this.subjects,
    required this.overallAverage,
    required this.countBelowFour,
    required this.deficitSum,
    required this.meetsAverageCriterion,
    required this.meetsCountCriterion,
    required this.meetsDeficitCriterion,
    required this.isPassed,
  });

  final List<BMSSubjectAverage> subjects;
  final double overallAverage;
  final int countBelowFour;
  final double deficitSum;
  final bool meetsAverageCriterion;
  final bool meetsCountCriterion;
  final bool meetsDeficitCriterion;
  final bool isPassed;

  static const BMSPromotionResult empty = BMSPromotionResult(
    subjects: [],
    overallAverage: 0,
    countBelowFour: 0,
    deficitSum: 0,
    meetsAverageCriterion: false,
    meetsCountCriterion: false,
    meetsDeficitCriterion: false,
    isPassed: false,
  );

  /// Evaluates Swiss BMS promotion rules:
  /// 1. Overall subject average >= 4.0
  /// 2. At most 2 subjects below 4.0
  /// 3. Total deficit points below 4.0 <= 2.0
  static BMSPromotionResult evaluateSubjectGrades(
    List<(String name, double grade)> subjectGrades,
  ) {
    if (subjectGrades.isEmpty) return empty;
    final synthetic = subjectGrades.map((item) {
      return BMSSubjectAverage(
        subjectName: item.$1,
        grades: const [],
        exactAverage: item.$2,
        roundedAverage: GradeCalculator.roundToHalfGrade(item.$2),
        effectiveGrade: item.$2,
        usedDefaultEqualWeights: false,
      );
    }).toList();
    return evaluateSubjects(synthetic);
  }

  static BMSPromotionResult evaluateSubjects(List<BMSSubjectAverage> subjects) {
    if (subjects.isEmpty) return empty;

    var total = 0.0;
    var belowCount = 0;
    var deficit = 0.0;
    for (final s in subjects) {
      total += s.effectiveGrade;
      if (s.effectiveGrade < 4.0 - 1e-9) {
        belowCount++;
        deficit += 4.0 - s.effectiveGrade;
      }
    }
    final average = total / subjects.length;

    final meetsAvg = average >= 4.0 - 1e-9;
    final meetsCount = belowCount <= 2;
    final meetsDeficit = deficit <= 2.0 + 1e-9;

    final sorted = List<BMSSubjectAverage>.from(subjects)
      ..sort(
        (a, b) => a.subjectName.toLowerCase().compareTo(b.subjectName.toLowerCase()),
      );

    return BMSPromotionResult(
      subjects: sorted,
      overallAverage: average,
      countBelowFour: belowCount,
      deficitSum: deficit,
      meetsAverageCriterion: meetsAvg,
      meetsCountCriterion: meetsCount,
      meetsDeficitCriterion: meetsDeficit,
      isPassed: meetsAvg && meetsCount && meetsDeficit,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BMSPromotionResult &&
          runtimeType == other.runtimeType &&
          _listEquals(subjects, other.subjects) &&
          overallAverage == other.overallAverage &&
          countBelowFour == other.countBelowFour &&
          deficitSum == other.deficitSum &&
          meetsAverageCriterion == other.meetsAverageCriterion &&
          meetsCountCriterion == other.meetsCountCriterion &&
          meetsDeficitCriterion == other.meetsDeficitCriterion &&
          isPassed == other.isPassed;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(subjects),
        overallAverage,
        countBelowFour,
        deficitSum,
        meetsAverageCriterion,
        meetsCountCriterion,
        meetsDeficitCriterion,
        isPassed,
      );
}

abstract final class BMSPromotionEvaluator {
  static const List<String> _bmsSubjectKeywords = [
    'bms',
    'berufsmatur',
    'mathematik',
    'math',
    'französisch',
    'franzoesisch',
    'french',
    'français',
    'francais',
    'deutsch',
    'german',
    'englisch',
    'english',
    'geschichte',
    'history',
    'politik',
    'wirtschaft',
    'recht',
    'volkswirtschaft',
    'betriebswirtschaft',
    'finanz',
    'rechnungswesen',
    'physik',
    'chemie',
    'naturwissenschaft',
    'technik',
    'umwelt',
    'idpa',
    'interdisziplin',
  ];

  static bool isLikelyBMSSubject(String name, {String? institutionName}) {
    final inst = (institutionName ?? '').toLowerCase();
    if (inst.isNotEmpty) {
      if (inst.contains('bms') || inst.contains('berufsmatur')) {
        return true;
      }
      if (inst.contains('bbc') ||
          inst.contains('ük') ||
          inst.contains('uek') ||
          inst.contains('berufsschule') ||
          inst.contains('berufsfachschule')) {
        return false;
      }
    }
    final combined = '$name $inst'.toLowerCase();
    return _bmsSubjectKeywords.any(combined.contains);
  }

  static List<String> distinctSubjectNames(List<ExtranetGrade> grades) {
    final names = grades.map(GradeAggregationHelper.subjectName).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  static Set<String> resolvedBMSSubjectNames({
    required List<ExtranetGrade> grades,
    required Set<String> includedSubjects,
    required Set<String> excludedSubjects,
  }) {
    final eligible = grades.where((g) {
      final explicit = GradeAggregationHelper.explicitManualSchool(g);
      return explicit == null || explicit == SchoolGradeCategory.bms;
    }).toList();

    final allNames = distinctSubjectNames(eligible);
    final selected = <String>{};

    for (final name in allNames) {
      if (excludedSubjects.contains(name)) continue;
      if (includedSubjects.contains(name)) {
        selected.add(name);
        continue;
      }
      final matching = eligible
          .where((g) => GradeAggregationHelper.subjectName(g) == name)
          .toList();
      if (matching.any(
            (g) =>
                GradeAggregationHelper.explicitManualSchool(g) ==
                SchoolGradeCategory.bms,
          ) ||
          (matching.isNotEmpty &&
              isLikelyBMSSubject(
                name,
                institutionName: matching.first.institutionName,
              ))) {
        selected.add(name);
      }
    }

    return selected;
  }

  static BMSPromotionResult evaluate({
    required List<ExtranetGrade> grades,
    Set<String> includedSubjects = const {},
    Set<String> excludedSubjects = const {},
    Map<String, String> customWeightsByGradeID = const {},
    bool roundSubjectsToHalfGrade = true,
  }) {
    final eligible = grades.where((g) {
      final explicit = GradeAggregationHelper.explicitManualSchool(g);
      return explicit == null || explicit == SchoolGradeCategory.bms;
    }).toList();

    final activeSubjects = resolvedBMSSubjectNames(
      grades: eligible,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
    );

    final grouped = <String, List<ExtranetGrade>>{};
    for (final grade in eligible) {
      grouped
          .putIfAbsent(GradeAggregationHelper.subjectName(grade), () => [])
          .add(grade);
    }

    final subjectAverages = <BMSSubjectAverage>[];
    for (final subjectName in activeSubjects) {
      final subjectGrades = grouped[subjectName];
      if (subjectGrades == null || subjectGrades.isEmpty) continue;
      final stats = GradeAggregationHelper.computeWeightedStats(
        subjectGrades,
        customWeightsByGradeID: customWeightsByGradeID,
      );
      final exact = stats.exactAverage;
      if (exact == null) continue;
      final rounded = GradeCalculator.roundToHalfGrade(exact);
      final effective = roundSubjectsToHalfGrade ? rounded : exact;

      subjectAverages.add(
        BMSSubjectAverage(
          subjectName: subjectName,
          grades: stats.sortedGrades,
          exactAverage: exact,
          roundedAverage: rounded,
          effectiveGrade: effective,
          usedDefaultEqualWeights: stats.usedEqualFallback,
        ),
      );
    }

    return BMSPromotionResult.evaluateSubjects(subjectAverages);
  }
}

// MARK: - School, Subject, Bbc ÜK & Berufsschule Grade Summaries

enum SchoolGradeCategory {
  berufsschule('berufsschule', 'Berufsschule'),
  bbc('bbc', 'Bbc ÜK'),
  bms('bms', 'BMS');

  const SchoolGradeCategory(this.rawValue, this.institutionTag);

  final String rawValue;
  final String institutionTag;

  String get id => rawValue;

  String displayLabel(AppLanguage language) {
    switch (this) {
      case SchoolGradeCategory.berufsschule:
        return 'Berufsschule';
      case SchoolGradeCategory.bbc:
        return L10n(language).segBbcGrades;
      case SchoolGradeCategory.bms:
        return 'BMS';
    }
  }

  String toJson() => rawValue;

  static SchoolGradeCategory fromJson(dynamic value) {
    if (value is String) {
      for (final cat in SchoolGradeCategory.values) {
        if (cat.rawValue == value) return cat;
      }
    }
    return SchoolGradeCategory.berufsschule;
  }
}

typedef SubjectGradeSummary = SubjectAverageSummary;

class SubjectAverageSummary {
  const SubjectAverageSummary({
    required this.subjectName,
    required this.schoolCategory,
    required this.grades,
    required this.exactAverage,
    required this.roundedAverage,
    this.strictWeightedAverage,
    required this.usedDefaultEqualWeights,
  });

  final String subjectName;
  final SchoolGradeCategory schoolCategory;
  final List<ExtranetGrade> grades;
  final double exactAverage;
  final double roundedAverage;
  final double? strictWeightedAverage;
  final bool usedDefaultEqualWeights;

  String get id => subjectName;

  bool get isPassing => exactAverage >= 4.0 - 1e-9;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SubjectAverageSummary &&
          runtimeType == other.runtimeType &&
          subjectName == other.subjectName &&
          schoolCategory == other.schoolCategory &&
          _listEquals(grades, other.grades) &&
          exactAverage == other.exactAverage &&
          roundedAverage == other.roundedAverage &&
          strictWeightedAverage == other.strictWeightedAverage &&
          usedDefaultEqualWeights == other.usedDefaultEqualWeights;

  @override
  int get hashCode => Object.hash(
        subjectName,
        schoolCategory,
        Object.hashAll(grades),
        exactAverage,
        roundedAverage,
        strictWeightedAverage,
        usedDefaultEqualWeights,
      );
}

class SchoolGradeSummary {
  const SchoolGradeSummary({
    required this.category,
    required this.title,
    required this.subjectAverages,
    required this.gradeCount,
    this.overallAverage,
    this.strictWeightedAverage,
    required this.failingSubjectCount,
  });

  final SchoolGradeCategory category;
  final String title;
  final List<SubjectAverageSummary> subjectAverages;
  final int gradeCount;
  final double? overallAverage;
  final double? strictWeightedAverage;
  final int failingSubjectCount;

  String get id => category.rawValue;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SchoolGradeSummary &&
          runtimeType == other.runtimeType &&
          category == other.category &&
          title == other.title &&
          _listEquals(subjectAverages, other.subjectAverages) &&
          gradeCount == other.gradeCount &&
          overallAverage == other.overallAverage &&
          strictWeightedAverage == other.strictWeightedAverage &&
          failingSubjectCount == other.failingSubjectCount;

  @override
  int get hashCode => Object.hash(
        category,
        title,
        Object.hashAll(subjectAverages),
        gradeCount,
        overallAverage,
        strictWeightedAverage,
        failingSubjectCount,
      );
}

class BerufsschuleEvaluationResult {
  const BerufsschuleEvaluationResult({
    required this.subjects,
    this.overallAverage,
    this.strictWeightedAverage,
    required this.gradeCount,
    required this.passingCount,
    required this.failingCount,
  });

  final List<SubjectAverageSummary> subjects;
  final double? overallAverage;
  final double? strictWeightedAverage;
  final int gradeCount;
  final int passingCount;
  final int failingCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BerufsschuleEvaluationResult &&
          runtimeType == other.runtimeType &&
          _listEquals(subjects, other.subjects) &&
          overallAverage == other.overallAverage &&
          strictWeightedAverage == other.strictWeightedAverage &&
          gradeCount == other.gradeCount &&
          passingCount == other.passingCount &&
          failingCount == other.failingCount;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(subjects),
        overallAverage,
        strictWeightedAverage,
        gradeCount,
        passingCount,
        failingCount,
      );
}

class SchoolCategoryEvaluationResult {
  const SchoolCategoryEvaluationResult({
    required this.category,
    required this.subjects,
    this.overallAverage,
    this.strictWeightedAverage,
    required this.gradeCount,
    required this.passingCount,
    required this.failingCount,
  });

  final SchoolGradeCategory category;
  final List<SubjectAverageSummary> subjects;
  final double? overallAverage;
  final double? strictWeightedAverage;
  final int gradeCount;
  final int passingCount;
  final int failingCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SchoolCategoryEvaluationResult &&
          runtimeType == other.runtimeType &&
          category == other.category &&
          _listEquals(subjects, other.subjects) &&
          overallAverage == other.overallAverage &&
          strictWeightedAverage == other.strictWeightedAverage &&
          gradeCount == other.gradeCount &&
          passingCount == other.passingCount &&
          failingCount == other.failingCount;

  @override
  int get hashCode => Object.hash(
        category,
        Object.hashAll(subjects),
        overallAverage,
        strictWeightedAverage,
        gradeCount,
        passingCount,
        failingCount,
      );
}

class WeightedGradeStats {
  const WeightedGradeStats({
    required this.sortedGrades,
    required this.exactAverage,
    required this.strictAverage,
    required this.usedEqualFallback,
  });

  final List<ExtranetGrade> sortedGrades;
  final double? exactAverage;
  final double? strictAverage;
  final bool usedEqualFallback;
}

abstract final class GradeAggregationHelper {
  static final RegExp _moduleNumberPattern = RegExp(
    r'(?:^|[^a-z0-9])(?:modul[e]?\s*|m\s*)?(\d{3})(?:$|[^0-9a-z])',
  );

  static String subjectName(ExtranetGrade grade) {
    final name = grade.moduleName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return 'Module ${grade.moduleID}';
  }

  static SchoolGradeCategory? explicitManualSchool(ExtranetGrade grade) {
    final gb = grade.gradeBookID;
    if (gb == null) return null;
    if (gb.startsWith('tam-')) {
      final institution = (grade.institutionName ?? '').toLowerCase();
      if (institution.contains('bms')) return SchoolGradeCategory.bms;
      if (institution.contains('berufsschule')) {
        return SchoolGradeCategory.berufsschule;
      }
    }
    if (!gb.startsWith('manual-')) return null;
    final raw = gb.substring('manual-'.length);
    for (final cat in SchoolGradeCategory.values) {
      if (cat.rawValue == raw) return cat;
    }
    return null;
  }

  static String? extractModuleNumber(String name) {
    final lower = name.toLowerCase();
    final match = _moduleNumberPattern.firstMatch(lower);
    return match?.group(1);
  }

  static Set<String> resolvedSubjects({
    required SchoolGradeCategory category,
    required List<ExtranetGrade> grades,
    required Set<String> includedSubjects,
    required Set<String> excludedSubjects,
    required bool Function(String name, String? institutionName) autoMatch,
  }) {
    final eligible = grades.where((g) {
      final explicit = explicitManualSchool(g);
      return explicit == null || explicit == category;
    }).toList();

    final allNames = BMSPromotionEvaluator.distinctSubjectNames(eligible);
    final selected = <String>{};

    for (final name in allNames) {
      if (excludedSubjects.contains(name)) continue;
      if (includedSubjects.contains(name)) {
        selected.add(name);
        continue;
      }
      final matching = eligible.where((g) => subjectName(g) == name).toList();
      if (matching.any((g) => explicitManualSchool(g) == category) ||
          (matching.isNotEmpty &&
              autoMatch(name, matching.first.institutionName))) {
        selected.add(name);
      }
    }
    return selected;
  }

  static SchoolCategoryEvaluationResult evaluateCategory({
    required SchoolGradeCategory category,
    required List<ExtranetGrade> grades,
    required Set<String> includedSubjects,
    required Set<String> excludedSubjects,
    required Map<String, String> customWeightsByGradeID,
    required bool Function(String name, String? institutionName) autoMatch,
  }) {
    final eligible = grades.where((g) {
      final explicit = explicitManualSchool(g);
      return explicit == null || explicit == category;
    }).toList();

    final activeSubjects = resolvedSubjects(
      category: category,
      grades: eligible,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
      autoMatch: autoMatch,
    );

    final grouped = <String, List<ExtranetGrade>>{};
    for (final g in eligible) {
      grouped.putIfAbsent(subjectName(g), () => []).add(g);
    }

    final summaries = <SubjectAverageSummary>[];
    for (final subject in activeSubjects) {
      final subjectGrades = grouped[subject];
      if (subjectGrades == null || subjectGrades.isEmpty) continue;
      final stats = computeWeightedStats(
        subjectGrades,
        customWeightsByGradeID: customWeightsByGradeID,
      );
      final exact = stats.exactAverage;
      if (exact == null) continue;
      summaries.add(
        SubjectAverageSummary(
          subjectName: subject,
          schoolCategory: category,
          grades: stats.sortedGrades,
          exactAverage: exact,
          roundedAverage: GradeCalculator.roundToHalfGrade(exact),
          strictWeightedAverage: stats.strictAverage,
          usedDefaultEqualWeights: stats.usedEqualFallback,
        ),
      );
    }

    summaries.sort(
      (a, b) => a.subjectName.toLowerCase().compareTo(b.subjectName.toLowerCase()),
    );
    final allSubjectGrades = summaries.expand((s) => s.grades).toList();
    final overall = summaries.isEmpty
        ? null
        : summaries.fold(0.0, (acc, s) => acc + s.exactAverage) /
            summaries.length;
    final strict = GradeWeightingSummary.evaluate(
      allSubjectGrades,
      customWeights: customWeightsByGradeID,
    ).weightedAverage;
    final passing = summaries.where((s) => s.isPassing).length;
    final failing = summaries.length - passing;

    return SchoolCategoryEvaluationResult(
      category: category,
      subjects: summaries,
      overallAverage: overall,
      strictWeightedAverage: strict,
      gradeCount: allSubjectGrades.length,
      passingCount: passing,
      failingCount: failing,
    );
  }

  static WeightedGradeStats computeWeightedStats(
    List<ExtranetGrade> grades, {
    required Map<String, String> customWeightsByGradeID,
  }) {
    final sorted =
        ImportedGradeWeights.resolved(grades, customWeights: customWeightsByGradeID)
          ..sort((a, b) {
            final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
            final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
            return db.compareTo(da);
          });

    var usedEqualFallback = false;
    final entries = <(double, double)>[];
    for (final g in sorted) {
      final customRaw = customWeightsByGradeID[g.id];
      final customWeight =
          customRaw != null ? GradeWeight.parse(customRaw) : null;
      if (customWeight != null) {
        entries.add((g.grade, customWeight));
      } else if (g.weight != null && g.weight! > 0) {
        entries.add((g.grade, g.weight!));
      } else {
        usedEqualFallback = true;
        entries.add((g.grade, 1.0));
      }
    }

    final exact = GradeCalculator.weightedAverage(entries);
    final strict = GradeWeightingSummary.evaluate(
      sorted,
      customWeights: customWeightsByGradeID,
    ).weightedAverage;

    return WeightedGradeStats(
      sortedGrades: sorted,
      exactAverage: exact,
      strictAverage: strict,
      usedEqualFallback: usedEqualFallback,
    );
  }
}

abstract final class BBCGradeEvaluator {
  static const List<String> _bbcKeywords = [
    'bbc',
    'ük',
    'uek',
    'überbetrieblich',
    'basislehrjahr',
  ];

  static const Set<String> _bbcUKModuleNumbers = {
    '101',
    '106',
    '187',
    '210',
    '293',
    '294',
    '295',
    '335',
  };

  static bool isLikelyBBCSubject(String name, {String? institutionName}) {
    final inst = (institutionName ?? '').toLowerCase();
    final combined = '$name $inst'.toLowerCase();
    final number = GradeAggregationHelper.extractModuleNumber(name);
    if (number != null && (number == '431' || number == '162')) return false;
    final lowerName = name.toLowerCase();
    if (lowerName.contains('applikationsentwicklung') ||
        lowerName.contains('einstieg programmierung')) {
      return true;
    }
    if (_bbcKeywords.any(combined.contains)) {
      return true;
    }
    if (inst.isNotEmpty &&
        (inst.contains('bms') || inst.contains('berufsmatur'))) {
      return false;
    }
    if (number != null && _bbcUKModuleNumbers.contains(number)) {
      return true;
    }
    return false;
  }

  static Set<String> resolvedSubjectNames({
    required List<ExtranetGrade> grades,
    required Set<String> includedSubjects,
    required Set<String> excludedSubjects,
  }) {
    return GradeAggregationHelper.resolvedSubjects(
      category: SchoolGradeCategory.bbc,
      grades: grades,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
      autoMatch: (n, inst) => isLikelyBBCSubject(n, institutionName: inst),
    );
  }

  static SchoolCategoryEvaluationResult evaluate({
    required List<ExtranetGrade> grades,
    Set<String> includedSubjects = const {},
    Set<String> excludedSubjects = const {},
    Map<String, String> customWeightsByGradeID = const {},
  }) {
    return GradeAggregationHelper.evaluateCategory(
      category: SchoolGradeCategory.bbc,
      grades: grades,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
      customWeightsByGradeID: customWeightsByGradeID,
      autoMatch: (n, inst) => isLikelyBBCSubject(n, institutionName: inst),
    );
  }
}

abstract final class BerufsschuleGradeEvaluator {
  static const List<String> _berufsschuleKeywords = [
    'berufsschule',
    'berufsfachschule',
    'berufskunde',
    'fachkunde',
    'ict',
    'informatik',
    'applikationsentwicklung',
    'systemtechnik',
    'plattformentwicklung',
    'betriebsinformatik',
    'netzwerk',
    'datenbank',
    'abu',
    'allgemeinbildung',
    'modul ',
    'module ',
    'tbz',
    'gibb',
    'bbw',
    'bzu',
    'bzz',
    'bsb',
    'bzlt',
    'bfs',
    'bsr',
    'gbw',
    'sport',
  ];

  static bool isLikelyBerufsschuleSubject(
    String name, {
    String? institutionName,
  }) {
    if (BBCGradeEvaluator.isLikelyBBCSubject(
      name,
      institutionName: institutionName,
    )) {
      return false;
    }

    final inst = (institutionName ?? '').toLowerCase();
    if (inst.isNotEmpty) {
      final instHasBMS = inst.contains('bms') || inst.contains('berufsmatur');
      final instHasBerufsschule = inst.contains('berufsschule') ||
          inst.contains('berufsfachschule') ||
          inst.contains('tbz') ||
          inst.contains('gibb') ||
          inst.contains('bbw') ||
          inst.contains('bzu') ||
          inst.contains('bzz') ||
          inst.contains('bsb');
      if (instHasBerufsschule && !instHasBMS) {
        return true;
      }
      if (instHasBMS) {
        return false;
      }
    }

    final combined = '$name $inst'.toLowerCase();
    if (_isModuleCodeSubject(name) ||
        _berufsschuleKeywords.any(combined.contains)) {
      return true;
    }
    return !BMSPromotionEvaluator.isLikelyBMSSubject(
      name,
      institutionName: institutionName,
    );
  }

  static bool _isModuleCodeSubject(String name) =>
      GradeAggregationHelper.extractModuleNumber(name) != null;

  static Set<String> resolvedSubjectNames({
    required List<ExtranetGrade> grades,
    required Set<String> includedSubjects,
    required Set<String> excludedSubjects,
  }) {
    return GradeAggregationHelper.resolvedSubjects(
      category: SchoolGradeCategory.berufsschule,
      grades: grades,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
      autoMatch: (n, inst) =>
          isLikelyBerufsschuleSubject(n, institutionName: inst),
    );
  }

  static BerufsschuleEvaluationResult evaluate({
    required List<ExtranetGrade> grades,
    Set<String> includedSubjects = const {},
    Set<String> excludedSubjects = const {},
    Map<String, String> customWeightsByGradeID = const {},
  }) {
    final result = GradeAggregationHelper.evaluateCategory(
      category: SchoolGradeCategory.berufsschule,
      grades: grades,
      includedSubjects: includedSubjects,
      excludedSubjects: excludedSubjects,
      customWeightsByGradeID: customWeightsByGradeID,
      autoMatch: (n, inst) =>
          isLikelyBerufsschuleSubject(n, institutionName: inst),
    );
    return BerufsschuleEvaluationResult(
      subjects: result.subjects,
      overallAverage: result.overallAverage,
      strictWeightedAverage: result.strictWeightedAverage,
      gradeCount: result.gradeCount,
      passingCount: result.passingCount,
      failingCount: result.failingCount,
    );
  }

  static List<SubjectAverageSummary> summarizeBySubject({
    required List<ExtranetGrade> grades,
    Set<String> bmsIncludedSubjects = const {},
    Set<String> bmsExcludedSubjects = const {},
    Set<String> berufsschuleIncludedSubjects = const {},
    Set<String> berufsschuleExcludedSubjects = const {},
    Set<String> bbcIncludedSubjects = const {},
    Set<String> bbcExcludedSubjects = const {},
    Map<String, String> customWeightsByGradeID = const {},
  }) {
    final bmsSet = BMSPromotionEvaluator.resolvedBMSSubjectNames(
      grades: grades,
      includedSubjects: bmsIncludedSubjects,
      excludedSubjects: bmsExcludedSubjects,
    );
    final bbcSet = BBCGradeEvaluator.resolvedSubjectNames(
      grades: grades,
      includedSubjects: bbcIncludedSubjects,
      excludedSubjects: bbcExcludedSubjects,
    );

    final grouped = <String, List<ExtranetGrade>>{};
    for (final g in grades) {
      grouped
          .putIfAbsent(GradeAggregationHelper.subjectName(g), () => [])
          .add(g);
    }

    final summaries = <SubjectAverageSummary>[];
    grouped.forEach((subjectName, subjectGrades) {
      final stats = GradeAggregationHelper.computeWeightedStats(
        subjectGrades,
        customWeightsByGradeID: customWeightsByGradeID,
      );
      final exact = stats.exactAverage;
      if (exact == null) return;

      SchoolGradeCategory? explicit;
      for (final g in subjectGrades) {
        explicit = GradeAggregationHelper.explicitManualSchool(g);
        if (explicit != null) break;
      }

      final SchoolGradeCategory category;
      if (explicit != null) {
        category = explicit;
      } else if (bbcIncludedSubjects.contains(subjectName) &&
          !bbcExcludedSubjects.contains(subjectName)) {
        category = SchoolGradeCategory.bbc;
      } else if (berufsschuleIncludedSubjects.contains(subjectName) &&
          !bmsIncludedSubjects.contains(subjectName)) {
        category = SchoolGradeCategory.berufsschule;
      } else if (bmsIncludedSubjects.contains(subjectName) &&
          !bmsExcludedSubjects.contains(subjectName)) {
        category = SchoolGradeCategory.bms;
      } else if (bbcSet.contains(subjectName) &&
          !bbcExcludedSubjects.contains(subjectName)) {
        category = SchoolGradeCategory.bbc;
      } else if (isLikelyBerufsschuleSubject(
            subjectName,
            institutionName: subjectGrades.first.institutionName,
          ) &&
          !berufsschuleExcludedSubjects.contains(subjectName)) {
        category = SchoolGradeCategory.berufsschule;
      } else if (bmsSet.contains(subjectName)) {
        category = SchoolGradeCategory.bms;
      } else {
        category = SchoolGradeCategory.berufsschule;
      }

      summaries.add(
        SubjectAverageSummary(
          subjectName: subjectName,
          schoolCategory: category,
          grades: stats.sortedGrades,
          exactAverage: exact,
          roundedAverage: GradeCalculator.roundToHalfGrade(exact),
          strictWeightedAverage: stats.strictAverage,
          usedDefaultEqualWeights: stats.usedEqualFallback,
        ),
      );
    });

    summaries.sort(
      (a, b) => a.subjectName.toLowerCase().compareTo(b.subjectName.toLowerCase()),
    );
    return summaries;
  }

  static List<SchoolGradeSummary> summarizeBySchool({
    required List<ExtranetGrade> grades,
    required AppLanguage language,
    Set<String> bmsIncludedSubjects = const {},
    Set<String> bmsExcludedSubjects = const {},
    Set<String> berufsschuleIncludedSubjects = const {},
    Set<String> berufsschuleExcludedSubjects = const {},
    Set<String> bbcIncludedSubjects = const {},
    Set<String> bbcExcludedSubjects = const {},
    Map<String, String> customWeightsByGradeID = const {},
  }) {
    final subjectSummaries = summarizeBySubject(
      grades: grades,
      bmsIncludedSubjects: bmsIncludedSubjects,
      bmsExcludedSubjects: bmsExcludedSubjects,
      berufsschuleIncludedSubjects: berufsschuleIncludedSubjects,
      berufsschuleExcludedSubjects: berufsschuleExcludedSubjects,
      bbcIncludedSubjects: bbcIncludedSubjects,
      bbcExcludedSubjects: bbcExcludedSubjects,
      customWeightsByGradeID: customWeightsByGradeID,
    );

    final result = <SchoolGradeSummary>[];
    for (final category in SchoolGradeCategory.values) {
      final subjects = subjectSummaries
          .where((s) => s.schoolCategory == category)
          .toList();
      if (subjects.isEmpty) continue;
      final categoryGrades = subjects.expand((s) => s.grades).toList();
      final overall =
          subjects.fold(0.0, (acc, s) => acc + s.exactAverage) / subjects.length;
      final strict = GradeWeightingSummary.evaluate(
        categoryGrades,
        customWeights: customWeightsByGradeID,
      ).weightedAverage;
      final failing = subjects.where((s) => !s.isPassing).length;

      result.add(
        SchoolGradeSummary(
          category: category,
          title: category.displayLabel(language),
          subjectAverages: subjects,
          gradeCount: categoryGrades.length,
          overallAverage: overall,
          strictWeightedAverage: strict,
          failingSubjectCount: failing,
        ),
      );
    }
    return result;
  }
}

/// Resolves the final component of M162 against the explicitly weighted partial assessments
/// without mutating the raw imported [ExtranetGrade] instances.
abstract final class ImportedGradeWeights {
  static List<ExtranetGrade> resolved(
    List<ExtranetGrade> grades, {
    Map<String, String> customWeights = const {},
  }) {
    final eligible = grades.where((g) {
      return !g.id.startsWith('manual-') &&
          GradeAggregationHelper.extractModuleNumber(g.moduleName ?? '') ==
              '162';
    }).toList();

    final grouped = <String, List<ExtranetGrade>>{};
    for (final g in eligible) {
      grouped.putIfAbsent('${g.moduleID}|${g.semester ?? ''}', () => []).add(g);
    }

    final replacements = <String, double>{};
    for (final components in grouped.values) {
      final remainder = components
          .where((g) => g.weight == 1.0 && !customWeights.containsKey(g.id))
          .toList();
      if (remainder.length != 1) continue;

      final partials =
          components.where((g) => g.id != remainder[0].id).toList();
      final weights = <double>[];
      var valid = true;
      for (final grade in partials) {
        final customRaw = customWeights[grade.id];
        final w = customRaw != null
            ? GradeWeight.parse(customRaw)
            : grade.weight;
        if (w == null || w <= 0 || w >= 1) {
          valid = false;
          break;
        }
        weights.add(w);
      }
      if (!valid || weights.isEmpty) continue;

      final total = weights.fold(0.0, (acc, w) => acc + w);
      if (total > 0 && total < 1) {
        replacements[remainder[0].id] = 1.0 - total;
      }
    }

    return grades.map((grade) {
      final replacement = replacements[grade.id];
      if (replacement == null) return grade;
      return grade.copyWith(
        weight: replacement,
        clearWeightDisplay: true,
      );
    }).toList();
  }
}

/// Normalizes TAM/Extranet subject names across abbreviations and course codes.
abstract final class TAMSubjectNormalizer {
  static final RegExp _trailingCode =
      RegExp(r'\s*\([A-Z]{2,}\d+[a-zA-Z]?\)\s*$');

  static const Map<String, String> _aliases = {
    'de': 'Deutsch',
    'd': 'Deutsch',
    'deutsch': 'Deutsch',
    'en': 'Englisch',
    'e': 'Englisch',
    'englisch': 'Englisch',
    'english': 'Englisch',
    'fr': 'Französisch',
    'f': 'Französisch',
    'franzosisch': 'Französisch',
    'franzoesisch': 'Französisch',
    'ma': 'Mathematik',
    'm': 'Mathematik',
    'math': 'Mathematik',
    'mathematik': 'Mathematik',
    'ph': 'Physik',
    'physik': 'Physik',
    'ch': 'Chemie',
    'chemie': 'Chemie',
    'wr': 'Wirtschaft und Recht',
    'wirtschaft und recht': 'Wirtschaft und Recht',
    'gp': 'Geschichte und Politik',
    'geschichte und politik': 'Geschichte und Politik',
  };

  static String canonicalSubject(String raw) {
    final collapsed = raw.trim().split(RegExp(r'\s+')).join(' ');
    final clean = collapsed.replaceAll(_trailingCode, '');
    final lower = clean.toLowerCase();
    if (lower.contains('französisch')) return 'Französisch';
    if (lower.contains('naturwissenschaften (chemie)')) return 'Chemie';
    final folded = _foldDiacritics(lower);
    return _aliases[folded] ?? clean;
  }

  static String _foldDiacritics(String input) {
    return input
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('ç', 'c');
  }
}

/// Extranet can mirror an exam already imported directly from TAM, using its upload date instead of its exam date.
abstract final class GradeImportReconciler {
  static List<ExtranetGrade> merge({
    required List<ExtranetGrade> extranet,
    required List<ExtranetGrade> tam,
    required List<ExtranetGrade> manual,
  }) {
    final seen = <String>{};
    final direct = <ExtranetGrade>[];
    for (final grade in tam) {
      final ts = grade.createdAt != null
          ? grade.createdAt!.millisecondsSinceEpoch / 1000.0
          : 0.0;
      final key =
          '${grade.personID}|${_subjectKey(grade)}|${grade.comment ?? ''}|${grade.grade}|${grade.weight ?? -1}|$ts';
      if (seen.add(key)) {
        direct.add(grade);
      }
    }

    final mirroredIDs = <String>{};
    for (final grade in direct) {
      final examDate = grade.createdAt;
      if (examDate == null) continue;

      final candidates = extranet.where((copy) {
        if (mirroredIDs.contains(copy.id)) return false;
        if (_subjectKey(copy) != _subjectKey(grade)) return false;
        if ((copy.grade - grade.grade).abs() >= 0.000001) return false;

        final weight = copy.weight;
        final directWeight = grade.weight;
        if (weight == null || directWeight == null) return false;
        if ((weight - directWeight).abs() >= 0.000001) return false;

        final uploaded = copy.createdAt;
        if (uploaded == null || uploaded.isBefore(examDate)) return false;
        if (uploaded.difference(examDate).inSeconds >= 180 * 86400) {
          return false;
        }

        final institution = grade.institutionName ?? '';
        final isBMS = institution.toLowerCase().contains('bms');
        final matchesCategory = isBMS
            ? BMSPromotionEvaluator.isLikelyBMSSubject(
                copy.moduleName ?? '',
                institutionName: copy.institutionName,
              )
            : BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(
                copy.moduleName ?? '',
                institutionName: copy.institutionName,
              );
        if (!matchesCategory) return false;

        final title = copy.comment?.trim() ?? '';
        return title.isEmpty ||
            title.toLowerCase() == (grade.comment ?? '').toLowerCase();
      }).toList()
        ..sort((a, b) {
          final da = a.createdAt ?? DateTime.utc(9999);
          final db = b.createdAt ?? DateTime.utc(9999);
          return da.compareTo(db);
        });

      if (candidates.isNotEmpty) {
        mirroredIDs.add(candidates.first.id);
      }
    }

    final uniqueAPI = <String>{};
    final filteredExtranet = extranet
        .where((g) => !mirroredIDs.contains(g.id) && uniqueAPI.add(g.id))
        .toList();

    return [...filteredExtranet, ...direct, ...manual];
  }

  static String _subjectKey(ExtranetGrade grade) {
    return TAMSubjectNormalizer.canonicalSubject(
      grade.moduleName ?? grade.moduleID,
    ).trim().toLowerCase();
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
