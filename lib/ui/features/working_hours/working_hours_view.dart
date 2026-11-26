import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'working_hours_view_model.dart';

/// Working hours dashboard showing today's time entries, daily/weekly/monthly progress,
/// flextime/vacation/compensation balances, school day credit badges, and monthly completions.
class WorkingHoursView extends StatelessWidget {
  const WorkingHoursView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final c = context.bbcColors;
        final vm = WorkingHoursViewModel(store);
        final l10n = vm.l10n;

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            title: Text(l10n.navHours),
            actions: [
              if (store.isAnySyncing)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              IconButton(
                icon: Icon(Icons.settings_outlined, color: c.brandPrimary),
                tooltip: l10n.navSettings,
                onPressed: () => store.openSettings(),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: store.refreshExtranet,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                if (!store.extranetConnection.isConnected &&
                    store.extranetSnapshot == null)
                  EmptyStateView(
                    icon: Icons.schedule_rounded,
                    title: 'Extranet ${l10n.notConnected}',
                    message: l10n.extranetNotConnectedHours,
                    actionTitle: '${l10n.connect} Extranet',
                    onAction: store.beginExtranetSignIn,
                  )
                else ...[
                  if (store.extranetSync.freshness.isCached) ...[
                    StatusBanner(
                      severity: StatusSeverity.info,
                      message: l10n.cachedAt(
                        store.extranetSync.lastSyncedAt != null
                            ? _formatDateTime(
                                ZurichTime.toZurich(
                                  store.extranetSync.lastSyncedAt!,
                                ),
                              )
                            : '',
                      ),
                    ),
                    const SizedBox(height: BbcSpacing.md),
                  ],
                  HeroSummaryCard(
                    gradient: BBCBrandGradient.victoryGreen,
                    eyebrow: l10n.hoursEyebrow,
                    title: vm.summary?.activeCalculationBase?.workModelName ??
                        l10n.hoursTitle,
                    badgeText: store.extranetSync.freshness.isCached
                        ? l10n.cached
                        : null,
                    metrics: vm.accountMetrics,
                  ),
                  const SizedBox(height: BbcSpacing.md),
                  _buildTodaySection(context, c, vm, l10n),
                  const SizedBox(height: BbcSpacing.md),
                  if (vm.summary != null) ...[
                    _buildPeriodSummariesSection(context, c, vm.summary!, l10n),
                    const SizedBox(height: BbcSpacing.md),
                  ],
                  _buildMonthlyCompletionsSection(context, c, vm, l10n),
                  const SizedBox(height: BbcSpacing.md),
                  OutlinedButton(
                    style: BbcButtonStyles.secondary(context),
                    onPressed: store.openExtranetTimesheetWeb,
                    child: Row(
                      children: [
                        Expanded(child: Text(l10n.recordEditHours)),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: c.inkTertiary,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: BbcSpacing.lg),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTodaySection(
    BuildContext context,
    BbcColors c,
    WorkingHoursViewModel vm,
    L10n l10n,
  ) {
    final summary = vm.summary;
    final dailyTarget = summary?.effectiveDailyTargetMinutes ??
        WorkingHoursSummary.defaultDailyTargetMinutes;
    final records = vm.todayRecords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.today,
          trailing: summary != null
              ? Text(
                  WorkingHoursSummary.formatMinutes(summary.todayMinutes),
                  style: BbcTypography.tabular(
                    BbcTypography.cardTitle.copyWith(color: c.brandPrimary),
                  ),
                )
              : null,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: records.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.noEntriesToday,
                          style:
                              BbcTypography.body.copyWith(color: c.inkSecondary),
                        ),
                      ),
                      const SizedBox(width: BbcSpacing.xs),
                      Text(
                        l10n.targetPrefix(
                          WorkingHoursSummary.formatMinutes(dailyTarget),
                        ),
                        style: BbcTypography.tabular(
                          BbcTypography.caption.copyWith(color: c.inkTertiary),
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < records.length; i++) ...[
                      _buildTodayRecordRow(
                        c,
                        records[i],
                        dailyTarget: dailyTarget,
                        l10n: l10n,
                      ),
                      if (i < records.length - 1) const HairlineDivider(),
                    ],
                    if (summary != null) ...[
                      const HairlineDivider(),
                      Container(
                        color: c.surfaceSubtle,
                        padding: const EdgeInsets.symmetric(
                          horizontal: BbcSpacing.md,
                          vertical: 10,
                        ),
                        child: _buildProgressBarBlock(
                          c,
                          label: l10n.dailyTarget,
                          valueText:
                              '${WorkingHoursSummary.formatMinutes(summary.todayMinutes)} / ${WorkingHoursSummary.formatMinutes(dailyTarget)}',
                          fraction: dailyTarget > 0
                              ? (summary.todayMinutes / dailyTarget)
                                  .clamp(0.0, 1.0)
                              : 0.0,
                          barColor: c.positive,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildTodayRecordRow(
    BbcColors c,
    TimesheetRecord record, {
    required int dailyTarget,
    required L10n l10n,
  }) {
    final isCredit = _isSchoolCreditRecord(record);
    final creditLabel = _creditBadgeLabel(record);
    final mins = record.durationMinutes(dailyTargetMinutes: dailyTarget);
    final rangeText = (record.interval.from ?? '').isNotEmpty
        ? '${record.interval.from} - ${record.interval.to ?? l10n.ongoing}'
        : (creditLabel ?? l10n.today);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Row(
        children: [
          if (record.isOpenInterval) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: c.positive,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: BbcSpacing.xs),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    rangeText,
                    style: BbcTypography.tabular(
                      BbcTypography.bodyMedium.copyWith(
                        color: record.isOpenInterval
                            ? c.positive
                            : c.inkPrimary,
                      ),
                    ),
                  ),
                ),
                if (isCredit && creditLabel != null && rangeText != creditLabel) ...[
                  const SizedBox(width: BbcSpacing.xs),
                  Text(
                    creditLabel,
                    style: BbcTypography.caption.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (mins != null)
            Text(
              WorkingHoursSummary.formatMinutes(mins),
              style: BbcTypography.tabular(
                BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
            ),
        ],
      ),
    );
  }

  static const Set<String> _workCategories = {
    'work',
    'arbeit',
    'working',
    'arbeitszeit',
  };

  bool _isSchoolCreditRecord(TimesheetRecord record) {
    final type = record.interval.type?.toLowerCase() ?? '';
    final cat = record.category?.trim() ?? '';
    final isWorkCategory =
        cat.isNotEmpty && _workCategories.contains(cat.toLowerCase());
    if (isWorkCategory && type != 'days') {
      return false;
    }
    return type == 'days' ||
        (record.interval.from == null && record.interval.amount != null) ||
        (cat.isNotEmpty && !isWorkCategory);
  }

  String? _creditBadgeLabel(TimesheetRecord record) {
    final cat = record.category?.trim();
    if (cat != null &&
        cat.isNotEmpty &&
        !_workCategories.contains(cat.toLowerCase())) {
      return cat;
    }
    final type = record.interval.type?.toLowerCase();
    final amount = record.interval.amount;
    if (type == 'days' && amount != null) {
      final isDe = store.preferences.language == AppLanguage.german;
      final formatted = amount == amount.roundToDouble()
          ? amount.toInt().toString()
          : amount.toStringAsFixed(1);
      return isDe ? '$formatted Schultag' : '$formatted school day';
    }
    return null;
  }

  Widget _buildPeriodSummariesSection(
    BuildContext context,
    BbcColors c,
    WorkingHoursSummary summary,
    L10n l10n,
  ) {
    final weeklyTarget = summary.effectiveWeeklyTargetMinutes;
    final weekFraction =
        weeklyTarget > 0 ? (summary.weekMinutes / weeklyTarget).clamp(0.0, 1.0) : 0.0;

    final dailyTarget = summary.effectiveDailyTargetMinutes;
    final approxMonthTarget = dailyTarget * 21;
    final monthFraction = approxMonthTarget > 0
        ? (summary.monthMinutes / approxMonthTarget).clamp(0.0, 1.0)
        : 0.0;

    final base = summary.activeCalculationBase;
    final details = base == null
        ? ''
        : [
            if (base.workTimePercentage != null &&
                base.workTimePercentage!.isFinite)
              '${base.workTimePercentage!.round()}%',
            if (base.numberOfVacationDaysPerYear != null &&
                base.numberOfVacationDaysPerYear!.isFinite)
              '${base.numberOfVacationDaysPerYear!.round()} ${store.preferences.language == AppLanguage.german ? 'Ferientage/Jahr' : 'vacation days/yr'}',
            if (base.calendarName != null && base.calendarName!.isNotEmpty)
              base.calendarName!,
          ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.periodsWorkModel),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: _buildProgressBarBlock(
                  c,
                  label: l10n.thisWeek,
                  valueText:
                      '${WorkingHoursSummary.formatMinutes(summary.weekMinutes)} / ${WorkingHoursSummary.formatMinutes(weeklyTarget)}',
                  fraction: weekFraction,
                  barColor: c.brandPrimary,
                ),
              ),
              const HairlineDivider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: _buildProgressBarBlock(
                  c,
                  label: l10n.thisMonthLogged,
                  valueText: WorkingHoursSummary.formatMinutes(summary.monthMinutes),
                  fraction: monthFraction,
                  barColor: c.brandBlue,
                ),
              ),
              if (base != null) ...[
                const HairlineDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: BbcSpacing.md,
                    vertical: BbcSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        base.workModelName ?? l10n.periodsWorkModel,
                        style: BbcTypography.cardTitle
                            .copyWith(color: c.inkPrimary),
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          details,
                          style: BbcTypography.tabular(
                            BbcTypography.caption
                                .copyWith(color: c.inkSecondary),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressBarBlock(
    BbcColors c, {
    required String label,
    required String valueText,
    required double fraction,
    required Color barColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
            ),
            Text(
              valueText,
              style: BbcTypography.tabular(
                BbcTypography.captionBold.copyWith(color: c.inkPrimary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 5,
            backgroundColor: c.hairline,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthlyCompletionsSection(
    BuildContext context,
    BbcColors c,
    WorkingHoursViewModel vm,
    L10n l10n,
  ) {
    final completions = vm.monthlyCompletions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.monthlyCompletions),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: completions.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Text(
                    l10n.noCompletions,
                    style: BbcTypography.body.copyWith(color: c.inkSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < completions.length; i++) ...[
                      _buildCompletionRow(c, vm, completions[i], l10n),
                      if (i < completions.length - 1) const HairlineDivider(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildCompletionRow(
    BbcColors c,
    WorkingHoursViewModel vm,
    MonthlyCompletion completion,
    L10n l10n,
  ) {
    final title = completion.affectingDate != null
        ? l10n.formatMonthYear(ZurichTime.toZurich(completion.affectingDate!))
        : (completion.rawAffectingDate ?? 'Month');
    final flex = vm.flexSeconds(completion);
    final vac = completion.vacationAccount;
    final target = completion.reportURL ?? completion.frontendURL;

    final row = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: BbcSpacing.sm,
                  runSpacing: 2,
                  children: [
                    if (flex != null)
                      Text(
                        '${l10n.metricFlextime} ${WorkingHoursSummary.formatSeconds(flex)}',
                        style: BbcTypography.tabular(
                          BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                      ),
                    if (vac != null)
                      Text(
                        '${l10n.metricVacation} ${WorkingHoursSummary.formatDays(vac.computedSeconds, language: store.preferences.language)}',
                        style: BbcTypography.tabular(
                          BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: BbcSpacing.xs),
          SourceBadge(
            label: _localizedStateLabel(completion.state),
            color: _statusColor(c, completion.state),
          ),
          if (target != null) ...[
            const SizedBox(width: BbcSpacing.xs),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkTertiary),
          ],
        ],
      ),
    );

    if (target == null) return row;

    return InkWell(
      onTap: () => store.openExtranetURL(target, title: title),
      child: row,
    );
  }

  String _localizedStateLabel(MonthlyCompletionState state) {
    final isDe = store.preferences.language == AppLanguage.german;
    switch (state) {
      case MonthlyCompletionState.open:
        return isDe ? 'Offen' : 'Open';
      case MonthlyCompletionState.completed:
        return isDe ? 'Eingereicht' : 'Submitted';
      case MonthlyCompletionState.rejected:
        return isDe ? 'Abgelehnt' : 'Rejected';
      case MonthlyCompletionState.released:
        return isDe ? 'Freigegeben' : 'Released';
      case MonthlyCompletionState.unknown:
        return 'Status';
    }
  }

  Color _statusColor(BbcColors c, MonthlyCompletionState state) {
    switch (state) {
      case MonthlyCompletionState.released:
        return c.positive;
      case MonthlyCompletionState.completed:
        return c.brandBlue;
      case MonthlyCompletionState.rejected:
        return c.critical;
      case MonthlyCompletionState.open:
      case MonthlyCompletionState.unknown:
        return c.inkSecondary;
    }
  }

  static String _formatDateTime(DateTime date) {
    return DateFormat('d.M, H:mm').format(date);
  }
}
