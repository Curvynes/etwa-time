import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Modal sheet for managing Microsoft Outlook calendars, native device calendars,
/// Extranet school days, optional manual ICS URLs, and SchoolQuarterCalendar start dates.
class CalendarSourcesSheet extends StatefulWidget {
  const CalendarSourcesSheet({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<CalendarSourcesSheet> createState() => _CalendarSourcesSheetState();
}

class _CalendarSourcesSheetState extends State<CalendarSourcesSheet> {
  late final TextEditingController _icsController;

  @override
  void initState() {
    super.initState();
    _icsController = TextEditingController(
      text: widget.store.preferences.icsTimetableURL,
    );
    widget.store.refreshDeviceCalendars();
  }

  @override
  void dispose() {
    _icsController.dispose();
    super.dispose();
  }

  Future<void> _pickQuarterStartDate(int index) async {
    final starts = widget.store.preferences.timetableQuarterStarts;
    if (index < 0 || index >= starts.length) return;

    final currentZ = ZurichTime.toZurich(starts[index]);
    final initial = DateTime(currentZ.year, currentZ.month, currentZ.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked == null || !mounted) return;

    final updatedUtc = ZurichTime.wallClockToUtc(
      picked.year,
      picked.month,
      picked.day,
    );
    widget.store.updatePreferences((prefs) {
      if (index < prefs.timetableQuarterStarts.length) {
        prefs.timetableQuarterStarts[index] = updatedUtc;
        prefs.timetableQuarterStarts.sort();
      }
    });
  }

  void _addNextQuarterStart() {
    widget.store.updatePreferences((prefs) {
      final sorted = List<DateTime>.from(prefs.timetableQuarterStarts)..sort();
      final last = sorted.isNotEmpty
          ? sorted.last
          : ZurichTime.startOfDayUtc(DateTime.now().toUtc());
      final next = ZurichTime.addZurichMonths(last, 3);
      prefs.timetableQuarterStarts.add(next);
      prefs.timetableQuarterStarts.sort();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final isDe = widget.store.preferences.language == AppLanguage.german;
        final calendars = widget.store.availableDeviceCalendars;
        final quarterStarts = widget.store.preferences.timetableQuarterStarts;
        final feeds = widget.store.preferences.outlookCalendarFeeds;

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            title: Text(l10n.calendarsButtonLabel),
            automaticallyImplyLeading: false,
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
          body: ListView(
            padding: const EdgeInsets.all(BbcSpacing.md),
            children: [
              _buildOutlookSection(context, c, l10n, isDe),
              const SizedBox(height: BbcSpacing.lg),
              SectionHeader(
                title: isDe ? 'Geräte-Kalender' : 'Device Calendars',
                trailing: widget.store.deviceCalendarAuthStatus ==
                        DeviceCalendarAuthStatus.granted
                    ? TextButton.icon(
                        onPressed: () => widget.store.refreshDeviceCalendars(),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: Text(l10n.refreshCalendarsLabel),
                      )
                    : null,
              ),
              const SizedBox(height: BbcSpacing.xs),
              BbcCard(
                padding: EdgeInsets.zero,
                child: _buildDeviceCalendarsBody(context, calendars, l10n, isDe),
              ),
              const SizedBox(height: BbcSpacing.lg),
              const SectionHeader(title: 'BBCAG Extranet'),
              const SizedBox(height: BbcSpacing.xs),
              BbcCard(
                padding: EdgeInsets.zero,
                child: SwitchListTile(
                  value: widget.store.preferences.showExtranetSchoolDays,
                  activeThumbColor: c.brandPrimary,
                  title: Text(
                    l10n.showSchoolDaysLabel,
                    style: BbcTypography.bodyMedium.copyWith(
                      color: c.inkPrimary,
                    ),
                  ),
                  onChanged: (value) {
                    widget.store.updatePreferences((prefs) {
                      prefs.showExtranetSchoolDays = value;
                    });
                  },
                ),
              ),
              const SizedBox(height: BbcSpacing.lg),
              BbcCard(
                padding: EdgeInsets.zero,
                child: Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: BbcSpacing.md,
                      vertical: 2,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      BbcSpacing.md,
                      0,
                      BbcSpacing.md,
                      BbcSpacing.md,
                    ),
                    title: Text(
                      isDe ? 'Manueller ICS-Link' : 'Manual ICS Link',
                      style: BbcTypography.bodyMedium.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                    children: [
                      const HairlineDivider(),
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
                              widget.store.updatePreferences((prefs) {
                                prefs.icsTimetableURL =
                                    _icsController.text.trim();
                              });
                              unawaited(widget.store.refreshICS());
                            },
                            style: BbcButtonStyles.compactNeutral(context),
                            child: Text(l10n.saveAndSync),
                          ),
                          if (widget.store.preferences.icsTimetableURL
                              .isNotEmpty)
                            OutlinedButton(
                              onPressed: () {
                                _icsController.clear();
                                widget.store.updatePreferences((prefs) {
                                  prefs.icsTimetableURL = '';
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
                      ],
                      if (feeds.isNotEmpty) ...[
                        const SizedBox(height: BbcSpacing.sm),
                        const HairlineDivider(),
                        for (var i = 0; i < feeds.length; i++) ...[
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: feeds[i].isEnabled,
                            activeColor: c.brandPrimary,
                            title: Text(
                              feeds[i].name,
                              style: BbcTypography.bodyMedium.copyWith(
                                color: c.inkPrimary,
                              ),
                            ),
                            subtitle: Text(
                              feeds[i].url,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BbcTypography.caption.copyWith(
                                color: c.inkTertiary,
                              ),
                            ),
                            onChanged: (value) {
                              if (value == null) return;
                              final feedId = feeds[i].id;
                              widget.store.updatePreferences((prefs) {
                                final idx = prefs.outlookCalendarFeeds
                                    .indexWhere((f) => f.id == feedId);
                                if (idx >= 0) {
                                  prefs.outlookCalendarFeeds[idx].isEnabled =
                                      value;
                                }
                              });
                              widget.store.refreshOutlookFeeds();
                            },
                          ),
                          if (i < feeds.length - 1) const HairlineDivider(),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: BbcSpacing.lg),
              SectionHeader(
                title: isDe
                    ? 'Schulquartale (Stundenplan)'
                    : 'School Quarters (Timetable)',
                subtitle: isDe
                    ? 'Bestimmt den Wechsel des Mo/Di-Stundenplans.'
                    : 'Controls when the Mon/Tue timetable switches.',
              ),
              const SizedBox(height: BbcSpacing.xs),
              BbcCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < quarterStarts.length; i++) ...[
                      _QuarterStartRow(
                        index: i,
                        date: quarterStarts[i],
                        language: widget.store.preferences.language,
                        canDelete: quarterStarts.length > 2,
                        onPickDate: () => _pickQuarterStartDate(i),
                        onDelete: () {
                          widget.store.updatePreferences((prefs) {
                            if (i < prefs.timetableQuarterStarts.length &&
                                prefs.timetableQuarterStarts.length > 2) {
                              prefs.timetableQuarterStarts.removeAt(i);
                            }
                          });
                        },
                      ),
                      if (i < quarterStarts.length - 1) const HairlineDivider(),
                    ],
                    const HairlineDivider(),
                    ListTile(
                      leading: Icon(
                        Icons.add_circle_outline_rounded,
                        color: c.brandPrimary,
                        size: 20,
                      ),
                      title: Text(
                        isDe
                            ? 'Nächsten Quartalsbeginn hinzufügen'
                            : 'Add next quarter start',
                        style: BbcTypography.bodyMedium.copyWith(
                          color: c.brandPrimary,
                        ),
                      ),
                      onTap: _addNextQuarterStart,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: BbcSpacing.xl),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOutlookSection(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final prefs = widget.store.preferences;
    final connected = prefs.isOutlookConnected;
    final email = prefs.outlookAccountEmail.trim();
    final outlookCalendars = prefs.outlookCalendars;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.microsoftOutlookTitle,
          trailing: connected
              ? TextButton.icon(
                  onPressed: () => unawaited(
                    widget.store.refreshOutlookCalendars(interactive: true),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(isDe ? 'Aktualisieren' : 'Refresh'),
                )
              : null,
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      connected && email.isNotEmpty
                          ? email
                          : l10n.outlookCalendarPickerSubtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.caption.copyWith(
                        color: connected ? c.inkPrimary : c.inkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  SourceBadge(
                    label: connected ? l10n.connected : l10n.notConnected,
                    color: connected ? c.positive : c.inkTertiary,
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
                    OutlinedButton(
                      onPressed: () =>
                          unawaited(widget.store.disconnectOutlook()),
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(isDe ? 'Trennen' : 'Disconnect'),
                    ),
                  ],
                ],
              ),
              if (outlookCalendars.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.sm),
                const HairlineDivider(),
                for (var i = 0; i < outlookCalendars.length; i++) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: outlookCalendars[i].isSelected,
                    activeColor: c.brandPrimary,
                    title: Text(
                      outlookCalendars[i].name,
                      style: BbcTypography.bodyMedium
                          .copyWith(color: c.inkPrimary),
                    ),
                    subtitle: (outlookCalendars[i].accountEmail ?? '').isNotEmpty
                        ? Text(
                            outlookCalendars[i].accountEmail!,
                            style: BbcTypography.caption
                                .copyWith(color: c.inkSecondary),
                          )
                        : null,
                    onChanged: (_) => unawaited(
                      widget.store
                          .toggleOutlookCalendarChoice(outlookCalendars[i].id),
                    ),
                  ),
                  if (i < outlookCalendars.length - 1) const HairlineDivider(),
                ],
              ],
              if (widget.store.outlookSync.lastError != null) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.error,
                  message: widget.store.outlookSync.lastError!,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeviceCalendarsBody(
    BuildContext context,
    List<DeviceCalendarSummary> calendars,
    L10n l10n,
    bool isDe,
  ) {
    final c = context.bbcColors;
    final status = widget.store.deviceCalendarAuthStatus;

    if (status != DeviceCalendarAuthStatus.granted) {
      return Padding(
        padding: const EdgeInsets.all(BbcSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status == DeviceCalendarAuthStatus.denied
                  ? l10n.calendarAccessDenied
                  : (isDe
                      ? 'Keine Geräte-Kalender freigegeben. Erteile die Kalenderberechtigung in den Systemeinstellungen oder beim Onboarding.'
                      : 'No device calendars granted yet. Grant calendar permission in system settings or onboarding.'),
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
            const SizedBox(height: BbcSpacing.xs),
            OutlinedButton.icon(
              onPressed: () => widget.store.requestDeviceCalendarAccess(),
              style: BbcButtonStyles.compactNeutral(context),
              icon: const Icon(Icons.calendar_today_outlined, size: 15),
              label: Text(l10n.refreshCalendarsLabel),
            ),
          ],
        ),
      );
    }

    if (calendars.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(BbcSpacing.md),
        child: Text(
          l10n.noData,
          style: BbcTypography.body.copyWith(color: c.inkSecondary),
        ),
      );
    }

    final selectedIds = widget.store.preferences.selectedDeviceCalendarIDs;

    return Column(
      children: [
        for (var i = 0; i < calendars.length; i++) ...[
          CheckboxListTile(
            value: selectedIds.contains(calendars[i].id),
            activeColor: c.brandPrimary,
            secondary: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _calendarDotColor(calendars[i], c),
                shape: BoxShape.circle,
              ),
            ),
            title: Text(
              calendars[i].title,
              style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
            ),
            subtitle: Text(
              calendars[i].sourceTitle,
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
            onChanged: (_) => widget.store.toggleDeviceCalendar(calendars[i].id),
          ),
          if (i < calendars.length - 1) const HairlineDivider(),
        ],
      ],
    );
  }

  Color _calendarDotColor(DeviceCalendarSummary summary, BbcColors c) {
    final hex = summary.colorHex;
    if (hex != null && hex.length == 7 && hex.startsWith('#')) {
      final parsed = int.tryParse(hex.substring(1), radix: 16);
      if (parsed != null) {
        return Color(0xFF000000 | parsed);
      }
    }
    return summary.isOutlookSource ? c.mysticBlue : c.interiorGreen;
  }
}

class _QuarterStartRow extends StatelessWidget {
  const _QuarterStartRow({
    required this.index,
    required this.date,
    required this.language,
    required this.canDelete,
    required this.onPickDate,
    required this.onDelete,
  });

  final int index;
  final DateTime date;
  final AppLanguage language;
  final bool canDelete;
  final VoidCallback onPickDate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDe = language == AppLanguage.german;
    final z = ZurichTime.toZurich(date);
    final formatted = DateFormat('dd.MM.yyyy', language.localeTag).format(
      DateTime(z.year, z.month, z.day),
    );

    return ListTile(
      title: Text(
        isDe ? 'Beginn ${index + 1}' : 'Start ${index + 1}',
        style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            onPressed: onPickDate,
            style: BbcButtonStyles.compactNeutral(context),
            icon: const Icon(Icons.edit_calendar_outlined, size: 15),
            label: Text(
              formatted,
              style: BbcTypography.tabular(
                BbcTypography.captionBold.copyWith(color: c.inkPrimary),
              ),
            ),
          ),
          if (canDelete) ...[
            const SizedBox(width: 4),
            IconButton(
              onPressed: onDelete,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: c.inkTertiary,
              ),
              tooltip: isDe ? 'Entfernen' : 'Remove',
            ),
          ],
        ],
      ),
      onTap: onPickDate,
    );
  }
}
