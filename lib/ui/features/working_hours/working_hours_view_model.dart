import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// View-model driving [WorkingHoursView].
class WorkingHoursViewModel {
  const WorkingHoursViewModel(this.store);

  final AppStore store;

  L10n get l10n => L10n(store.preferences.language);

  WorkingHoursSummary? get summary => store.workingHoursSummary;

  /// Combines today's `/today` punches with any today school-day credits in `periodRecords`.
  List<TimesheetRecord> get todayRecords {
    final snap = store.extranetSnapshot;
    if (snap == null) return const [];
    final now = DateTime.now().toUtc();
    final seenIDs = snap.todayRecords.map((r) => r.id).toSet();
    final combined = <TimesheetRecord>[
      ...snap.todayRecords,
      for (final record in snap.periodRecords)
        if (record.date != null &&
            ZurichTime.isSameZurichDay(record.date!, now) &&
            seenIDs.add(record.id))
          record,
    ];
    return combined;
  }

  List<MonthlyCompletion> get monthlyCompletions =>
      ExtranetService.visibleMonthlyCompletions(
        store.extranetSnapshot?.monthlyCompletions ?? const [],
      );

  double? flexSeconds(MonthlyCompletion completion) {
    if (completion.id == summary?.latestCompletion?.id) {
      return summary?.flextimeSeconds;
    }
    return completion.workTimeAccount?.computedSeconds;
  }

  List<MetricTileData> get accountMetrics {
    final sum = summary;
    if (sum == null) {
      return [
        MetricTileData(
          id: 'flex',
          label: l10n.metricFlextime,
          value: '-',
          detail: 'Extranet',
        ),
        MetricTileData(
          id: 'vac',
          label: l10n.metricVacation,
          value: '-',
          detail: 'Extranet',
        ),
        MetricTileData(
          id: 'comp',
          label: l10n.metricCompDays,
          value: '-',
          detail: 'Extranet',
        ),
      ];
    }

    final flex = sum.flextimeSeconds;
    final flexText = flex != null
        ? WorkingHoursSummary.formatSeconds(flex)
        : '-';
    final flexTone = flex != null
        ? (flex >= 0 ? MetricTone.positive : MetricTone.warning)
        : MetricTone.neutral;

    final vac = sum.vacationSeconds;
    final vacText = vac != null
        ? WorkingHoursSummary.formatDays(
            vac,
            language: store.preferences.language,
          )
        : '-';

    final comp = sum.compensationSeconds;
    final compText = comp != null
        ? WorkingHoursSummary.formatDays(
            comp,
            language: store.preferences.language,
          )
        : '-';

    final aff = sum.latestCompletion?.affectingDate;
    final monthLabel =
        aff != null ? l10n.formatMonthYear(ZurichTime.toZurich(aff)) : 'Extranet';

    final flexDetail = sum.currentMonthFlextimeSeconds == null
        ? monthLabel
        : l10n.throughToday;

    return [
      MetricTileData(
        id: 'flex',
        label: l10n.metricFlextime,
        value: flexText,
        detail: flexDetail,
        tone: flexTone,
      ),
      MetricTileData(
        id: 'vac',
        label: l10n.metricVacation,
        value: vacText,
        detail: monthLabel,
        tone: MetricTone.neutral,
      ),
      MetricTileData(
        id: 'comp',
        label: l10n.metricCompDays,
        value: compText,
        detail: monthLabel,
        tone: MetricTone.neutral,
      ),
    ];
  }
}
