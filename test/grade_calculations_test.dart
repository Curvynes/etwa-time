import 'dart:io';

import 'package:bbc_student/core/core.dart';
import 'package:bbc_student/data/data.dart';
import 'package:bbc_student/domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    ZurichTime.ensureInitialized();
  });

  group('Extranet sixtieth-tick weights & round-trip', () {
    test('decodes 60/30/12 ticks once from API and preserves across cache/JSON round-trip', () async {
      final apiJson = [
        {
          'id': 'g-60',
          'personId': '4298',
          'moduleId': 'm1',
          'grade': 5.5,
          'weight': 60,
        },
        {
          'id': 'g-30',
          'personId': '4298',
          'moduleId': 'm1',
          'grade': 4.5,
          'weight': '30',
        },
        {
          'id': 'g-12',
          'personId': '4298',
          'moduleId': 'm1',
          'grade': 5.0,
          'weight': 12,
        },
      ];

      final decoded = apiJson
          .map((e) => ExtranetGrade.fromJson(e, fromExtranetApi: true))
          .toList();

      expect(decoded[0].weight, closeTo(1.0, 1e-6));
      expect(decoded[1].weight, closeTo(0.5, 1e-6));
      expect(decoded[2].weight, closeTo(0.2, 1e-6));

      // Re-encoding emits weightEncodingVersion: 1 so re-decoding with fromExtranetApi: true
      // never divides by 60 a second time.
      final roundTripped = decoded
          .map((g) => ExtranetGrade.fromJson(g.toJson(), fromExtranetApi: true))
          .toList();
      expect(roundTripped[0].weight, closeTo(1.0, 1e-6));
      expect(roundTripped[1].weight, closeTo(0.5, 1e-6));
      expect(roundTripped[2].weight, closeTo(0.2, 1e-6));

      // LocalCacheStore round-trip via loadExtranetSnapshot
      final tempDir = await Directory.systemTemp.createTemp('bbc_weight_rt_');
      try {
        final cache = LocalCacheStore(directory: tempDir, enablePlatformChannels: false);
        final snap = ExtranetDashboardSnapshot(grades: decoded);
        await cache.saveExtranetSnapshot(snap, syncedAt: DateTime.utc(2026, 11, 23, 8));
        final loaded = await cache.loadExtranetSnapshot();
        expect(loaded, isNotNull);
        expect(loaded!.payload.grades[0].weight, closeTo(1.0, 1e-6));
        expect(loaded.payload.grades[1].weight, closeTo(0.5, 1e-6));
        expect(loaded.payload.grades[2].weight, closeTo(0.2, 1e-6));
      } finally {
        await tempDir.delete(recursive: true);
      }
    });
  });

  group('GradeWeight parsing, gcd & formatting', () {
    test('parses integers, decimals, percentages, fractions, and rejects invalid inputs', () {
      expect(GradeWeight.parse('1'), closeTo(1.0, 1e-6));
      expect(GradeWeight.parse('0.5'), closeTo(0.5, 1e-6));
      expect(GradeWeight.parse('0,25'), closeTo(0.25, 1e-6));
      expect(GradeWeight.parse('25%'), closeTo(0.25, 1e-6));
      expect(GradeWeight.parse('50 %'), closeTo(0.5, 1e-6));
      expect(GradeWeight.parse('12,5%'), closeTo(0.125, 1e-6));
      expect(GradeWeight.parse('1/20'), closeTo(0.05, 1e-6));
      expect(GradeWeight.parse('1/3'), closeTo(1.0 / 3.0, 1e-6));

      expect(GradeWeight.parse(''), isNull);
      expect(GradeWeight.parse('0'), isNull);
      expect(GradeWeight.parse('0%'), isNull);
      expect(GradeWeight.parse('-0.5'), isNull);
      expect(GradeWeight.parse('1/0'), isNull);
      expect(GradeWeight.parse('1/2/3'), isNull);
    });

    test('computes gcd and formats weights cleanly', () {
      expect(GradeWeight.gcd(12, 8), 4);
      expect(GradeWeight.gcd(7, 13), 1);
      expect(GradeWeight.gcd(0, 0), 1);
      expect(GradeWeight.gcd(-6, 9), 3);

      expect(GradeWeight.format(1.0), '1');
      expect(GradeWeight.format(0.5), '0.5');
      expect(GradeWeight.format(0.25), '0.25');
      expect(GradeWeight.format(0.05), '1/20');
      expect(GradeWeight.format(1.0 / 3.0), '1/3');
      expect(GradeWeight.format(2.0 / 6.0), '1/3');
      expect(GradeWeight.format(0.25, rawDisplay: '25%'), '25%');
    });
  });

  group('ImportedGradeWeights.resolved (M162 remainder)', () {
    test('resolves M162 remainder to 0.70 without mutating raw data and stays idempotent', () {
      final partial1 = ExtranetGrade(
        id: 'partial1',
        personID: 'p',
        moduleID: 'm162',
        grade: 6.0,
        weight: 0.2,
        weightDisplay: '20%',
        moduleName: '162 Daten analysieren',
      );
      final partial2 = ExtranetGrade(
        id: 'partial2',
        personID: 'p',
        moduleID: 'm162',
        grade: 4.75,
        weight: 0.05,
        moduleName: '162 Daten analysieren',
      );
      final partial3 = ExtranetGrade(
        id: 'partial3',
        personID: 'p',
        moduleID: 'm162',
        grade: 4.5,
        weight: 0.05,
        moduleName: '162 Daten analysieren',
      );
      final remainder = ExtranetGrade(
        id: 'rest',
        personID: 'p',
        moduleID: 'm162',
        grade: 5.25,
        weight: 1.0,
        weightDisplay: '1',
        moduleName: '162 Daten analysieren',
      );

      final raw = [partial1, partial2, partial3, remainder];
      final resolved = ImportedGradeWeights.resolved(raw);

      // Raw instances must not be mutated
      expect(remainder.weight, 1.0);
      expect(remainder.weightDisplay, '1');

      expect(resolved.last.weight, closeTo(0.7, 1e-6));
      expect(resolved.last.weightDisplay, isNull);
      final totalWeight = resolved.fold<double>(0, (s, g) => s + (g.weight ?? 0));
      expect(totalWeight, closeTo(1.0, 1e-6));

      // Applying resolved() a second time is idempotent
      final resolvedTwice = ImportedGradeWeights.resolved(resolved);
      expect(resolvedTwice.last.weight, closeTo(0.7, 1e-6));

      // Summary matches 5.3375
      final summary = GradeWeightingSummary.evaluate(raw);
      expect(summary.weightedAverage, closeTo(5.3375, 1e-6));
    });

    test('skips remainder override when user supplied customWeight for remainder entry', () {
      final grades = [
        ExtranetGrade(
          id: 'p1',
          personID: 'p',
          moduleID: 'm162',
          grade: 6.0,
          weight: 0.3,
          moduleName: 'Modul 162',
        ),
        ExtranetGrade(
          id: 'rest',
          personID: 'p',
          moduleID: 'm162',
          grade: 5.0,
          weight: 1.0,
          moduleName: 'Modul 162',
        ),
      ];
      final resolved = ImportedGradeWeights.resolved(
        grades,
        customWeights: const {'rest': '0.5'},
      );
      expect(resolved.last.weight, 1.0);
    });
  });

  group('GradeWeightingSummary & GradeCalculator', () {
    test('strict summary returns null if any grade lacks weight and accepts custom overrides', () {
      final mixed = [
        ExtranetGrade(id: 'g1', personID: 'p', moduleID: 'm1', grade: 5.5, weight: 1.0),
        ExtranetGrade(id: 'g2', personID: 'p', moduleID: 'm1', grade: 3.5, weight: null),
      ];
      expect(GradeWeightingSummary.evaluate(mixed).weightedAverage, isNull);

      final overridden = GradeWeightingSummary.evaluate(
        mixed,
        customWeights: const {'g2': '1/20'},
      );
      expect(overridden.weightedAverage, closeTo((5.5 + 3.5 * 0.05) / 1.05, 1e-4));
    });

    test('half-grade rounding and target grade outcomes', () {
      expect(GradeCalculator.roundToHalfGrade(4.24), closeTo(4.0, 1e-4));
      expect(GradeCalculator.roundToHalfGrade(4.25), closeTo(4.5, 1e-4));
      expect(GradeCalculator.roundToHalfGrade(4.74), closeTo(4.5, 1e-4));
      expect(GradeCalculator.roundToHalfGrade(4.75), closeTo(5.0, 1e-4));

      expect(
        GradeCalculator.requiredGrade(
          currentEntries: const [(5.0, 1.0)],
          targetAverage: 4.5,
          nextWeight: 1.0,
        ),
        const RequiredGradeOutcome.needed(4.0),
      );
      expect(
        GradeCalculator.requiredGrade(
          currentEntries: const [(5.5, 2.0)],
          targetAverage: 4.0,
          nextWeight: 0.5,
        ),
        const RequiredGradeOutcome.alreadySecured(1.0),
      );
      expect(
        GradeCalculator.requiredGrade(
          currentEntries: const [(3.0, 2.0)],
          targetAverage: 5.5,
          nextWeight: 0.5,
        ),
        const RequiredGradeOutcome.impossible(15.5),
      );
    });
  });

  group('GradeImportReconciler.merge', () {
    test('deduplicates mirrored Extranet copy of TAM grade within 180 days', () {
      final examDate = DateTime.utc(2026, 11, 10, 10);
      final uploadedDate = DateTime.utc(2026, 11, 20, 14);
      final tamGrade = ExtranetGrade(
        id: 'tam-bmz-1',
        personID: 'tam-bmz',
        moduleID: 'Mathematik',
        gradeBookID: 'tam-bmz',
        grade: 5.25,
        weight: 0.5,
        comment: 'Integralrechnung',
        createdAt: examDate,
        moduleName: 'Mathematik',
        institutionName: 'BMS · BMZ',
      );
      final mirroredExtranet = ExtranetGrade(
        id: 'ext-1',
        personID: '4298',
        moduleID: 'math',
        gradeBookID: 'gb-bms',
        grade: 5.25,
        weight: 0.5,
        comment: 'Integralrechnung',
        createdAt: uploadedDate,
        moduleName: 'MA',
        institutionName: 'BMS Zürich',
      );
      final distinctExtranet = ExtranetGrade(
        id: 'ext-2',
        personID: '4298',
        moduleID: 'm187',
        gradeBookID: 'gb-bbc',
        grade: 5.5,
        weight: 1.0,
        createdAt: uploadedDate,
        moduleName: 'M187',
        institutionName: 'Bbc ÜK',
      );
      final manual = ExtranetGrade(
        id: 'manual-1',
        personID: 'local',
        moduleID: 'Deutsch',
        gradeBookID: 'manual-bms',
        grade: 5.0,
        weight: 1.0,
        moduleName: 'Deutsch',
        institutionName: 'BMS',
      );

      final merged = GradeImportReconciler.merge(
        extranet: [mirroredExtranet, distinctExtranet],
        tam: [tamGrade],
        manual: [manual],
      );

      expect(merged.map((g) => g.id), ['ext-2', 'tam-bmz-1', 'manual-1']);
    });

    test('does not drop Extranet grade when upload is >= 180 days later', () {
      final examDate = DateTime.utc(2026, 1, 1);
      final muchLater = DateTime.utc(2026, 8, 1);
      final tamGrade = ExtranetGrade(
        id: 'tam-bmz-1',
        personID: 'tam-bmz',
        moduleID: 'Mathematik',
        grade: 5.0,
        weight: 1.0,
        createdAt: examDate,
        moduleName: 'Mathematik',
        institutionName: 'BMS · BMZ',
      );
      final extranet = ExtranetGrade(
        id: 'ext-old',
        personID: '4298',
        moduleID: 'math',
        grade: 5.0,
        weight: 1.0,
        createdAt: muchLater,
        moduleName: 'Mathematik',
        institutionName: 'BMS Zürich',
      );

      final merged = GradeImportReconciler.merge(
        extranet: [extranet],
        tam: [tamGrade],
        manual: const [],
      );
      expect(merged.map((g) => g.id), ['ext-old', 'tam-bmz-1']);
    });
  });

  group('BMSPromotionEvaluator & BBCGradeEvaluator', () {
    test('enforces all 3 BMS promotion criteria including overallAverage < 4.0 -> isPassed == false', () {
      final twoThrees = BMSPromotionResult.evaluateSubjectGrades(const [
        ('Mathematik', 5.5),
        ('Deutsch', 5.5),
        ('Französisch', 3.0),
        ('Englisch', 3.0),
        ('Geschichte', 6.0),
      ]);
      expect(twoThrees.isPassed, isTrue);
      expect(twoThrees.countBelowFour, 2);
      expect(twoThrees.deficitSum, closeTo(2.0, 1e-4));

      final deficitExceeded = BMSPromotionResult.evaluateSubjectGrades(const [
        ('Mathematik', 2.0),
        ('Französisch', 3.5),
        ('Deutsch', 5.5),
        ('Englisch', 5.5),
      ]);
      expect(deficitExceeded.isPassed, isFalse);
      expect(deficitExceeded.meetsDeficitCriterion, isFalse);

      final threeLow = BMSPromotionResult.evaluateSubjectGrades(const [
        ('Mathematik', 3.5),
        ('Französisch', 3.5),
        ('Deutsch', 3.5),
        ('Englisch', 6.0),
        ('Geschichte', 6.0),
      ]);
      expect(threeLow.isPassed, isFalse);
      expect(threeLow.meetsCountCriterion, isFalse);

      final avgTooLow = BMSPromotionResult.evaluateSubjectGrades(const [
        ('Mathematik', 3.5),
        ('Französisch', 3.5),
        ('Deutsch', 4.0),
        ('Englisch', 4.5),
      ]);
      expect(avgTooLow.overallAverage, lessThan(4.0));
      expect(avgTooLow.meetsAverageCriterion, isFalse);
      expect(avgTooLow.isPassed, isFalse);
    });

    test('BMSPromotionEvaluator extracts BMS subjects and fails when overallAverage < 4.0', () {
      final grades = [
        ExtranetGrade(id: 'm1', personID: 'p', moduleID: 'bms-1', grade: 5.2, weight: 1.0, moduleName: 'Mathematik'),
        ExtranetGrade(id: 'm2', personID: 'p', moduleID: 'bms-1', grade: 4.4, weight: 0.5, moduleName: 'Mathematik'),
        ExtranetGrade(id: 'f1', personID: 'p', moduleID: 'bms-2', grade: 3.0, weight: 1.0, moduleName: 'Französisch'),
        ExtranetGrade(id: 'd1', personID: 'p', moduleID: 'bms-3', grade: 4.5, weight: 1.0, moduleName: 'Deutsch'),
        ExtranetGrade(id: 'e1', personID: 'p', moduleID: 'bms-4', grade: 3.0, weight: 1.0, moduleName: 'Englisch'),
        ExtranetGrade(id: 'it1', personID: 'p', moduleID: 'm187', grade: 5.5, weight: 1.0, moduleName: 'M187 ICT-Arbeitsplatz'),
      ];

      final result = BMSPromotionEvaluator.evaluate(
        grades: grades,
        roundSubjectsToHalfGrade: true,
      );

      expect(result.subjects.length, 4);
      expect(result.subjects.any((s) => s.subjectName.contains('M187')), isFalse);
      final math = result.subjects.firstWhere((s) => s.subjectName == 'Mathematik');
      expect(math.exactAverage, closeTo((5.2 + 4.4 * 0.5) / 1.5, 1e-4));
      expect(math.effectiveGrade, closeTo(5.0, 1e-4));
      expect(result.countBelowFour, 2);
      expect(result.deficitSum, closeTo(2.0, 1e-4));
      expect(result.overallAverage, closeTo(3.875, 1e-4));
      expect(result.meetsAverageCriterion, isFalse);
      expect(result.isPassed, isFalse);
    });

    test('BBCGradeEvaluator excludes modules 431 and 162 even with Bbc institution', () {
      for (final name in const ['106', '187', 'M293 Webauftritt', 'Applikationsentwicklung', 'Einstieg Programmierung']) {
        expect(BBCGradeEvaluator.isLikelyBBCSubject(name), isTrue, reason: name);
        expect(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name), isFalse, reason: name);
      }
      for (final name in const ['431', 'Modul 431', '162', 'Modul 162', '162 Daten analysieren']) {
        expect(BBCGradeEvaluator.isLikelyBBCSubject(name, institutionName: 'Bbc'), isFalse, reason: name);
        expect(BerufsschuleGradeEvaluator.isLikelyBerufsschuleSubject(name, institutionName: 'Bbc'), isTrue, reason: name);
      }

      final all = [
        ExtranetGrade(id: 'g-187', personID: 'p', moduleID: '187', grade: 5.5, weight: 1.0, moduleName: 'M187', institutionName: 'Bbc'),
        ExtranetGrade(id: 'g-431', personID: 'p', moduleID: '431', grade: 5.0, weight: 1.0, moduleName: 'Modul 431', institutionName: 'Bbc'),
        ExtranetGrade(id: 'g-162', personID: 'p', moduleID: '162', grade: 5.25, weight: 1.0, moduleName: 'Modul 162', institutionName: 'Bbc'),
      ];
      final bbcEval = BBCGradeEvaluator.evaluate(grades: all);
      expect(bbcEval.subjects.map((s) => s.subjectName), ['M187']);

      final bsEval = BerufsschuleGradeEvaluator.evaluate(grades: all);
      expect(bsEval.subjects.map((s) => s.subjectName), ['Modul 162', 'Modul 431']);
    });
  });
}
