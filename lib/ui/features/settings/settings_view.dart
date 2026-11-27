import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import '../../core/ui_sheets.dart';
import '../dashboard/dashboard_customize_sheet.dart';
import '../grades/tam_auto_transfer_disclaimer_page.dart';

/// Unified 3-tab Editorial Settings view (`Connections`, `Notifications`, `General`).
class SettingsView extends StatefulWidget {
  const SettingsView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  late final TextEditingController _icsController;
  late final TextEditingController _nameController;
  bool _isExportingJson = false;

  @override
  void initState() {
    super.initState();
    final prefs = widget.store.preferences;
    _icsController = TextEditingController(text: prefs.icsTimetableURL);
    _nameController = TextEditingController(text: prefs.userDisplayName);
  }

  @override
  void dispose() {
    _icsController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _exportLocalDataJson(L10n l10n) async {
    if (_isExportingJson) return;
    setState(() => _isExportingJson = true);
    try {
      final path = await widget.store.exportAllLocalDataAsJson();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.exportDataJsonSuccess(path))),
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingJson = false);
      }
    }
  }

  Future<void> _confirmResetAllLocalData(L10n l10n) async {
    final c = context.bbcColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteAllLocalDataButton),
        content: Text(l10n.resetAllLocalDataConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.critical,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.deleteAllLocalDataButton),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.store.requestResetAllLocalDataFromSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final isDe = widget.store.preferences.language == AppLanguage.german;

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            title: Text(l10n.navSettings),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: BbcSpacing.sm),
                child: FilledButton(
                  style: BbcButtonStyles.compactPrimary(context),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(l10n.done),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              _buildSettingsTabBar(c, l10n),
              const HairlineDivider(),
              Expanded(
                child: _buildTabContent(context, c, l10n, isDe),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSettingsTabBar(BbcColors c, L10n l10n) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.xs,
      ),
      child: Row(
        children: [
          for (var i = 0; i < SettingsTab.values.length; i++) ...[
            Expanded(
              child: _SettingsTabPill(
                tab: SettingsTab.values[i],
                label: _tabTitle(SettingsTab.values[i], l10n),
                icon: _tabIcon(SettingsTab.values[i]),
                isSelected:
                    widget.store.selectedSettingsTab == SettingsTab.values[i],
                onTap: () {
                  widget.store.selectedSettingsTab = SettingsTab.values[i];
                },
              ),
            ),
            if (i < SettingsTab.values.length - 1) const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildTabContent(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    switch (widget.store.selectedSettingsTab) {
      case SettingsTab.connections:
        return _buildConnectionsTab(context, c, l10n, isDe);
      case SettingsTab.notifications:
        return _buildNotificationsTab(context, c, l10n, isDe);
      case SettingsTab.general:
        return _buildGeneralTab(context, c, l10n, isDe);
    }
  }

  // MARK: - Tab 1: Connections

  Widget _buildConnectionsTab(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final prefs = widget.store.preferences;
    final canSyncAnything = widget.store.hasAnyConnection ||
        prefs.isOutlookConnected ||
        prefs.tam.isConnected ||
        prefs.tam.vocationalIsConnected ||
        prefs.icsTimetableURL.isNotEmpty ||
        prefs.tam.stundenplanICSURL.isNotEmpty ||
        prefs.tam.vocationalICSURL.isNotEmpty ||
        prefs.outlookCalendarFeeds.isNotEmpty ||
        prefs.commute.hasConfiguredRoute ||
        prefs.weather.homePlace != null ||
        prefs.weather.workplacePlace != null;
    final savedServices = widget.store.savedLoginServices;

    return ListView(
      key: const ValueKey(SettingsTab.connections),
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        SectionHeader(title: l10n.settingsAccounts),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _AccountConnectionRow(
                title: 'BBCAG Extranet',
                accentGradient: BBCBrandGradient.innovationBlue,
                connection: widget.store.extranetConnection,
                syncStatus: widget.store.extranetSync,
                l10n: l10n,
                language: prefs.language,
                onConnect: widget.store.requestExtranetSignInFromSettings,
                onLogout: () => widget.store.logoutExtranet(),
              ),
              const HairlineDivider(),
              _AccountConnectionRow(
                title: 'BBCAG Moodle',
                accentGradient: BBCBrandGradient.inspirationalPurple,
                connection: widget.store.moodleConnection,
                syncStatus: widget.store.moodleSync,
                l10n: l10n,
                language: prefs.language,
                onConnect: widget.store.requestConnectionSheetFromSettings,
                onLogout: () => widget.store.logoutMoodle(),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.lg),
        const SectionHeader(title: 'TAM Intranet'),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: TAMConnectionsView(store: widget.store),
        ),
        const SizedBox(height: BbcSpacing.lg),
        SectionHeader(
          title: l10n.gradeSourceSection,
          trailing: SourceBadge(
            label: l10n.experimentalBadge,
            color: c.warning,
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.useTamGradesForBms,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.tamGradesForBmsLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                subtitle: Text(
                  prefs.useTamGradesForBms
                      ? l10n.gradeSourceTamExperimental
                      : l10n.gradeSourceExtranetDefault,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                onChanged: widget.store.setUseTamGradesForBms,
              ),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.useTamGradesForBerufsschule,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.tamGradesForBerufsschuleLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                subtitle: Text(
                  prefs.useTamGradesForBerufsschule
                      ? l10n.gradeSourceTamExperimental
                      : l10n.gradeSourceExtranetDefault,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                onChanged: widget.store.setUseTamGradesForBerufsschule,
              ),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.enableTamToExtranetAutoTransfer,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.tamAutoTransferToggleLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                subtitle: Text(
                  prefs.enableTamToExtranetAutoTransfer
                      ? l10n.tamAutoTransferEnabledSubtitle
                      : l10n.tamAutoTransferDisabledSubtitle,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                onChanged: (next) async {
                  if (!next) {
                    widget.store.setEnableTamToExtranetAutoTransfer(false);
                    return;
                  }
                  final accepted = await TamAutoTransferDisclaimerPage.show(
                    context,
                    store: widget.store,
                  );
                  if (accepted && mounted) {
                    widget.store.setEnableTamToExtranetAutoTransfer(true);
                  }
                },
              ),
              const SizedBox(height: BbcSpacing.xs),
              const HairlineDivider(),
              const SizedBox(height: BbcSpacing.sm),
              Text(
                l10n.tamBackgroundSyncLabel,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < 4; i++) ...[
                    Expanded(
                      child: _SyncIntervalButton(
                        label: _syncIntervalChipLabel(
                          const [5, 10, 30, 60][i],
                          isDe,
                        ),
                        isSelected: prefs.tamBackgroundSyncIntervalMinutes ==
                            const [5, 10, 30, 60][i],
                        onTap: () => widget.store
                            .setTamBackgroundSyncIntervalMinutes(
                          const [5, 10, 30, 60][i],
                        ),
                      ),
                    ),
                    if (i < 3) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              _SyncIntervalButton(
                label: _syncIntervalChipLabel(1, isDe),
                icon: Icons.science_outlined,
                isSelected: prefs.tamBackgroundSyncIntervalMinutes == 1,
                onTap: () =>
                    widget.store.setTamBackgroundSyncIntervalMinutes(1),
              ),
              if (prefs.tamBackgroundSyncIntervalMinutes < 15) ...[
                const SizedBox(height: 6),
                Text(
                  prefs.tamBackgroundSyncIntervalMinutes == 1
                      ? (isDe
                          ? 'Experimentell: Aktualisiert geöffnete App jede Minute mit automatischem Rate-Limit-Schutz; im Hintergrund mind. 15 Min.'
                          : 'Experimental: refreshes while app is open every minute with automatic rate-limit protection; background remains at least 15 min.')
                      : (isDe
                          ? 'Kurze Intervalle laufen bei geöffneter App; im Hintergrund gelten mindestens 15 Min.'
                          : 'Short intervals run while app is open; background sync stays at least 15 min.'),
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.lg),
        _buildOutlookConnectionsSection(context, c, l10n, isDe),
        if (savedServices.isNotEmpty) ...[
          const SizedBox(height: BbcSpacing.lg),
          _buildSavedLoginsSection(context, c, l10n, isDe, savedServices),
        ],
        const SizedBox(height: BbcSpacing.lg),
        SectionHeader(title: l10n.settingsSync),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.lastSyncLabel,
                      style: BbcTypography.body.copyWith(color: c.inkPrimary),
                    ),
                  ),
                  Text(
                    widget.store.lastOverallSyncDate != null
                        ? DateFormat(
                            'd.M.yyyy, H:mm',
                            prefs.language.localeTag,
                          ).format(
                            ZurichTime.toZurich(
                              widget.store.lastOverallSyncDate!,
                            ),
                          )
                        : l10n.neverLabel,
                    style: BbcTypography.tabular(
                      BbcTypography.caption.copyWith(color: c.inkSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              FilledButton.icon(
                onPressed: (widget.store.isAnySyncing ||
                        widget.store.isOffline ||
                        !canSyncAnything)
                    ? null
                    : () => widget.store.refreshAll(manual: true),
                style: BbcButtonStyles.primary(context),
                icon: widget.store.isAnySyncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  widget.store.isAnySyncing ? l10n.syncingNow : l10n.syncNow,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xl),
      ],
    );
  }

  Widget _buildOutlookConnectionsSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final prefs = widget.store.preferences;
    final connected = prefs.isOutlookConnected;
    final email = prefs.outlookAccountEmail.trim();
    final calendars = prefs.outlookCalendars;
    final selectedCount = calendars.where((cal) => cal.isSelected).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.microsoftOutlookTitle,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connected && email.isNotEmpty
                        ? email
                        : l10n.microsoftOutlookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                  ),
                  if (connected)
                    Text(
                      selectedCount > 0
                          ? (isDe
                              ? '$selectedCount Kalender ausgewählt'
                              : '$selectedCount calendars selected')
                          : l10n.noCalendarsSelectedLabel,
                      style: BbcTypography.caption
                          .copyWith(color: c.inkSecondary),
                    ),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              Wrap(
                spacing: BbcSpacing.xs,
                runSpacing: BbcSpacing.xs,
                children: [
                  if (!connected)
                    FilledButton(
                      onPressed: widget.store.openOutlookLoginSheet,
                      style: BbcButtonStyles.primary(context),
                      child: Text(l10n.signInWithMicrosoftAccount),
                    )
                  else ...[
                    OutlinedButton(
                      onPressed: widget.store.openOutlookLoginSheet,
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(l10n.manageCalendarsLabel),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => unawaited(
                        widget.store.refreshOutlookCalendars(interactive: true),
                      ),
                      style: BbcButtonStyles.compactNeutral(context),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: Text(isDe ? 'Aktualisieren' : 'Refresh'),
                    ),
                    OutlinedButton(
                      onPressed: () =>
                          unawaited(widget.store.disconnectOutlook()),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(isDe ? 'Trennen' : 'Disconnect'),
                    ),
                  ],
                ],
              ),
              if (calendars.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.sm),
                const HairlineDivider(),
                for (var i = 0; i < calendars.length; i++) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: calendars[i].isSelected,
                    activeColor: c.brandPrimary,
                    title: Text(
                      calendars[i].name,
                      style: BbcTypography.bodyMedium
                          .copyWith(color: c.inkPrimary),
                    ),
                    subtitle: (calendars[i].accountEmail ?? '').isNotEmpty
                        ? Text(
                            calendars[i].accountEmail!,
                            style: BbcTypography.caption
                                .copyWith(color: c.inkSecondary),
                          )
                        : null,
                    onChanged: (_) => unawaited(
                      widget.store.toggleOutlookCalendarChoice(calendars[i].id),
                    ),
                  ),
                  if (i < calendars.length - 1) const HairlineDivider(),
                ],
              ],
              if (widget.store.outlookSync.lastError != null) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.error,
                  message: widget.store.outlookSync.lastError!,
                ),
              ],
              const SizedBox(height: BbcSpacing.xs),
              const HairlineDivider(),
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: BbcSpacing.xs),
                  title: Text(
                    isDe
                        ? 'Erweiterte Kalenderquellen'
                        : 'Advanced Calendar Sources',
                    style: BbcTypography.captionBold
                        .copyWith(color: c.inkSecondary),
                  ),
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: prefs.smartWeekdayCalendarSplit,
                      activeThumbColor: c.brandPrimary,
                      title: Text(
                        l10n.smartScheduleSplitToggle,
                        style: BbcTypography.bodyMedium
                            .copyWith(color: c.inkPrimary),
                      ),
                      onChanged: (value) {
                        widget.store.updatePreferences((p) {
                          p.smartWeekdayCalendarSplit = value;
                        });
                      },
                    ),
                    const HairlineDivider(),
                    const SizedBox(height: BbcSpacing.xs),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            unawaited(widget.store.requestDeviceCalendarAccess()),
                        style: BbcButtonStyles.compactNeutral(context),
                        icon: const Icon(Icons.calendar_today_outlined, size: 15),
                        label: Text(l10n.refreshCalendarsLabel),
                      ),
                    ),
                    const SizedBox(height: BbcSpacing.sm),
                    TextField(
                      controller: _icsController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        hintText: 'https://.../calendar.ics',
                      ),
                    ),
                    const SizedBox(height: BbcSpacing.xs),
                    Wrap(
                      spacing: BbcSpacing.xs,
                      runSpacing: BbcSpacing.xs,
                      children: [
                        OutlinedButton(
                          onPressed: () {
                            widget.store.updatePreferences((p) {
                              p.icsTimetableURL = _icsController.text.trim();
                            });
                            unawaited(widget.store.refreshICS());
                          },
                          style: BbcButtonStyles.compactNeutral(context),
                          child: Text(l10n.saveAndSync),
                        ),
                        if (prefs.icsTimetableURL.isNotEmpty)
                          OutlinedButton(
                            onPressed: () {
                              _icsController.clear();
                              widget.store.updatePreferences((p) {
                                p.icsTimetableURL = '';
                              });
                              unawaited(widget.store.refreshICS());
                            },
                            style: BbcButtonStyles.compactNeutral(context),
                            child: Text(l10n.clearLabel),
                          ),
                      ],
                    ),
                    if (widget.store.icsSync.lastError != null) ...[
                      const SizedBox(height: BbcSpacing.xs),
                      StatusBanner(
                        severity: StatusSeverity.error,
                        message: widget.store.icsSync.lastError!,
                      ),
                    ] else if (widget.store.icsEvents.isNotEmpty) ...[
                      const SizedBox(height: BbcSpacing.xs),
                      Text(
                        '${widget.store.icsEvents.length} Events',
                        style: BbcTypography.tabular(
                          BbcTypography.caption.copyWith(color: c.inkSecondary),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSavedLoginsSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
    Set<LoginServiceKind> savedServices,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.savedLoginsLabel,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final kind in savedServices)
                SourceBadge(
                  label: _loginServiceLabel(kind, isDe),
                  color: c.brandBlue,
                  outlined: true,
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _loginServiceLabel(LoginServiceKind kind, bool isDe) {
    switch (kind) {
      case LoginServiceKind.extranet:
        return 'Extranet';
      case LoginServiceKind.moodle:
        return 'Moodle';
      case LoginServiceKind.tamBms:
        return 'TAM BMS';
      case LoginServiceKind.tamVocational:
        return isDe ? 'TAM Berufsschule' : 'TAM Vocational';
      case LoginServiceKind.outlook:
        return 'Outlook';
    }
  }

  // MARK: - Tab 3: Notifications

  Widget _buildNotificationsTab(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final prefs = widget.store.preferences.notifications;
    final commute = widget.store.preferences.commute;
    final granted = widget.store.notificationAuthGranted;

    return ListView(
      key: const ValueKey(SettingsTab.notifications),
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        SectionHeader(title: l10n.settingsNotifications),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: c.brandPrimary,
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isDe ? 'Mitteilungen' : 'Notifications',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          granted
                              ? (isDe
                                  ? 'Berechtigung erteilt'
                                  : 'Permission granted')
                              : (isDe ? 'Nicht erteilt' : 'Not granted'),
                          style: BbcTypography.caption.copyWith(
                            color: granted ? c.positive : c.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: () =>
                      widget.store.requestNotificationPermission(),
                  style: BbcButtonStyles.primary(context),
                  child: Text(l10n.enableNotificationsLabel),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                value: prefs.isEnabled,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.enableNotificationsLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (v) {
                  widget.store.updatePreferences((p) {
                    p.notifications.isEnabled = v;
                  });
                  widget.store.syncNotificationSchedules();
                },
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifNewGradesLabel,
                prefs.notifyNewGrades,
                (v) => _updateNotif((n) => n.notifyNewGrades = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifCancelledLessonLabel,
                prefs.notifyCancelledSchoolLessons,
                (v) => _updateNotif((n) => n.notifyCancelledSchoolLessons = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifCancelledTrainLabel,
                prefs.notifyCancelledTrains,
                (v) => _updateNotif((n) => n.notifyCancelledTrains = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifExtranetApprovalLabel,
                prefs.notifyExtranetApprovals,
                (v) => _updateNotif((n) => n.notifyExtranetApprovals = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifMonthlyTimeLabel,
                prefs.notifyMonthlyTimeSubmission,
                (v) => _updateNotif((n) => n.notifyMonthlyTimeSubmission = v),
              ),
              const HairlineDivider(),
              _notifSwitch(
                c,
                l10n.notifRemindersLabel,
                prefs.notifyPersonalReminders,
                (v) => _updateNotif((n) => n.notifyPersonalReminders = v),
              ),
              const HairlineDivider(),
              SwitchListTile(
                value: prefs.showLockScreenLiveCard,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.notifLockLiveCardLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                subtitle: Text(
                  l10n.notifLockLiveCardSubtitle,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
                onChanged: (v) async {
                  if (v && !widget.store.notificationAuthGranted) {
                    await widget.store.requestNotificationPermission();
                  }
                  widget.store.updatePreferences((p) {
                    p.notifications.showLockScreenLiveCard = v;
                  });
                  unawaited(widget.store.syncHomeWidgets());
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        SectionHeader(
          title: isDe ? 'Aktive Zeitfenster' : 'Alert Windows',
          trailing: TextButton(
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                backgroundColor: c.canvas,
                builder: (_) => DashboardCustomizeSheet(
                  store: widget.store,
                  focusCommuteSection: true,
                ),
              );
            },
            child: Text(l10n.editTrainTimesButton),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AlertWindowRow(
                label: isDe ? 'Morgen-Pendelweg (SBB)' : 'Morning Commute (SBB)',
                value: commute.useMorningArrivalTime
                    ? '${l10n.arriveByPrefix} ${commute.morningArrivalTime}'
                    : (isDe ? 'Deaktiviert' : 'Disabled'),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                child: HairlineDivider(),
              ),
              _AlertWindowRow(
                label: isDe ? 'Abend-Pendelweg (SBB)' : 'Evening Commute (SBB)',
                value: commute.useEveningDepartureTime
                    ? '${l10n.departFromPrefix} ${commute.eveningDepartureTime}'
                    : (isDe ? 'Deaktiviert' : 'Disabled'),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                child: HairlineDivider(),
              ),
              _AlertWindowRow(
                label: isDe ? 'Schultage (Ausfälle)' : 'School Days (Cancellations)',
                value: _weekdayNames(
                  widget.store.preferences.schoolWeekdays,
                  isDe,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                child: HairlineDivider(),
              ),
              _AlertWindowRow(
                label: isDe ? 'Monatsabschluss' : 'Monthly Submission',
                value: isDe ? 'Monatsende, 16:00' : 'Month end, 16:00',
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xl),
      ],
    );
  }

  Widget _notifSwitch(
    BbcColors c,
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      value: value,
      activeThumbColor: c.brandPrimary,
      title: Text(
        title,
        style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
      ),
      onChanged: onChanged,
    );
  }

  void _updateNotif(void Function(NotificationPreferences n) update) {
    widget.store.updatePreferences((prefs) {
      update(prefs.notifications);
    });
    widget.store.syncNotificationSchedules();
  }

  // MARK: - Tab 4: General

  Widget _buildGeneralTab(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final prefs = widget.store.preferences;

    return ListView(
      key: const ValueKey(SettingsTab.general),
      padding: const EdgeInsets.all(BbcSpacing.md),
      children: [
        SectionHeader(title: l10n.settingsDisplay),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.displayNameLabel,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameController,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: l10n.displayNamePlaceholder,
                ),
                onChanged: (value) {
                  widget.store.updatePreferences((p) {
                    p.userDisplayName = value;
                  });
                },
              ),
              const SizedBox(height: BbcSpacing.md),
              Text(
                l10n.languageLabel,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: 6),
              SegmentedButton<AppLanguage>(
                showSelectedIcon: false,
                segments: [
                  for (final lang in AppLanguage.values)
                    ButtonSegment<AppLanguage>(
                      value: lang,
                      label: Text(lang.displayLabel),
                    ),
                ],
                selected: {prefs.language},
                onSelectionChanged: (sel) {
                  if (sel.isEmpty) return;
                  widget.store.updatePreferences((p) => p.language = sel.first);
                },
              ),
              const SizedBox(height: BbcSpacing.md),
              Text(
                l10n.appearanceLabel,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: 6),
              SegmentedButton<AppearancePreference>(
                showSelectedIcon: false,
                segments: [
                  for (final ap in AppearancePreference.values)
                    ButtonSegment<AppearancePreference>(
                      value: ap,
                      label: Text(ap.displayLabel(prefs.language)),
                    ),
                ],
                selected: {prefs.appearance},
                onSelectionChanged: (sel) {
                  if (sel.isEmpty) return;
                  widget.store
                      .updatePreferences((p) => p.appearance = sel.first);
                },
              ),
              const SizedBox(height: BbcSpacing.md),
              Text(
                l10n.defaultCalendarLabel,
                style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: 6),
              SegmentedButton<CalendarViewMode>(
                showSelectedIcon: false,
                segments: [
                  for (final mode in CalendarViewMode.values)
                    ButtonSegment<CalendarViewMode>(
                      value: mode,
                      label: Text(mode.displayLabel(prefs.language)),
                    ),
                ],
                selected: {prefs.defaultCalendarMode},
                onSelectionChanged: (sel) {
                  if (sel.isEmpty) return;
                  widget.store.updatePreferences(
                    (p) => p.defaultCalendarMode = sel.first,
                  );
                },
              ),
              const SizedBox(height: BbcSpacing.sm),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.showExtranetSchoolDays,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.showSchoolDaysLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (v) {
                  widget.store
                      .updatePreferences((p) => p.showExtranetSchoolDays = v);
                },
              ),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.showBMSTab,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.showBMSTabLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (v) {
                  widget.store.updatePreferences((p) => p.showBMSTab = v);
                },
              ),
              const HairlineDivider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: prefs.bmsRoundToHalfGrade,
                activeThumbColor: c.brandPrimary,
                title: Text(
                  l10n.bmsRoundToggle,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                onChanged: (v) {
                  widget.store
                      .updatePreferences((p) => p.bmsRoundToHalfGrade = v);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.lg),
        SectionHeader(title: l10n.dataSectionTitle),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.privacyLocalBody,
                style: BbcTypography.caption.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: BbcSpacing.sm),
              OutlinedButton.icon(
                onPressed: _isExportingJson
                    ? null
                    : () => unawaited(_exportLocalDataJson(l10n)),
                style: BbcButtonStyles.secondary(context),
                icon: _isExportingJson
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(l10n.exportDataJsonButton),
              ),
              const SizedBox(height: BbcSpacing.xs),
              OutlinedButton.icon(
                onPressed: () => _confirmResetAllLocalData(l10n),
                style: BbcButtonStyles.secondary(context).copyWith(
                  foregroundColor: WidgetStatePropertyAll(c.critical),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(l10n.deleteAllLocalDataButton),
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.lg),
        SectionHeader(title: l10n.settingsAbout),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/icon/app_icon.png',
                        width: 28,
                        height: 28,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.sm),
                    Expanded(
                      child: Text(
                        'Etwa Time',
                        style: BbcTypography.cardTitle.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const HairlineDivider(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.versionLabel,
                        style: BbcTypography.body.copyWith(color: c.inkPrimary),
                      ),
                    ),
                    Text(
                      AppVersion.displayVersion,
                      style: BbcTypography.tabular(
                        BbcTypography.caption.copyWith(color: c.inkSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const HairlineDivider(),
              _buildAppUpdateTile(context, c, l10n),
              const HairlineDivider(),
              ListTile(
                title: Text(
                  l10n.privacyPolicyLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                trailing: Icon(
                  Icons.open_in_new_rounded,
                  size: 18,
                  color: c.inkTertiary,
                ),
                onTap: _openPrivacyPolicy,
              ),
              const HairlineDivider(),
              ListTile(
                title: Text(
                  l10n.replayOnboardingLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: c.inkTertiary,
                ),
                onTap: () {
                  widget.store.isShowingSettingsSheet = false;
                  widget.store.isShowingOnboarding = true;
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.xl),
      ],
    );
  }

  Widget _buildAppUpdateTile(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    final store = widget.store;
    final update = store.availableAppUpdate;
    final subtitleText = store.isDownloadingAppUpdate
        ? l10n.downloadingUpdateLabel(
            (store.appUpdateDownloadProgress * 100).round(),
          )
        : (update != null
            ? l10n.updateAvailableTitle(update.version)
            : store.appUpdateStatusMessage);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          title: Text(
            l10n.checkForUpdatesLabel,
            style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
          ),
          subtitle: subtitleText != null
              ? Text(
                  subtitleText,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                )
              : null,
          trailing: store.isCheckingAppUpdate || store.isDownloadingAppUpdate
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : (update != null
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => unawaited(
                            UpdateChangelogSheet.show(
                              context,
                              store: store,
                              release: update,
                            ),
                          ),
                          child: Text(l10n.viewMoreLabel),
                        ),
                        const SizedBox(width: 4),
                        FilledButton(
                          style: BbcButtonStyles.compactPrimary(context),
                          onPressed: () =>
                              unawaited(store.downloadAndInstallAppUpdate()),
                          child: Text(l10n.installUpdateLabel),
                        ),
                      ],
                    )
                  : Icon(
                      Icons.system_update_outlined,
                      size: 20,
                      color: c.brandPrimary,
                    )),
          onTap: store.isCheckingAppUpdate || store.isDownloadingAppUpdate
              ? null
              : () => unawaited(store.checkForAppUpdate(manual: true)),
        ),
        if (store.isDownloadingAppUpdate)
          LinearProgressIndicator(
            value: store.appUpdateDownloadProgress > 0
                ? store.appUpdateDownloadProgress
                : null,
          ),
      ],
    );
  }

  static String _syncIntervalChipLabel(int minutes, bool isDe) {
    switch (minutes) {
      case 1:
        return isDe ? '1 Min. (Exp.)' : '1 min (Exp.)';
      case 5:
        return isDe ? '5 Min.' : '5 min';
      case 10:
        return isDe ? '10 Min.' : '10 min';
      case 30:
        return isDe ? '30 Min.' : '30 min';
      case 60:
        return isDe ? '1 Std.' : '1 hr';
      default:
        return isDe ? '$minutes Min.' : '$minutes min';
    }
  }

  static String _tabTitle(SettingsTab tab, L10n l10n) {
    switch (tab) {
      case SettingsTab.connections:
        return l10n.settingsTabConnections;
      case SettingsTab.notifications:
        return l10n.settingsTabNotifications;
      case SettingsTab.general:
        return l10n.settingsTabGeneral;
    }
  }

  static IconData _tabIcon(SettingsTab tab) {
    switch (tab) {
      case SettingsTab.connections:
        return Icons.link_rounded;
      case SettingsTab.notifications:
        return Icons.notifications_outlined;
      case SettingsTab.general:
        return Icons.settings_outlined;
    }
  }

  Future<void> _openPrivacyPolicy() async {
    if (!widget.store.container.enablePlatformChannels) return;
    await launchUrl(
      Uri.parse(AppVersion.privacyPolicyUrl),
      mode: LaunchMode.externalApplication,
    );
  }

  static String _weekdayNames(List<int> weekdays, bool isDe) {
    final labels = isDe
        ? const {1: 'So', 2: 'Mo', 3: 'Di', 4: 'Mi', 5: 'Do', 6: 'Fr', 7: 'Sa'}
        : const {
            1: 'Sun',
            2: 'Mon',
            3: 'Tue',
            4: 'Wed',
            5: 'Thu',
            6: 'Fri',
            7: 'Sat',
          };
    final effective = weekdays.isEmpty ? const [2, 3] : weekdays;
    return effective.map((d) => labels[d] ?? '$d').join(', ');
  }
}

class _SyncIntervalButton extends StatelessWidget {
  const _SyncIntervalButton({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedBg = isDark ? const Color(0xFF282828) : c.primaryButton;
    final fg = isSelected ? (isDark ? c.inkPrimary : Colors.white) : c.inkPrimary;
    final borderColor = isSelected
        ? (isDark ? Colors.white.withValues(alpha: 0.22) : c.primaryButton)
        : c.hairline;
    return Material(
      color: isSelected ? selectedBg : c.surfaceSubtle,
      borderRadius: BorderRadius.circular(BbcRadius.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BbcRadius.control),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(BbcRadius.control),
            border: Border.all(
              color: borderColor,
              width: BbcBorder.hairline,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: BbcTypography.tabular(
                    BbcTypography.captionBold.copyWith(color: fg),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsTabPill extends StatelessWidget {
  const _SettingsTabPill({
    required this.tab,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final SettingsTab tab;
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedBg = isDark ? const Color(0xFF282828) : c.primaryButton;
    final selectedFg = isDark ? c.inkPrimary : Colors.white;
    final selectedBorder =
        isDark ? Colors.white.withValues(alpha: 0.22) : c.primaryButton;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(BbcRadius.control),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : c.surface,
          borderRadius: BorderRadius.circular(BbcRadius.control),
          border: Border.all(
            color: isSelected ? selectedBorder : c.hairline,
            width: BbcBorder.hairline,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? selectedFg : c.inkPrimary,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.micro.copyWith(
                color: isSelected ? selectedFg : c.inkPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountConnectionRow extends StatelessWidget {
  const _AccountConnectionRow({
    required this.title,
    required this.accentGradient,
    required this.connection,
    required this.syncStatus,
    required this.l10n,
    required this.language,
    required this.onConnect,
    required this.onLogout,
  });

  final String title;
  final BBCBrandGradient accentGradient;
  final PlatformConnectionState connection;
  final SyncStatus syncStatus;
  final L10n l10n;
  final AppLanguage language;
  final VoidCallback onConnect;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final String? statusLine;
    final Color statusColor;
    switch (connection.kind) {
      case PlatformConnectionKind.connected:
        final label = connection.accountLabel?.trim() ?? '';
        statusLine = label.isNotEmpty ? label : null;
        statusColor = c.inkSecondary;
      case PlatformConnectionKind.connecting:
        statusLine = l10n.connecting;
        statusColor = c.brandBlue;
      case PlatformConnectionKind.sessionExpired:
        statusLine = l10n.expired;
        statusColor = c.warning;
      case PlatformConnectionKind.error:
        statusLine = l10n.errorLabel;
        statusColor = c.critical;
      case PlatformConnectionKind.disconnected:
        statusLine = null;
        statusColor = c.inkSecondary;
    }

    return Padding(
      padding: const EdgeInsets.all(BbcSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  gradient: accentGradient.linearGradient,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: BbcSpacing.xs),
              Expanded(
                child: Text(
                  title,
                  style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                ),
              ),
            ],
          ),
          if (statusLine != null) ...[
            const SizedBox(height: 3),
            Text(
              statusLine,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.caption.copyWith(color: statusColor),
            ),
          ],
          if (syncStatus.lastSyncedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              '${l10n.syncedAt(DateFormat('d.M.yyyy, H:mm', language.localeTag).format(ZurichTime.toZurich(syncStatus.lastSyncedAt!)))}${syncStatus.freshness.isCached ? ' (${l10n.cached.toLowerCase()})' : ''}',
              style: BbcTypography.tabular(
                BbcTypography.caption.copyWith(color: c.inkSecondary),
              ),
            ),
          ],
          if (syncStatus.lastError != null &&
              syncStatus.lastError!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              syncStatus.lastError!,
              style: BbcTypography.caption.copyWith(color: c.critical),
            ),
          ],
          const SizedBox(height: BbcSpacing.xs),
          Wrap(
            spacing: BbcSpacing.xs,
            runSpacing: BbcSpacing.xs,
            children: [
              if (connection.isConnected)
                OutlinedButton(
                  onPressed: onConnect,
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.reconnect),
                )
              else
                FilledButton(
                  onPressed: onConnect,
                  style: BbcButtonStyles.primary(context),
                  child: Text(l10n.signIn),
                ),
              if (connection.isConnected ||
                  connection.kind == PlatformConnectionKind.sessionExpired)
                OutlinedButton(
                  onPressed: onLogout,
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.signOut),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlertWindowRow extends StatelessWidget {
  const _AlertWindowRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: BbcTypography.body.copyWith(color: c.inkPrimary),
          ),
        ),
        const SizedBox(width: BbcSpacing.sm),
        Flexible(
          child: Text(
            value.isEmpty ? '-' : value,
            textAlign: TextAlign.end,
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: c.inkSecondary),
            ),
          ),
        ),
      ],
    );
  }
}
