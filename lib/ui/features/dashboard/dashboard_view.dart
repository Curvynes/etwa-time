import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import '../../core/ui_sheets.dart';
import '../courses/course_detail_view.dart';
import 'add_exam_sheet.dart';
import 'add_reminder_sheet.dart';
import 'dashboard_customize_sheet.dart';
import 'dashboard_view_model.dart';

/// Main overview tab displaying greeting hero metrics, SBB live commute, weather,
/// today's schedule, upcoming exams, reminders, Moodle deadlines, announcements, and quick courses.
class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  String? _expandedConnectionID;

  AppStore get _store => widget.store;

  void _openAddExamSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (_) => AddExamSheet(store: _store),
    );
  }

  void _openAddReminderSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (_) => AddReminderSheet(store: _store),
    );
  }

  void _openCustomizeSheet({bool focusCommute = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (_) => DashboardCustomizeSheet(
        store: _store,
        focusCommuteSection: focusCommute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final c = context.bbcColors;
        final vm = DashboardViewModel(_store);
        final l10n = vm.l10n;
        final isLoggedOutEverywhere = !_store.hasAnyConnection &&
            !_store.preferences.isOutlookConnected &&
            !_store.preferences.tam.isConnected &&
            !_store.preferences.tam.vocationalIsConnected;

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            leading: IconButton(
              icon: Icon(Icons.tune_rounded, color: c.brandPrimary),
              tooltip: l10n.customizeOverview,
              onPressed: _openCustomizeSheet,
            ),
            title: Text(l10n.navOverview),
            actions: [
              if (_store.isAnySyncing)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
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
                onPressed: () => _store.openSettings(),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => _store.refreshAll(manual: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                ..._buildStatusBanners(c, l10n),
                if (!vm.hasAnyOverviewContent) ...[
                  EmptyStateView(
                    icon: Icons.account_circle_outlined,
                    title: l10n.connectPromptTitle,
                    message: l10n.connectPromptBody,
                    actionTitle: l10n.navConnectAccounts,
                    onAction: () => _store.isShowingConnectionSheet = true,
                  ),
                  const SizedBox(height: BbcSpacing.sm),
                  _buildCustomizeOverviewButton(context, c, l10n),
                ] else ...[
                  for (final kind in vm.enabledWidgets) ...[
                    _buildWidgetSection(context, c, vm, l10n, kind),
                  ],
                  if (isLoggedOutEverywhere)
                    _buildCustomizeOverviewButton(context, c, l10n),
                ],
                const SizedBox(height: BbcSpacing.lg),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomizeOverviewButton(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    return OutlinedButton(
      style: BbcButtonStyles.secondary(context),
      onPressed: _openCustomizeSheet,
      child: Row(
        children: [
          Icon(Icons.tune_rounded, size: 18, color: c.brandPrimary),
          const SizedBox(width: BbcSpacing.xs),
          Expanded(child: Text(l10n.customizeOverview)),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: c.inkTertiary,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildStatusBanners(BbcColors c, L10n l10n) {
    final banners = <Widget>[];
    final availableUpdate = _store.availableAppUpdate;
    if (availableUpdate != null && !_store.dismissedUpdateBanner) {
      final isDe = _store.preferences.language == AppLanguage.german;
      final titleText = l10n.updateAvailableTitle(availableUpdate.version);
      final statusMsg = _store.appUpdateStatusMessage;
      final firstChangelogLine = availableUpdate.changelogLines.isNotEmpty
          ? availableUpdate.changelogLines.first
          : null;
      final subtitle = _store.isDownloadingAppUpdate
          ? l10n.downloadingUpdateLabel(
              (_store.appUpdateDownloadProgress * 100).round(),
            )
          : (statusMsg != null && statusMsg != titleText
              ? statusMsg
              : (firstChangelogLine ??
                  (isDe
                      ? 'Tippe auf Installieren für die neue APK.'
                      : 'Tap Install to get the latest APK.')));
      banners.add(
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    size: 18,
                    color: c.brandPrimary,
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      l10n.updateAvailableTitle(availableUpdate.version),
                      style: BbcTypography.captionBold.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: c.inkTertiary,
                    ),
                    tooltip: isDe ? 'Ausblenden' : 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: _store.dismissUpdateBanner,
                  ),
                ],
              ),
              Text(
                subtitle,
                style: BbcTypography.caption.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: BbcSpacing.xs),
              if (_store.isDownloadingAppUpdate)
                LinearProgressIndicator(
                  value: _store.appUpdateDownloadProgress > 0
                      ? _store.appUpdateDownloadProgress
                      : null,
                )
              else
                Wrap(
                  spacing: BbcSpacing.xs,
                  runSpacing: BbcSpacing.xs,
                  children: [
                    FilledButton(
                      style: BbcButtonStyles.compactPrimary(context),
                      onPressed: () =>
                          unawaited(_store.downloadAndInstallAppUpdate()),
                      child: Text(l10n.installUpdateLabel),
                    ),
                    OutlinedButton(
                      style: BbcButtonStyles.compactNeutral(context),
                      onPressed: () => unawaited(
                        UpdateChangelogSheet.show(
                          context,
                          store: _store,
                          release: availableUpdate,
                        ),
                      ),
                      child: Text(l10n.viewMoreLabel),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
    }
    if (_store.isOffline) {
      final lastSync = _store.lastOverallSyncDate;
      banners.add(
        StatusBanner(
          severity: StatusSeverity.warning,
          message: l10n.offlineCachedMessage(
            lastSync != null
                ? _formatShortDateTime(ZurichTime.toZurich(lastSync))
                : null,
          ),
        ),
      );
    } else if (_store.extranetConnection.kind ==
        PlatformConnectionKind.sessionExpired) {
      banners.add(
        StatusBanner(
          severity: StatusSeverity.error,
          message: 'Extranet ${l10n.expired.toLowerCase()}.',
          actionTitle: l10n.signIn,
          onAction: _store.beginExtranetSignIn,
        ),
      );
    } else if (_store.moodleConnection.kind ==
        PlatformConnectionKind.sessionExpired) {
      banners.add(
        StatusBanner(
          severity: StatusSeverity.error,
          message: 'Moodle ${l10n.expired.toLowerCase()}.',
          actionTitle: l10n.signIn,
          onAction: _store.beginMoodleSSOSignIn,
        ),
      );
    } else {
      final error =
          _store.extranetSync.lastError ?? _store.moodleSync.lastError;
      if (error != null) {
        banners.add(
          StatusBanner(
            severity: StatusSeverity.error,
            message: error,
            actionTitle: l10n.retry,
            onAction: () => _store.refreshAll(manual: true),
          ),
        );
      }
    }

    if (banners.isEmpty) return const [];
    return [...banners, const SizedBox(height: BbcSpacing.md)];
  }

  Widget _buildWidgetSection(
    BuildContext context,
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
    DashboardWidgetKind kind,
  ) {
    final Widget section;
    switch (kind) {
      case DashboardWidgetKind.summary:
        section = HeroSummaryCard(
          gradient: BBCBrandGradient.mysticBlue,
          eyebrow: vm.headerDateText.toUpperCase(),
          title: vm.heroTitle,
          badgeText: vm.syncBadgeText,
          metrics: vm.keyMetrics,
        );
      case DashboardWidgetKind.trainToday:
        section = _buildTrainTodaySection(c, vm, l10n);
      case DashboardWidgetKind.weather:
        section = _buildWeatherSection(c, l10n);
      case DashboardWidgetKind.calendarToday:
        section = _buildTodayAndNextSection(c, vm, l10n);
      case DashboardWidgetKind.upcomingExams:
        section = _buildUpcomingExamsSection(c, vm, l10n);
      case DashboardWidgetKind.reminders:
        section = _buildRemindersSection(c, vm, l10n);
      case DashboardWidgetKind.upcomingDeadlines:
        section = _buildUpcomingDeadlinesSection(c, vm, l10n);
      case DashboardWidgetKind.announcements:
        section = _buildRecentAnnouncementsSection(c, vm, l10n);
      case DashboardWidgetKind.quickCourses:
        section = _buildQuickCoursesSection(context, c, vm, l10n);
    }

    if (section is SizedBox) return section;
    return Padding(
      padding: const EdgeInsets.only(bottom: BbcSpacing.md),
      child: section,
    );
  }

  // MARK: - Today & Next Up

  Widget _buildTodayAndNextSection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final sourceEvents =
        vm.todayEvents.isEmpty ? vm.upcomingEvents : vm.todayEvents;
    final items = sourceEvents.take(5).toList();
    final cancelledCount = items.where((e) => e.isCancelled).length;
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.todayAndNextUp,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cancelledCount > 0) ...[
                _cancellationsCountBadge(c, l10n, cancelledCount),
                const SizedBox(width: BbcSpacing.xs),
              ],
              TextButton(
                onPressed: () => _store.selectedTab = AppTab.calendar,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  l10n.tabCalendar,
                  style: BbcTypography.captionBold
                      .copyWith(color: c.brandPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Text(
                    l10n.noUpcomingEventsDash,
                    style: BbcTypography.body.copyWith(color: c.inkSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      _buildCalendarEventRow(c, l10n, items[i], now),
                      if (i < items.length - 1) const HairlineDivider(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildCalendarEventRow(
    BbcColors c,
    L10n l10n,
    UnifiedCalendarEvent event,
    DateTime now,
  ) {
    final isToday = ZurichTime.isSameZurichDay(event.startDate, now);
    final timeStr = event.isAllDay
        ? l10n.allDay
        : ZurichTime.formatHHmm(event.startDate);
    final sub = [event.subtitle, event.location]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .join(' · ');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _store.openCalendarOnEvent(event),
        child: CancelledAlertSurface(
          isCancelled: event.isCancelled,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: _sourceColor(c, event.source),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: BbcSpacing.sm),
                SizedBox(
                  width: 58,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        timeStr,
                        style: BbcTypography.tabular(
                          BbcTypography.bodyMedium.copyWith(
                            color: c.inkPrimary,
                            decoration: event.isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      if (!isToday)
                        Text(
                          _formatShortDate(ZurichTime.toZurich(event.startDate)),
                          style: BbcTypography.tabular(
                            BbcTypography.caption.copyWith(color: c.inkTertiary),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: BbcSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (event.isCancelled) ...[
                        CancelledPill(label: l10n.lessonCancelledBadge),
                        const SizedBox(height: 3),
                      ],
                      Text(
                        event.title,
                        style: BbcTypography.cardTitle.copyWith(
                          color: c.inkPrimary,
                          decoration: event.isCancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: BbcSpacing.xs),
                Text(
                  event.source.displayLabel,
                  style: BbcTypography.micro.copyWith(
                    color: _sourceColor(c, event.source),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // MARK: - Train Today (SBB + Manual)

  Widget _buildTrainTodaySection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final commute = _store.preferences.commute;
    final connections = vm.displayedSBBConnections;
    final cancelledCount = commute.mode == CommuteMode.sbbAPI
        ? (commute.hasConfiguredRoute && commute.hasAnyPeriodEnabled
            ? connections.where((conn) => conn.isCancelled).length
            : 0)
        : commute.manualTrains.where(_isManualTrainCancelled).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.trainTodayTitle,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cancelledCount > 0) ...[
                _cancellationsCountBadge(c, l10n, cancelledCount),
                const SizedBox(width: BbcSpacing.xs),
              ],
              if (commute.mode == CommuteMode.sbbAPI &&
                  commute.hasConfiguredRoute &&
                  commute.hasBothPeriodsEnabled)
                IconButton(
                  icon: Icon(
                    Icons.swap_horiz_rounded,
                    size: 20,
                    color: c.brandPrimary,
                  ),
                  tooltip: l10n.reverseDirectionLabel,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  padding: const EdgeInsets.all(6),
                  onPressed: () {
                    setState(() => _expandedConnectionID = null);
                    _store.swapCommuteDirection();
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: _buildTrainCardBody(c, vm, l10n, commute, connections),
        ),
      ],
    );
  }

  Widget _buildTrainCardBody(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
    CommutePreferences commute,
    List<SBBConnection> connections,
  ) {
    if (commute.mode == CommuteMode.manual) {
      if (commute.manualTrains.isEmpty) {
        return _buildNoTrainsConfiguredState(c, l10n);
      }
      return Column(
        children: [
          for (var i = 0; i < commute.manualTrains.length; i++) ...[
            _buildManualTrainRow(c, l10n, commute.manualTrains[i]),
            if (i < commute.manualTrains.length - 1) const HairlineDivider(),
          ],
        ],
      );
    }

    if (!commute.hasConfiguredRoute) {
      return _buildNoTrainsConfiguredState(c, l10n);
    }

    if (!commute.hasAnyPeriodEnabled) {
      return _buildNoCommuteTimeState(c, l10n);
    }

    final singlePeriodTimeLabel = !commute.hasBothPeriodsEnabled &&
            commute.activeQueryTime != null
        ? (commute.activeQueryIsArrival
            ? '<= ${commute.activeQueryTime}'
            : '>= ${commute.activeQueryTime}')
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (commute.hasBothPeriodsEnabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BbcSpacing.md,
              BbcSpacing.sm,
              BbcSpacing.md,
              BbcSpacing.xs,
            ),
            child: _buildCommutePeriodBar(c, l10n, commute),
          ),
        Container(
          color: c.surfaceSubtle,
          padding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.md,
            vertical: BbcSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${commute.activeFromStation} -> ${commute.activeToStation}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                  ),
                ),
              ),
              if (singlePeriodTimeLabel != null) ...[
                const SizedBox(width: BbcSpacing.xs),
                Text(
                  singlePeriodTimeLabel,
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                  ),
                ),
              ],
              if (_store.sbbSync.isSyncing) ...[
                const SizedBox(width: BbcSpacing.xs),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
        ),
        const HairlineDivider(),
        if (_store.sbbSync.lastError != null && connections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(BbcSpacing.md),
            child: Text(
              _store.sbbSync.lastError!,
              style: BbcTypography.caption.copyWith(color: c.critical),
            ),
          )
        else if (connections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(BbcSpacing.md),
            child: Text(
              l10n.noData,
              style: BbcTypography.body.copyWith(color: c.inkSecondary),
            ),
          )
        else
          for (var i = 0; i < connections.length; i++) ...[
            _buildSbbConnectionRow(
              c,
              l10n,
              connections[i],
              isPreferred:
                  commute.preferredTrainSignature == connections[i].signature,
            ),
            if (i < connections.length - 1) const HairlineDivider(),
          ],
      ],
    );
  }

  Widget _buildManualTrainRow(
    BbcColors c,
    L10n l10n,
    ManualTrainEntry train,
  ) {
    final isCancelled = _isManualTrainCancelled(train);
    return CancelledAlertSurface(
      isCancelled: isCancelled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCancelled) ...[
            _trainCancelledBanner(c, l10n),
            const SizedBox(height: 6),
          ],
          IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 3,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: c.critical,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: BbcSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SbbLineBadge(
                            line: train.line.isEmpty ? 'SBB' : train.line,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${train.fromStation} -> ${train.toStation}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BbcTypography.cardTitle
                                  .copyWith(color: c.inkPrimary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${train.departureTime} - ${train.arrivalTime}',
                        style: BbcTypography.tabular(
                          BbcTypography.caption.copyWith(
                            color: isCancelled ? c.inkPrimary : c.inkSecondary,
                            decoration: isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (train.platform.isNotEmpty)
                  Text(
                    '${l10n.platformAbbrev} ${train.platform}',
                    style: BbcTypography.tabular(
                      BbcTypography.captionBold
                          .copyWith(color: c.inkSecondary),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommutePeriodBar(
    BbcColors c,
    L10n l10n,
    CommutePreferences commute,
  ) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final period in CommuteLegPeriod.values)
            Expanded(
              child: _buildCommutePeriodSegment(c, l10n, commute, period),
            ),
        ],
      ),
    );
  }

  Widget _buildCommutePeriodSegment(
    BbcColors c,
    L10n l10n,
    CommutePreferences commute,
    CommuteLegPeriod period,
  ) {
    final isSelected = commute.effectiveActivePeriod == period;
    final label = switch (period) {
      CommuteLegPeriod.morning =>
        '${l10n.commuteMorning}${commute.useMorningArrivalTime ? ' · <= ${commute.morningArrivalTime}' : ''}',
      CommuteLegPeriod.evening =>
        '${l10n.commuteEvening}${commute.useEveningDepartureTime ? ' · >= ${commute.eveningDepartureTime}' : ''}',
    };

    return InkWell(
      onTap: () {
        if (isSelected) return;
        setState(() => _expandedConnectionID = null);
        _store.setCommutePeriod(period);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? c.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: isSelected
              ? Border.all(color: c.hairline, width: BbcBorder.hairline)
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              period == CommuteLegPeriod.morning
                  ? Icons.wb_twilight_rounded
                  : Icons.nights_stay_outlined,
              size: 13,
              color: isSelected ? c.inkPrimary : c.inkSecondary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BbcTypography.tabular(
                  BbcTypography.captionBold.copyWith(
                    color: isSelected ? c.inkPrimary : c.inkSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSbbConnectionRow(
    BbcColors c,
    L10n l10n,
    SBBConnection connection, {
    required bool isPreferred,
  }) {
    final isExpanded = _expandedConnectionID == connection.id;
    final depDate = connection.from.departureDate;
    final arrDate = connection.to.arrivalDate;
    final depText = depDate != null ? ZurichTime.formatHHmm(depDate) : '-';
    final arrText = arrDate != null ? ZurichTime.formatHHmm(arrDate) : '-';
    final delayMins = connection.to.delay ?? connection.from.delay ?? 0;
    final transfersCount = (connection.transfers ?? 0) >
            (connection.transitSections.length - 1).clamp(0, 99)
        ? (connection.transfers ?? 0)
        : (connection.transitSections.length - 1).clamp(0, 99);
    final lineTags = _connectionLineTags(connection);

    return CancelledAlertSurface(
      isCancelled: connection.isCancelled,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _expandedConnectionID = isExpanded ? null : connection.id;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (connection.isCancelled) ...[
                    _trainCancelledBanner(c, l10n),
                    const SizedBox(height: BbcSpacing.xs),
                  ],
                  Row(
                    children: [
                      Text(
                        depText,
                        style: BbcTypography.tabular(
                          BbcTypography.sectionTitle.copyWith(
                            fontSize: 18,
                            color: c.inkPrimary,
                            decoration: connection.isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: BbcSpacing.sm),
                      Expanded(
                        child: _buildSbbRouteTrack(
                          c,
                          l10n,
                          duration: connection.formattedDuration,
                          transfers: transfersCount,
                        ),
                      ),
                      const SizedBox(width: BbcSpacing.sm),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            arrText,
                            style: BbcTypography.tabular(
                              BbcTypography.sectionTitle.copyWith(
                                fontSize: 18,
                                color: c.inkPrimary,
                                decoration: connection.isCancelled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (delayMins > 0 && !connection.isCancelled) ...[
                            const SizedBox(width: 3),
                            Text(
                              "+$delayMins'",
                              style: BbcTypography.tabular(
                                BbcTypography.captionBold
                                    .copyWith(color: c.warning),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: BbcSpacing.xs),
                  Row(
                    children: [
                      Flexible(child: SbbLineStrip(lines: lineTags)),
                      if (connection.effectiveDeparturePlatform != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '${l10n.platformAbbrev} ${connection.effectiveDeparturePlatform}',
                          style: BbcTypography.tabular(
                            BbcTypography.captionBold.copyWith(
                              color: connection.isDeparturePlatformChanged
                                  ? c.warning
                                  : c.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                      if (isPreferred) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.push_pin_rounded,
                          size: 13,
                          color: c.brandPrimary,
                        ),
                      ],
                      const Spacer(),
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: c.inkTertiary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                BbcSpacing.md,
                0,
                BbcSpacing.md,
                BbcSpacing.sm,
              ),
              child: _buildSbbExpandedItinerary(
                c,
                l10n,
                connection,
                isPreferred: isPreferred,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSbbRouteTrack(
    BbcColors c,
    L10n l10n, {
    required String? duration,
    required int transfers,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          duration ?? '-',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BbcTypography.tabular(
            BbcTypography.micro.copyWith(color: c.inkSecondary),
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          height: 8,
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: c.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.inkSecondary, width: 1.5),
                ),
              ),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(height: 2, color: c.hairline),
                    if (transfers > 0)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (var i = 0; i < transfers.clamp(0, 3); i++)
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: c.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: c.brandPrimary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: transfers == 0 ? c.positive : c.inkSecondary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          transfers > 0
              ? '${transfers}x ${l10n.transferLabel}'
              : l10n.directLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BbcTypography.tabular(
            BbcTypography.micro.copyWith(
              color: transfers > 0 ? c.inkSecondary : c.positive,
            ),
          ),
        ),
      ],
    );
  }

  List<String> _connectionLineTags(SBBConnection connection) {
    final transits = connection.transitSections;
    if (transits.isNotEmpty) {
      final tags = <String>[];
      for (var i = 0; i < transits.length; i++) {
        final journey = transits[i].journey;
        if (journey != null) {
          tags.add(connection.displayLineForTransitIndex(i, journey));
        }
      }
      if (tags.isNotEmpty) return tags;
    }
    if (connection.products != null && connection.products!.isNotEmpty) {
      return connection.products!;
    }
    return [connection.primaryProduct];
  }

  Widget _buildSbbExpandedItinerary(
    BbcColors c,
    L10n l10n,
    SBBConnection connection, {
    required bool isPreferred,
  }) {
    final legs = _legBreakdownItems(connection);

    return Container(
      padding: const EdgeInsets.all(BbcSpacing.sm),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.hairline, width: BbcBorder.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.showStopsDetails.toUpperCase(),
                  style: BbcTypography.micro.copyWith(color: c.inkTertiary),
                ),
              ),
              InkWell(
                onTap: () {
                  _store.updatePreferences((prefs) {
                    prefs.commute.preferredTrainSignature =
                        isPreferred ? null : connection.signature;
                  });
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPreferred
                          ? Icons.push_pin_outlined
                          : Icons.push_pin_rounded,
                      size: 13,
                      color: isPreferred ? c.inkSecondary : c.brandPrimary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isPreferred
                          ? l10n.clearPreferredTrain
                          : l10n.preferredTrainLabel,
                      style: BbcTypography.micro.copyWith(
                        color: isPreferred ? c.inkSecondary : c.brandPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: BbcSpacing.xs),
          const HairlineDivider(),
          const SizedBox(height: BbcSpacing.xs),
          for (var i = 0; i < legs.length; i++) ...[
            _buildLegWidget(c, l10n, legs[i]),
            if (i < legs.length - 1) const SizedBox(height: BbcSpacing.xs),
          ],
        ],
      ),
    );
  }

  Widget _buildLegWidget(
    BbcColors c,
    L10n l10n,
    _SbbLegItem leg,
  ) {
    switch (leg) {
      case _SbbTransitLeg():
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stationStopRow(
              c,
              l10n,
              time: leg.depTime,
              stationName: leg.fromName,
              platform: leg.depPlatform,
              platformChanged: leg.depPlatformChanged,
              isDeparture: true,
            ),
            Row(
              children: [
                const SizedBox(width: 40),
                const SizedBox(width: BbcSpacing.xs),
                SizedBox(
                  width: 10,
                  child: Center(
                    child: Container(
                      width: 2,
                      height: 22,
                      color: c.critical.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                const SizedBox(width: BbcSpacing.xs),
                SbbLineBadge(line: leg.line),
                if (leg.direction != null && leg.direction!.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '-> ${leg.direction}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.micro.copyWith(color: c.inkTertiary),
                    ),
                  ),
                ],
              ],
            ),
            _stationStopRow(
              c,
              l10n,
              time: leg.arrTime,
              stationName: leg.toName,
              platform: leg.arrPlatform,
              platformChanged: leg.arrPlatformChanged,
              isDeparture: false,
            ),
          ],
        );
      case _SbbTransferLeg():
        final parts = <String>['${l10n.transferLabel}: ${leg.station}'];
        if (leg.fromPlatform != null && leg.toPlatform != null) {
          parts.add(
            '${l10n.platformAbbrev} ${leg.fromPlatform} -> ${l10n.platformAbbrev} ${leg.toPlatform}',
          );
        } else if (leg.fromPlatform != null) {
          parts.add('${l10n.platformAbbrev} ${leg.fromPlatform}');
        } else if (leg.toPlatform != null) {
          parts.add('${l10n.platformAbbrev} ${leg.toPlatform}');
        }
        if (leg.walkMinutes != null) {
          parts.add('${l10n.walkLabel} ${leg.walkMinutes} min');
        } else if (leg.waitMinutes != null && leg.waitMinutes! > 0) {
          parts.add('${leg.waitMinutes} min');
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: c.brandPrimary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(Icons.swap_horiz_rounded, size: 13, color: c.brandPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  parts.join(' · '),
                  style: BbcTypography.tabular(
                    BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ),
              ),
            ],
          ),
        );
      case _SbbWalkLeg():
        final walkText = leg.minutes != null
            ? '${l10n.walkLabel} ${leg.minutes} min'
            : l10n.walkLabel;
        return Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(
            children: [
              Icon(Icons.directions_walk_rounded,
                  size: 13, color: c.inkTertiary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$walkText · ${leg.fromName} -> ${leg.toName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BbcTypography.tabular(
                    BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _stationStopRow(
    BbcColors c,
    L10n l10n, {
    required String time,
    required String stationName,
    required String? platform,
    required bool platformChanged,
    required bool isDeparture,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 40,
          child: Text(
            time,
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: c.inkPrimary),
            ),
          ),
        ),
        const SizedBox(width: BbcSpacing.xs),
        SizedBox(
          width: 10,
          child: Center(
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: isDeparture ? c.critical : c.surface,
                shape: BoxShape.circle,
                border: isDeparture
                    ? null
                    : Border.all(color: c.critical, width: 1.5),
              ),
            ),
          ),
        ),
        const SizedBox(width: BbcSpacing.xs),
        Expanded(
          child: Text(
            stationName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BbcTypography.captionBold.copyWith(color: c.inkPrimary),
          ),
        ),
        if (platform != null) ...[
          const SizedBox(width: 4),
          Text(
            '${l10n.platformAbbrev} $platform',
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(
                color: platformChanged ? c.warning : c.inkSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }

  List<_SbbLegItem> _legBreakdownItems(SBBConnection connection) {
    final sections = connection.sections;
    if (sections == null || sections.isEmpty) {
      final depDate = connection.from.departureDate;
      final arrDate = connection.to.arrivalDate;
      return [
        _SbbTransitLeg(
          line: connection.primaryProduct,
          direction: null,
          depTime: depDate != null ? ZurichTime.formatHHmm(depDate) : '-',
          arrTime: arrDate != null ? ZurichTime.formatHHmm(arrDate) : '-',
          fromName: connection.from.station.name,
          toName: connection.to.station.name,
          depPlatform: connection.from.effectivePlatform,
          depPlatformChanged: connection.from.isPlatformChanged,
          arrPlatform: connection.to.effectivePlatform,
          arrPlatformChanged: connection.to.isPlatformChanged,
        ),
      ];
    }

    final items = <_SbbLegItem>[];
    var index = 0;
    var transitIndex = 0;

    while (index < sections.length) {
      final section = sections[index];
      if (section.journey != null) {
        final journey = section.journey!;
        final depDate = section.departure.departureDate;
        final arrDate = section.arrival.arrivalDate;
        final cleanDirection = journey.to?.trim();
        final line = connection.displayLineForTransitIndex(transitIndex, journey);
        transitIndex++;

        items.add(
          _SbbTransitLeg(
            line: line,
            direction:
                (cleanDirection == null || cleanDirection.isEmpty) ? null : cleanDirection,
            depTime: depDate != null ? ZurichTime.formatHHmm(depDate) : '-',
            arrTime: arrDate != null ? ZurichTime.formatHHmm(arrDate) : '-',
            fromName: section.departure.station.name,
            toName: section.arrival.station.name,
            depPlatform: section.departure.effectivePlatform,
            depPlatformChanged: section.departure.isPlatformChanged,
            arrPlatform: section.arrival.effectivePlatform,
            arrPlatformChanged: section.arrival.isPlatformChanged,
          ),
        );

        if (index + 1 < sections.length) {
          final next = sections[index + 1];
          if (next.journey != null) {
            items.add(
              _SbbTransferLeg(
                station: section.arrival.station.name,
                fromPlatform: section.arrival.effectivePlatform,
                toPlatform: next.departure.effectivePlatform,
                waitMinutes: _transferWaitMinutes(
                  section.arrival.arrivalDate,
                  next.departure.departureDate,
                ),
              ),
            );
          } else if (next.isWalk &&
              index + 2 < sections.length &&
              sections[index + 2].journey != null) {
            final following = sections[index + 2];
            items.add(
              _SbbTransferLeg(
                station: section.arrival.station.name,
                fromPlatform: section.arrival.effectivePlatform,
                toPlatform: following.departure.effectivePlatform,
                walkMinutes: next.walk?.minutes,
                waitMinutes: _transferWaitMinutes(
                  section.arrival.arrivalDate,
                  following.departure.departureDate,
                ),
              ),
            );
            index++;
          }
        }
      } else if (section.isWalk) {
        items.add(
          _SbbWalkLeg(
            minutes: section.walk?.minutes,
            fromName: section.departure.station.name,
            toName: section.arrival.station.name,
          ),
        );
      }
      index++;
    }

    return items;
  }

  int? _transferWaitMinutes(DateTime? arrival, DateTime? nextDeparture) {
    if (arrival == null || nextDeparture == null) return null;
    final mins = nextDeparture.difference(arrival).inSeconds / 60.0;
    if (!mins.isFinite) return null;
    final rounded = mins.round();
    return rounded > 0 ? rounded : null;
  }

  bool _isManualTrainCancelled(ManualTrainEntry train) {
    final haystack = '${train.line} ${train.platform}'.toLowerCase();
    return haystack.contains('ausfall') ||
        haystack.contains('cancelled') ||
        haystack.contains('canceled');
  }

  Widget _trainCancelledBanner(BbcColors c, L10n l10n) {
    return Row(
      children: [
        CancelledPill(label: l10n.trainCancelledBadge),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            l10n.trainCancelledFallbackHint,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
        ),
      ],
    );
  }

  Widget _cancellationsCountBadge(BbcColors c, L10n l10n, int count) {
    return Text(
      l10n.cancellationsCountBadge(count),
      style: BbcTypography.tabular(
        BbcTypography.captionBold.copyWith(color: c.sbbRed),
      ),
    );
  }

  // MARK: - Weather

  Widget _buildWeatherSection(BbcColors c, L10n l10n) {
    final home = _store.preferences.weather.homePlace;
    final work = _store.preferences.weather.workplacePlace;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.weatherTitle,
          trailing: IconButton(
            icon: _store.weatherSync.isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    size: 20,
                    color: c.brandPrimary,
                  ),
            tooltip: l10n.retry,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: const EdgeInsets.all(6),
            onPressed: _store.weatherSync.isSyncing
                ? null
                : () => _store.refreshWeather(),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        if (home == null && work == null)
          BbcCard(
            padding: EdgeInsets.zero,
            child: _configureWidgetRow(c, prompt: l10n.configureWeatherPrompt),
          )
        else if (home != null && work != null)
          LayoutBuilder(
            builder: (context, constraints) {
              final homeTile = _buildWeatherTile(
                c,
                l10n,
                roleLabel: l10n.homeWeatherLabel,
                place: home,
                snapshot: _store.homeWeather,
              );
              final workTile = _buildWeatherTile(
                c,
                l10n,
                roleLabel: l10n.workplaceWeatherLabel,
                place: work,
                snapshot: _store.workplaceWeather,
              );
              if (constraints.maxWidth < 300) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    homeTile,
                    const SizedBox(height: BbcSpacing.sm),
                    workTile,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: homeTile),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(child: workTile),
                ],
              );
            },
          )
        else if (home != null)
          _buildWeatherTile(
            c,
            l10n,
            roleLabel: l10n.homeWeatherLabel,
            place: home,
            snapshot: _store.homeWeather,
          )
        else if (work != null)
          _buildWeatherTile(
            c,
            l10n,
            roleLabel: l10n.workplaceWeatherLabel,
            place: work,
            snapshot: _store.workplaceWeather,
          ),
      ],
    );
  }

  Widget _buildWeatherTile(
    BbcColors c,
    L10n l10n, {
    required String roleLabel,
    required SavedWeatherPlace place,
    required WeatherSnapshot? snapshot,
  }) {
    BBCCampus? campus;
    for (final item in BBCCampus.values) {
      if (item.weatherPlace.id == place.id) {
        campus = item;
        break;
      }
    }

    final isDe = _store.preferences.language == AppLanguage.german;
    final isSyncing = _store.weatherSync.isSyncing;
    final lastError = _store.weatherSync.lastError;

    return BbcCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  roleLabel.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BbcTypography.micro.copyWith(color: c.inkTertiary),
                ),
              ),
              if (snapshot != null)
                Icon(
                  _weatherIcon(snapshot.weatherCode),
                  size: 18,
                  color: c.brandBlue,
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (campus != null) ...[
            Text(
              campus.displayName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
            ),
            Text(
              campus.workplaceLabel,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.micro.copyWith(color: c.inkSecondary),
            ),
          ] else ...[
            Text(
              place.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
            ),
            if (place.postalCode != null &&
                place.postalCode!.isNotEmpty &&
                !place.name.startsWith(place.postalCode!))
              Text(
                '${place.postalCode} ${place.name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BbcTypography.micro.copyWith(color: c.inkSecondary),
              )
            else if (place.subtitle.isNotEmpty)
              Text(
                place.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BbcTypography.micro.copyWith(color: c.inkTertiary),
              ),
          ],
          const SizedBox(height: 6),
          if (snapshot != null) ...[
            Text(
              snapshot.temperatureC.isFinite
                  ? '${snapshot.temperatureC.round()}°C'
                  : '-',
              style: BbcTypography.tabular(
                BbcTypography.metricValue.copyWith(color: c.inkPrimary),
              ),
            ),
            Text(
              WeatherConditionMapper.descriptionFor(
                snapshot.weatherCode,
                _store.preferences.language,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              [
                if (snapshot.highC != null &&
                    snapshot.lowC != null &&
                    snapshot.highC!.isFinite &&
                    snapshot.lowC!.isFinite)
                  '${snapshot.lowC!.round()}°/${snapshot.highC!.round()}°',
                if (snapshot.precipitationProbability != null)
                  '${snapshot.precipitationProbability}%',
              ].join(' · '),
              style: BbcTypography.tabular(
                BbcTypography.caption.copyWith(color: c.inkTertiary),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              snapshot.sourceLabel ?? l10n.meteoSwissAttribution,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.micro.copyWith(color: c.inkTertiary),
            ),
          ] else if (isSyncing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (lastError != null && lastError.isNotEmpty) ...[
            Text(
              lastError,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.caption.copyWith(color: c.critical),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => _store.refreshWeather(),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                isDe ? 'Erneut versuchen' : 'Try again',
                style:
                    BbcTypography.captionBold.copyWith(color: c.brandPrimary),
              ),
            ),
          ] else
            Text(
              '-',
              style: BbcTypography.metricValue.copyWith(color: c.inkTertiary),
            ),
        ],
      ),
    );
  }

  static IconData _weatherIcon(int code) {
    switch (code) {
      case 0:
        return Icons.wb_sunny_rounded;
      case 1:
      case 2:
        return Icons.wb_cloudy_outlined;
      case 3:
        return Icons.cloud_rounded;
      case 45:
      case 48:
        return Icons.foggy;
      case 51:
      case 53:
      case 55:
      case 56:
      case 57:
        return Icons.grain_rounded;
      case 61:
      case 63:
      case 65:
      case 66:
      case 67:
      case 80:
      case 81:
      case 82:
        return Icons.water_drop_rounded;
      case 71:
      case 73:
      case 75:
      case 77:
      case 85:
      case 86:
        return Icons.ac_unit_rounded;
      case 95:
      case 96:
      case 99:
        return Icons.thunderstorm_rounded;
      default:
        return Icons.cloud_rounded;
    }
  }

  // MARK: - Upcoming Exams

  Widget _buildUpcomingExamsSection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final exams = vm.upcomingExams;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.upcomingExamsTitle,
          trailing: TextButton(
            onPressed: _openAddExamSheet,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_rounded, size: 16),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    l10n.addExamLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: exams.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Text(
                    l10n.noUpcomingExams,
                    style: BbcTypography.body.copyWith(color: c.inkSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < exams.length; i++) ...[
                      _buildExamRow(c, exams[i]),
                      if (i < exams.length - 1) const HairlineDivider(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildExamRow(BbcColors c, UnifiedCalendarEvent exam) {
    final sub = [exam.subtitle, exam.location]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .join(' · ');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => _store.openCalendarOnEvent(exam),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.md,
            vertical: BbcSpacing.sm,
          ),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 3,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: c.critical,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: BbcSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exam.title,
                        style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: BbcSpacing.xs),
                Text(
                  _formatShortDateTime(ZurichTime.toZurich(exam.startDate)),
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(color: c.critical),
                  ),
                ),
                if (exam.id.startsWith('manual-exam-'))
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: c.inkTertiary,
                    ),
                    onPressed: () {
                      _store.updatePreferences((prefs) {
                        prefs.manualExams.removeWhere(
                          (e) => 'manual-exam-${e.id}' == exam.id,
                        );
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // MARK: - Reminders

  Widget _buildRemindersSection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final reminders = vm.orderedReminders;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.remindersTitle,
          trailing: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: BbcSpacing.xs,
            runSpacing: 2,
            children: [
              if (vm.openRemindersCount > 0)
                Text(
                  l10n.openRemindersCount(vm.openRemindersCount),
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                  ),
                ),
              TextButton(
                onPressed: _openAddReminderSheet,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_circle_outline_rounded, size: 16),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        l10n.addReminderLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: reminders.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Text(
                    l10n.noRemindersMessage,
                    style: BbcTypography.body.copyWith(color: c.inkSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < reminders.length; i++) ...[
                      _buildReminderRow(c, reminders[i]),
                      if (i < reminders.length - 1) const HairlineDivider(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildReminderRow(BbcColors c, PersonalReminder reminder) {
    final isOverdue =
        !reminder.isCompleted && reminder.dueDate.isBefore(DateTime.now());

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => _store.toggleReminderCompletion(reminder.id),
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: reminder.isCompleted ? c.positive : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: reminder.isCompleted ? c.positive : c.brandPrimary,
                    width: 1.5,
                  ),
                ),
                child: reminder.isCompleted
                    ? const Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: Colors.white,
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(width: BbcSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reminder.title,
                  style: BbcTypography.cardTitle.copyWith(
                    color: reminder.isCompleted ? c.inkTertiary : c.inkPrimary,
                    decoration: reminder.isCompleted
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _formatShortDateTime(
                        ZurichTime.toZurich(reminder.dueDate),
                      ),
                      style: BbcTypography.tabular(
                        BbcTypography.captionBold.copyWith(
                          color: isOverdue ? c.critical : c.inkSecondary,
                        ),
                      ),
                    ),
                    if (reminder.subject != null &&
                        reminder.subject!.isNotEmpty)
                      Text(
                        '· ${reminder.subject}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.caption
                            .copyWith(color: c.inkSecondary),
                      ),
                    if (reminder.notifyAtDeadline && !reminder.isCompleted)
                      Icon(
                        Icons.notifications_active_outlined,
                        size: 12,
                        color: c.brandPrimary,
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: c.inkTertiary,
            ),
            onPressed: () => _store.deleteReminder(reminder.id),
          ),
        ],
      ),
    );
  }

  // MARK: - Moodle Deadlines, Announcements & Quick Courses

  Widget _buildUpcomingDeadlinesSection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final assignments = vm.upcomingAssignments;
    if (!_store.moodleConnection.isConnected && assignments.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.upcomingDeadlines,
          trailing: TextButton(
            onPressed: () => _store.selectedTab = AppTab.courses,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              l10n.tabCourses,
              style: BbcTypography.captionBold.copyWith(color: c.brandPrimary),
            ),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: assignments.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(BbcSpacing.md),
                  child: Text(
                    l10n.noUpcomingDeadlines,
                    style: BbcTypography.body.copyWith(color: c.inkSecondary),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < assignments.length; i++) ...[
                      _buildAssignmentRow(c, assignments[i]),
                      if (i < assignments.length - 1) const HairlineDivider(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAssignmentRow(BbcColors c, MoodleAssignment assignment) {
    final due = assignment.dueDate;
    final now = DateTime.now().toUtc();
    final isUrgent = due != null &&
        !due.isBefore(now) &&
        due.difference(now) <= const Duration(hours: 48);

    return InkWell(
      onTap: () {
        final url = assignment.webURL;
        if (url != null) {
          _store.openMoodleWeb(urlString: url, title: assignment.name);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.sm,
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 3,
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  color: isUrgent ? c.warning : c.brandMagenta,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      assignment.name,
                      style: BbcTypography.cardTitle
                          .copyWith(color: c.inkPrimary),
                    ),
                    if (assignment.courseName != null &&
                        assignment.courseName!.isNotEmpty)
                      Text(
                        assignment.courseName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.caption
                            .copyWith(color: c.inkSecondary),
                      ),
                  ],
                ),
              ),
              if (due != null) ...[
                const SizedBox(width: BbcSpacing.xs),
                Text(
                  _formatShortDateTime(ZurichTime.toZurich(due)),
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(
                      color: isUrgent ? c.warning : c.inkSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecentAnnouncementsSection(
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final items = vm.recentAnnouncements;
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.recentAnnouncements),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: BbcSpacing.md,
                    vertical: BbcSpacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            items[i].source.displayLabel,
                            style: BbcTypography.captionBold.copyWith(
                              color: _sourceColor(c, items[i].source),
                            ),
                          ),
                          if (items[i].date != null) ...[
                            const SizedBox(width: BbcSpacing.xs),
                            Text(
                              _formatShortDate(
                                ZurichTime.toZurich(items[i].date!),
                              ),
                              style: BbcTypography.tabular(
                                BbcTypography.caption
                                    .copyWith(color: c.inkTertiary),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        items[i].title,
                        style: BbcTypography.cardTitle
                            .copyWith(color: c.inkPrimary),
                      ),
                      if (items[i].subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          items[i].subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                      ],
                      if (items[i].body.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          items[i].body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                      ],
                    ],
                  ),
                ),
                if (i < items.length - 1) const HairlineDivider(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickCoursesSection(
    BuildContext context,
    BbcColors c,
    DashboardViewModel vm,
    L10n l10n,
  ) {
    final courses = vm.quickAccessCourses;
    if (courses.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.quickAccessCourses,
          trailing: TextButton(
            onPressed: () => _store.selectedTab = AppTab.courses,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              l10n.allCoursesCount(_store.moodleSnapshot?.courses.length ?? 0),
              style: BbcTypography.captionBold.copyWith(color: c.brandPrimary),
            ),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < courses.length; i++) ...[
                _buildQuickCourseRow(context, c, courses[i]),
                if (i < courses.length - 1) const HairlineDivider(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickCourseRow(
    BuildContext context,
    BbcColors c,
    MoodleCourse course,
  ) {
    final gradient = BBCBrandGradient.forCourseId(course.id);
    final rawCode = course.shortName.isEmpty ? course.fullName : course.shortName;
    final badgeCode = rawCode.length > 4
        ? rawCode.substring(0, 4).toUpperCase()
        : rawCode.toUpperCase();

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CourseDetailView(store: _store, course: course),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: gradient.linearGradient,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                badgeCode,
                style: BbcTypography.micro.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(width: BbcSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    course.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                  ),
                  if (course.shortName.isNotEmpty)
                    Text(
                      course.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.caption
                          .copyWith(color: c.inkSecondary),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkTertiary),
          ],
        ),
      ),
    );
  }

  Widget _buildNoTrainsConfiguredState(BbcColors c, L10n l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.train_outlined, size: 24, color: c.inkTertiary),
          const SizedBox(height: BbcSpacing.xs),
          Text(
            l10n.noTrainsTitle,
            textAlign: TextAlign.center,
            style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.noTrainsSetupSubtitle,
            textAlign: TextAlign.center,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: BbcSpacing.sm),
          FilledButton.icon(
            style: BbcButtonStyles.compactPrimary(context),
            onPressed: () => _openCustomizeSheet(focusCommute: true),
            icon: const Icon(Icons.edit_rounded, size: 15),
            label: Text(l10n.editTrainTimesButton),
          ),
        ],
      ),
    );
  }

  Widget _buildNoCommuteTimeState(BbcColors c, L10n l10n) {
    return InkWell(
      onTap: () => _openCustomizeSheet(focusCommute: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.schedule_rounded, size: 24, color: c.inkTertiary),
            const SizedBox(height: BbcSpacing.xs),
            Text(
              l10n.noCommuteTimeSelectedTitle,
              textAlign: TextAlign.center,
              style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.noCommuteTimeSelectedHint,
              textAlign: TextAlign.center,
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: BbcSpacing.sm),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.tune_rounded, size: 15, color: c.brandPrimary),
                const SizedBox(width: 6),
                Text(
                  l10n.configureCommuteAction,
                  style: BbcTypography.captionBold.copyWith(
                    color: c.brandPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _configureWidgetRow(BbcColors c, {required String prompt}) {
    return InkWell(
      onTap: _openCustomizeSheet,
      child: Padding(
        padding: const EdgeInsets.all(BbcSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Text(
                prompt,
                style: BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
            ),
            Icon(Icons.tune_rounded, size: 18, color: c.brandPrimary),
          ],
        ),
      ),
    );
  }

  Color _sourceColor(BbcColors c, DataSourceKind source) {
    switch (source) {
      case DataSourceKind.extranet:
        return c.brandPrimary;
      case DataSourceKind.moodle:
        return c.brandMagenta;
      case DataSourceKind.icsTimetable:
      case DataSourceKind.tamIntranet:
        return c.brandBlue;
      case DataSourceKind.outlook:
      case DataSourceKind.deviceCalendar:
        return c.positive;
      case DataSourceKind.webView:
        return c.inkSecondary;
    }
  }

  static String _formatShortDate(DateTime date) =>
      DateFormat('d.M.yyyy').format(date);

  static String _formatShortDateTime(DateTime date) =>
      DateFormat('d.M, H:mm').format(date);
}

sealed class _SbbLegItem {
  const _SbbLegItem();
}

final class _SbbTransitLeg extends _SbbLegItem {
  const _SbbTransitLeg({
    required this.line,
    required this.direction,
    required this.depTime,
    required this.arrTime,
    required this.fromName,
    required this.toName,
    required this.depPlatform,
    required this.depPlatformChanged,
    required this.arrPlatform,
    required this.arrPlatformChanged,
  });

  final String line;
  final String? direction;
  final String depTime;
  final String arrTime;
  final String fromName;
  final String toName;
  final String? depPlatform;
  final bool depPlatformChanged;
  final String? arrPlatform;
  final bool arrPlatformChanged;
}

final class _SbbTransferLeg extends _SbbLegItem {
  const _SbbTransferLeg({
    required this.station,
    required this.fromPlatform,
    required this.toPlatform,
    this.walkMinutes,
    this.waitMinutes,
  });

  final String station;
  final String? fromPlatform;
  final String? toPlatform;
  final int? walkMinutes;
  final int? waitMinutes;
}

final class _SbbWalkLeg extends _SbbLegItem {
  const _SbbWalkLeg({
    required this.minutes,
    required this.fromName,
    required this.toName,
  });

  final int? minutes;
  final String fromName;
  final String toName;
}
