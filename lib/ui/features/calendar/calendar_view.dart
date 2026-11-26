import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'calendar_sources_sheet.dart';
import 'calendar_view_model.dart';

/// Main Calendar tab supporting Agenda, Week, and Month modes,
/// collapsible quarterly Mon/Tue timetables, and smart weekday filtering.
class CalendarView extends StatefulWidget {
  const CalendarView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<CalendarView> {
  late CalendarViewMode _mode;
  late DateTime _selectedDate;
  late DateTime _displayedMonth;
  int? _selectedQuarterIndex;

  @override
  void initState() {
    super.initState();
    _mode = widget.store.preferences.defaultCalendarMode;
    final today = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
    _selectedDate = today;
    _displayedMonth = today;
  }

  void _jumpToToday() {
    final today = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
    setState(() {
      _selectedDate = today;
      _displayedMonth = today;
    });
  }

  void _shiftDisplayedMonth(int delta, CalendarViewModel vm) {
    final nextMonth = ZurichTime.addZurichMonths(_displayedMonth, delta);
    final zNext = ZurichTime.toZurich(nextMonth);
    final today = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
    final zToday = ZurichTime.toZurich(today);

    DateTime nextSelected;
    if (zNext.year == zToday.year && zNext.month == zToday.month) {
      nextSelected = today;
    } else {
      final firstOfMonth = ZurichTime.wallClockToUtc(zNext.year, zNext.month, 1);
      final daysCount = ZurichTime.daysInMonth(zNext.year, zNext.month);
      nextSelected = firstOfMonth;
      for (var d = 0; d < daysCount; d++) {
        final candidate = ZurichTime.addZurichDays(firstOfMonth, d);
        if (vm.hasEventsOn(candidate)) {
          nextSelected = candidate;
          break;
        }
      }
    }

    setState(() {
      _displayedMonth = nextMonth;
      _selectedDate = nextSelected;
    });
  }

  void _openSourcesSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CalendarSourcesSheet(store: widget.store),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final vm = CalendarViewModel(widget.store);

        final hasNoTimetableConfigured = widget
                .store.preferences.icsTimetableURL
                .trim()
                .isEmpty &&
            widget.store.preferences.tam.stundenplanICSURL.trim().isEmpty &&
            widget.store.preferences.tam.vocationalICSURL.trim().isEmpty &&
            widget.store.tamStundenplanEvents.isEmpty;

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            leadingWidth: 84,
            leading: TextButton(
              onPressed: _jumpToToday,
              child: Text(
                l10n.today,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            title: Text(l10n.navCalendar),
            actions: [
              IconButton(
                onPressed: _openSourcesSheet,
                tooltip: l10n.calendarsButtonLabel,
                icon: Icon(Icons.event_note_outlined, color: c.brandPrimary),
              ),
              IconButton(
                onPressed: () => widget.store.openSettings(),
                tooltip: l10n.navSettings,
                icon: Icon(Icons.settings_outlined, color: c.brandPrimary),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => widget.store.refreshAll(manual: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                SegmentedButton<CalendarViewMode>(
                  showSelectedIcon: false,
                  segments: [
                    for (final item in CalendarViewMode.values)
                      ButtonSegment<CalendarViewMode>(
                        value: item,
                        label: Text(
                          item.displayLabel(widget.store.preferences.language),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) return;
                    setState(() => _mode = selection.first);
                  },
                ),
                const SizedBox(height: BbcSpacing.md),
                _SmartScheduleControlCard(
                  store: widget.store,
                  l10n: l10n,
                ),
                if (hasNoTimetableConfigured) ...[
                  const SizedBox(height: BbcSpacing.md),
                  StatusBanner(
                    severity: StatusSeverity.info,
                    message: l10n.calendarICSHint,
                    actionTitle: l10n.navSettings,
                    onAction: () =>
                        widget.store.openSettings(tab: SettingsTab.connections),
                  ),
                ],
                const SizedBox(height: BbcSpacing.md),
                if (_mode == CalendarViewMode.agenda) ...[
                  ..._buildQuarterlyTimetables(vm, l10n),
                  _buildAgendaContent(vm, l10n),
                ] else if (_mode == CalendarViewMode.week) ...[
                  _buildWeekContent(vm, l10n),
                ] else ...[
                  _buildMonthContent(vm, l10n),
                ],
                const SizedBox(height: BbcSpacing.xl),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildQuarterlyTimetables(CalendarViewModel vm, L10n l10n) {
    final timetables = vm.quarterlyTimetables;
    if (timetables.isEmpty) return const [];

    final active = vm.activeQuarterlyTimetable;
    final defaultIndex = active != null ? timetables.indexOf(active) : 0;
    final safeDefault = defaultIndex >= 0 ? defaultIndex : 0;
    final currentIndex =
        (_selectedQuarterIndex ?? safeDefault).clamp(0, timetables.length - 1);

    return [
      _QuarterlyTimetableCard(
        timetable: timetables[currentIndex],
        language: widget.store.preferences.language,
        quarterIndex: currentIndex,
        quarterCount: timetables.length,
        onPreviousQuarter: currentIndex > 0
            ? () => setState(() => _selectedQuarterIndex = currentIndex - 1)
            : null,
        onNextQuarter: currentIndex < timetables.length - 1
            ? () => setState(() => _selectedQuarterIndex = currentIndex + 1)
            : null,
      ),
      const SizedBox(height: BbcSpacing.md),
    ];
  }

  Widget _buildAgendaContent(CalendarViewModel vm, L10n l10n) {
    final allSections = vm.agendaSections;
    if (allSections.isEmpty && vm.quarterlyTimetables.isEmpty) {
      return EmptyStateView(
        icon: Icons.calendar_today_outlined,
        title: l10n.noCalendarEventsTitle,
        message: l10n.noCalendarEventsBody,
      );
    }

    final today = ZurichTime.startOfDayUtc(DateTime.now().toUtc());
    CalendarDaySection? todaySection;
    for (final s in allSections) {
      if (ZurichTime.isSameZurichDay(s.dayStart, today)) {
        todaySection = s;
        break;
      }
    }
    final todayEvents = todaySection?.events ?? const <UnifiedCalendarEvent>[];

    return _buildDayScheduleBlock(
      day: today,
      events: todayEvents,
      l10n: l10n,
      compactTimeline: true,
    );
  }

  Widget _buildDayScheduleBlock({
    required DateTime day,
    required List<UnifiedCalendarEvent> events,
    required L10n l10n,
    required bool compactTimeline,
  }) {
    final c = context.bbcColors;
    final cancelledEvents = events.where((e) => e.isCancelled).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDaySectionHeader(
          dayStart: day,
          events: events,
          l10n: l10n,
        ),
        const SizedBox(height: BbcSpacing.xs),
        if (cancelledEvents.isNotEmpty) ...[
          _CancelledSummaryBanner(
            cancelledEvents: cancelledEvents,
            badgeLabel: l10n.lessonCancelledBadge,
          ),
          const SizedBox(height: BbcSpacing.xs),
        ],
        if (events.isEmpty)
          BbcCard(
            child: Text(
              l10n.noEventsDay,
              style: BbcTypography.body.copyWith(color: c.inkSecondary),
            ),
          )
        else if (events.any(
          (e) => !e.isAllDay && e.endDate.isAfter(e.startDate),
        ))
          _DayTimelineCard(
            day: day,
            events: events,
            language: widget.store.preferences.language,
            l10n: l10n,
            compactRange: compactTimeline,
            onTapEvent: (event) => _showEventDetailSheet(event, l10n),
          )
        else
          _EventsListContainer(
            events: events,
            language: widget.store.preferences.language,
            l10n: l10n,
            onTapEvent: (event) => _showEventDetailSheet(event, l10n),
          ),
      ],
    );
  }

  Widget _buildWeekContent(CalendarViewModel vm, L10n l10n) {
    final c = context.bbcColors;
    final days = vm.weekDays(_selectedDate);
    final locale = widget.store.preferences.language.localeTag;
    final shortWeekdayFmt = DateFormat('EEE', locale);
    final dayNumFmt = DateFormat('d', locale);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () {
                setState(() {
                  _selectedDate = ZurichTime.addZurichDays(_selectedDate, -7);
                });
              },
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous week',
            ),
            Expanded(
              child: Text(
                l10n.formatMonthYear(ZurichTime.toZurich(_selectedDate)),
                textAlign: TextAlign.center,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
            ),
            IconButton(
              onPressed: () {
                setState(() {
                  _selectedDate = ZurichTime.addZurichDays(_selectedDate, 7);
                });
              },
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next week',
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: const EdgeInsets.all(BbcSpacing.xs),
          child: Row(
            children: [
              for (final day in days)
                Expanded(
                  child: _CalendarDayCell(
                    day: day,
                    topLabel: shortWeekdayFmt
                        .format(ZurichTime.toZurich(day))
                        .toUpperCase(),
                    dayLabel: dayNumFmt.format(ZurichTime.toZurich(day)),
                    isSelected: ZurichTime.isSameZurichDay(day, _selectedDate),
                    isToday: ZurichTime.isSameZurichDay(
                      day,
                      DateTime.now().toUtc(),
                    ),
                    events: vm.eventsOn(day),
                    onTap: () => setState(() => _selectedDate = day),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        _buildSelectedDaySection(vm, l10n),
      ],
    );
  }

  Widget _buildMonthContent(CalendarViewModel vm, L10n l10n) {
    final c = context.bbcColors;
    final cells = vm.monthGridDays(_displayedMonth);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final weekdayHeaders = isDe
        ? const ['MO', 'DI', 'MI', 'DO', 'FR', 'SA', 'SO']
        : const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
    final dayNumFmt =
        DateFormat('d', widget.store.preferences.language.localeTag);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => _shiftDisplayedMonth(-1, vm),
              icon: const Icon(Icons.chevron_left_rounded),
              tooltip: 'Previous month',
            ),
            Expanded(
              child: Text(
                l10n.formatMonthYear(ZurichTime.toZurich(_displayedMonth)),
                textAlign: TextAlign.center,
                style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
              ),
            ),
            IconButton(
              onPressed: () => _shiftDisplayedMonth(1, vm),
              icon: const Icon(Icons.chevron_right_rounded),
              tooltip: 'Next month',
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: const EdgeInsets.all(BbcSpacing.sm),
          child: Column(
            children: [
              Row(
                children: [
                  for (final label in weekdayHeaders)
                    Expanded(
                      child: Center(
                        child: Text(
                          label,
                          style: BbcTypography.micro.copyWith(
                            color: c.inkTertiary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: BbcSpacing.xs),
              for (var weekStart = 0; weekStart < cells.length; weekStart += 7)
                Padding(
                  padding: EdgeInsets.only(
                    bottom: weekStart + 7 < cells.length ? 4 : 0,
                  ),
                  child: Row(
                    children: [
                      for (var col = 0; col < 7; col++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Builder(
                              builder: (context) {
                                final date = cells[weekStart + col];
                                if (date == null) {
                                  return const SizedBox(height: 44);
                                }
                                return _CalendarDayCell(
                                  day: date,
                                  dayLabel: dayNumFmt
                                      .format(ZurichTime.toZurich(date)),
                                  isSelected: ZurichTime.isSameZurichDay(
                                    date,
                                    _selectedDate,
                                  ),
                                  isToday: ZurichTime.isSameZurichDay(
                                    date,
                                    DateTime.now().toUtc(),
                                  ),
                                  events: vm.eventsOn(date),
                                  compact: true,
                                  onTap: () =>
                                      setState(() => _selectedDate = date),
                                );
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        _buildSelectedDaySection(vm, l10n),
      ],
    );
  }

  Widget _buildSelectedDaySection(CalendarViewModel vm, L10n l10n) {
    return _buildDayScheduleBlock(
      day: _selectedDate,
      events: vm.eventsOn(_selectedDate),
      l10n: l10n,
      compactTimeline: false,
    );
  }

  void _showEventDetailSheet(UnifiedCalendarEvent event, L10n l10n) {
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final locale = widget.store.preferences.language.localeTag;
    final zStart = ZurichTime.toZurich(event.startDate);
    final dateStr = DateFormat('EEEE, dd.MM.yyyy', locale)
        .format(DateTime(zStart.year, zStart.month, zStart.day));
    final timeStr = event.isAllDay
        ? l10n.allDay
        : (event.endDate.isAfter(event.startDate)
            ? '${ZurichTime.formatHHmm(event.startDate)} - ${ZurichTime.formatHHmm(event.endDate)}'
            : ZurichTime.formatHHmm(event.startDate));
    final subtitleText = (event.subtitle ?? '').trim();
    final locationText = (event.location ?? '').trim();

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final c = ctx.bbcColors;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            BbcSpacing.lg,
            BbcSpacing.md,
            BbcSpacing.lg,
            BbcSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _calendarEventAccentColor(event, c),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      subtitleText.isNotEmpty
                          ? subtitleText
                          : event.source.displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.captionBold.copyWith(
                        color: _calendarEventAccentColor(event, c),
                      ),
                    ),
                  ),
                  if (event.isCancelled)
                    CancelledPill(label: l10n.lessonCancelledBadge),
                ],
              ),
              const SizedBox(height: BbcSpacing.xs),
              Text(
                event.title,
                style: BbcTypography.sectionTitle.copyWith(
                  color: c.inkPrimary,
                  decoration:
                      event.isCancelled ? TextDecoration.lineThrough : null,
                ),
              ),
              const SizedBox(height: BbcSpacing.sm),
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 16, color: c.inkSecondary),
                  const SizedBox(width: BbcSpacing.xs),
                  Expanded(
                    child: Text(
                      '$dateStr · $timeStr',
                      style: BbcTypography.body.copyWith(color: c.inkSecondary),
                    ),
                  ),
                ],
              ),
              if (locationText.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: c.inkSecondary,
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Expanded(
                      child: Text(
                        locationText,
                        style:
                            BbcTypography.body.copyWith(color: c.inkSecondary),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: BbcSpacing.md),
              if (event.source == DataSourceKind.moodle && event.url != null) ...[
                BbcGradientButton(
                  label: isDe ? 'In Moodle öffnen' : 'Open in Moodle',
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    widget.store.openMoodleWeb(
                      urlString: event.url!,
                      title: event.title,
                    );
                  },
                ),
                const SizedBox(height: BbcSpacing.xs),
              ],
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: BbcButtonStyles.secondary(ctx),
                child: Text(l10n.done),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDaySectionHeader({
    required DateTime dayStart,
    required List<UnifiedCalendarEvent> events,
    required L10n l10n,
  }) {
    final c = context.bbcColors;
    final z = ZurichTime.toZurich(dayStart);
    final dayTitle = DateFormat(
      'EEEE, d.M.yyyy',
      widget.store.preferences.language.localeTag,
    ).format(DateTime(z.year, z.month, z.day));
    final isToday = ZurichTime.isSameZurichDay(dayStart, DateTime.now().toUtc());
    final cancelledCount = events.where((e) => e.isCancelled).length;

    return Row(
      children: [
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: BbcSpacing.xs,
            runSpacing: 4,
            children: [
              Text(
                dayTitle,
                style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
              ),
              if (isToday)
                SourceBadge(
                  label: l10n.today,
                  color: c.brandBlue,
                ),
            ],
          ),
        ),
        if (cancelledCount > 0) ...[
          const SizedBox(width: BbcSpacing.xs),
          Text(
            l10n.cancellationsCountBadge(cancelledCount),
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: c.sbbRed),
            ),
          ),
        ] else if (events.isNotEmpty) ...[
          const SizedBox(width: BbcSpacing.xs),
          Text(
            '${events.length}',
            style: BbcTypography.tabular(
              BbcTypography.caption.copyWith(color: c.inkTertiary),
            ),
          ),
        ],
      ],
    );
  }
}

class _SmartScheduleControlCard extends StatelessWidget {
  const _SmartScheduleControlCard({
    required this.store,
    required this.l10n,
  });

  final AppStore store;
  final L10n l10n;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return BbcCard(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.smartScheduleSplitToggle,
              style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
            ),
          ),
          Switch(
            value: store.preferences.smartWeekdayCalendarSplit,
            activeThumbColor: c.brandPrimary,
            onChanged: (value) {
              store.updatePreferences((prefs) {
                prefs.smartWeekdayCalendarSplit = value;
              });
            },
          ),
        ],
      ),
    );
  }
}

class _QuarterlyTimetableCard extends StatefulWidget {
  const _QuarterlyTimetableCard({
    required this.timetable,
    required this.language,
    required this.quarterIndex,
    required this.quarterCount,
    this.onPreviousQuarter,
    this.onNextQuarter,
  });

  final QuarterlyTimetable timetable;
  final AppLanguage language;
  final int quarterIndex;
  final int quarterCount;
  final VoidCallback? onPreviousQuarter;
  final VoidCallback? onNextQuarter;

  @override
  State<_QuarterlyTimetableCard> createState() =>
      _QuarterlyTimetableCardState();
}

class _QuarterlyTimetableCardState extends State<_QuarterlyTimetableCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDe = widget.language == AppLanguage.german;
    final title = isDe
        ? 'Stundenplan · Montag & Dienstag'
        : 'Timetable · Monday & Tuesday';
    final subtitle = _quarterLabel(widget.timetable);

    return BbcCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _expanded,
          onExpansionChanged: (v) => setState(() => _expanded = v),
          tilePadding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.md,
            vertical: 4,
          ),
          childrenPadding: const EdgeInsets.fromLTRB(
            BbcSpacing.md,
            0,
            BbcSpacing.md,
            BbcSpacing.md,
          ),
          title: Text(
            title,
            style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
          ),
          subtitle: Text(
            subtitle,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
          children: [
            const HairlineDivider(),
            if (widget.quarterCount > 1) ...[
              const SizedBox(height: BbcSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      subtitle,
                      style: BbcTypography.captionBold.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 20),
                    tooltip: isDe ? 'Vorheriges Quartal' : 'Previous quarter',
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.onPreviousQuarter,
                  ),
                  Text(
                    '${widget.quarterIndex + 1} / ${widget.quarterCount}',
                    style: BbcTypography.tabular(
                      BbcTypography.captionBold.copyWith(color: c.inkPrimary),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                    tooltip: isDe ? 'Nächstes Quartal' : 'Next quarter',
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.onNextQuarter,
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.xs),
            ] else
              const SizedBox(height: BbcSpacing.sm),
            for (var d = 0; d < widget.timetable.days.length; d++) ...[
              _buildQuarterDay(widget.timetable.days[d], isDe, c),
              if (d < widget.timetable.days.length - 1)
                const SizedBox(height: BbcSpacing.md),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuarterDay(QuarterlyTimetableDay day, bool isDe, BbcColors c) {
    final dayName = isDe
        ? (day.weekday == 2 ? 'Montag' : 'Dienstag')
        : (day.weekday == 2 ? 'Monday' : 'Tuesday');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dayName,
          style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
        ),
        const SizedBox(height: BbcSpacing.xs),
        for (final lesson in day.lessons) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 54,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ZurichTime.formatHHmm(lesson.startDate),
                        style: BbcTypography.tabular(
                          BbcTypography.captionBold.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                      ),
                      Text(
                        ZurichTime.formatHHmm(lesson.endDate),
                        style: BbcTypography.tabular(
                          BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: BbcSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lesson.title,
                        style: BbcTypography.bodyMedium.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                      if ((lesson.subtitle ?? '').isNotEmpty ||
                          (lesson.location ?? '').isNotEmpty)
                        Text(
                          [lesson.subtitle, lesson.location]
                              .whereType<String>()
                              .where((s) => s.isNotEmpty)
                              .join(' · '),
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _quarterLabel(QuarterlyTimetable timetable) {
    final fmt = DateFormat('dd.MM.yyyy', widget.language.localeTag);
    final zStart = ZurichTime.toZurich(timetable.start);
    final lastUtc = ZurichTime.addZurichDays(timetable.end, -1);
    final zEnd = ZurichTime.toZurich(lastUtc);
    final period =
        '${fmt.format(DateTime(zStart.year, zStart.month, zStart.day))} - ${fmt.format(DateTime(zEnd.year, zEnd.month, zEnd.day))}';
    return widget.language == AppLanguage.german
        ? 'Quartal · $period'
        : 'Quarter · $period';
  }
}

Color _calendarEventAccentColor(UnifiedCalendarEvent event, BbcColors c) {
  if (event.source != DataSourceKind.outlook) {
    return _EventRow._sourceColor(event.source, c);
  }
  final name = (event.subtitle ?? '').trim();
  if (name.isEmpty) return c.mysticBlue;
  final palette = <Color>[
    c.mysticBlue,
    c.interiorGreen,
    const Color(0xFFD97706),
    c.brandPrimary,
    const Color(0xFF0EA5E9),
  ];
  final idx =
      name.codeUnits.fold<int>(0, (acc, u) => (acc * 37 + u) & 0x7FFFFFFF) %
          palette.length;
  return palette[idx];
}

class _DayTimelineCard extends StatelessWidget {
  const _DayTimelineCard({
    required this.day,
    required this.events,
    required this.language,
    required this.l10n,
    required this.compactRange,
    required this.onTapEvent,
  });

  final DateTime day;
  final List<UnifiedCalendarEvent> events;
  final AppLanguage language;
  final L10n l10n;
  final bool compactRange;
  final ValueChanged<UnifiedCalendarEvent> onTapEvent;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final layout = DayTimelineLayout.compute(
      events,
      compactRange: compactRange,
    );

    final distinctCalendars = <String, Color>{};
    for (final event in events) {
      final rawLabel = event.source == DataSourceKind.outlook ||
              event.source == DataSourceKind.deviceCalendar
          ? CalendarViewModel.shortCalendarLabel(
              (event.subtitle ?? event.source.displayLabel).trim(),
            )
          : event.source.displayLabel;
      final key = rawLabel.isNotEmpty ? rawLabel : event.source.displayLabel;
      distinctCalendars.putIfAbsent(
        key,
        () => _calendarEventAccentColor(event, c),
      );
    }

    final hourHeight = compactRange ? 54.0 : 58.0;
    final hourCount = math.max(1, layout.endHour - layout.startHour);
    final gridHeight = hourCount * hourHeight;
    const verticalPad = 8.0;
    final totalHeight = gridHeight + verticalPad * 2;
    const labelWidth = 44.0;
    const lineLeft = 50.0;

    final nowUtc = DateTime.now().toUtc();
    final isToday = ZurichTime.isSameZurichDay(day, nowUtc);
    final zNow = ZurichTime.toZurich(nowUtc);
    final nowMinutesFromStart =
        (zNow.hour * 60 + zNow.minute) - layout.startHour * 60.0;
    final showNowLine = isToday &&
        nowMinutesFromStart >= 0 &&
        nowMinutesFromStart <= hourCount * 60.0;

    return BbcCard(
      padding: const EdgeInsets.all(BbcSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (distinctCalendars.length >= 2) ...[
            Wrap(
              spacing: BbcSpacing.sm,
              runSpacing: 4,
              children: [
                for (final entry in distinctCalendars.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.micro.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: BbcSpacing.xs),
          ],
          if (layout.allDayEvents.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final event in layout.allDayEvents)
                  Builder(
                    builder: (context) {
                      final accent = event.isCancelled
                          ? c.sbbRed
                          : _calendarEventAccentColor(event, c);
                      return InkWell(
                        onTap: () => onTapEvent(event),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.24 : 0.13),
                            borderRadius: BorderRadius.circular(6),
                            border: Border(
                              left: BorderSide(color: accent, width: 3),
                            ),
                          ),
                          child: Text(
                            '${l10n.allDay}: ${event.title}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BbcTypography.captionBold.copyWith(
                              color: c.inkPrimary,
                              decoration: event.isCancelled
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: BbcSpacing.xs),
            const HairlineDivider(),
            const SizedBox(height: BbcSpacing.xs),
          ],
          SizedBox(
            height: totalHeight,
            child: Stack(
              children: [
                for (var h = layout.startHour; h <= layout.endHour; h++) ...[
                  Positioned(
                    left: 0,
                    width: labelWidth,
                    top: verticalPad + (h - layout.startHour) * hourHeight - 7,
                    child: Text(
                      '${h.toString().padLeft(2, '0')}:00',
                      textAlign: TextAlign.right,
                      style: BbcTypography.tabular(
                        BbcTypography.micro.copyWith(color: c.inkTertiary),
                      ),
                    ),
                  ),
                  Positioned(
                    left: lineLeft,
                    right: 0,
                    top: verticalPad + (h - layout.startHour) * hourHeight,
                    child: Container(height: 1, color: c.hairline),
                  ),
                ],
                Positioned(
                  left: lineLeft,
                  right: 0,
                  top: verticalPad,
                  height: gridHeight,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final maxW = constraints.maxWidth;
                      return Stack(
                        children: [
                          for (final block in layout.blocks)
                            _buildTimelineBlock(
                              block: block,
                              hourHeight: hourHeight,
                              gridHeight: gridHeight,
                              availableWidth: maxW,
                              c: c,
                              isDark: isDark,
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (showNowLine)
                  Positioned(
                    left: lineLeft - 3,
                    right: 0,
                    top: verticalPad +
                        (nowMinutesFromStart / 60.0) * hourHeight -
                        3,
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: c.sbbRed,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 1.5,
                            color: c.sbbRed,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineBlock({
    required PositionedTimelineEvent block,
    required double hourHeight,
    required double gridHeight,
    required double availableWidth,
    required BbcColors c,
    required bool isDark,
  }) {
    final event = block.event;
    final accent = event.isCancelled
        ? c.sbbRed
        : _calendarEventAccentColor(event, c);
    final top = (block.startMinutes / 60.0) * hourHeight;
    final maxAllowedH = math.max(20.0, gridHeight - top);
    final rawH = (block.durationMinutes / 60.0) * hourHeight - 2.0;
    final height = rawH.clamp(20.0, maxAllowedH);
    final colCount = math.max(1, block.columnCount);
    final colW = availableWidth / colCount;
    final left = block.column * colW;
    final width = math.max(28.0, colW - (colCount > 1 ? 3.0 : 0.0));

    final loc = (event.location ?? '').trim();
    final timeStr = event.endDate.isAfter(event.startDate)
        ? '${ZurichTime.formatHHmm(event.startDate)} - ${ZurichTime.formatHHmm(event.endDate)}'
        : ZurichTime.formatHHmm(event.startDate);
    final detailStr = loc.isNotEmpty ? '$timeStr · $loc' : timeStr;
    final compactRow = height < 38.0;

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onTapEvent(event),
          borderRadius: BorderRadius.circular(7),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: width < 90 ? 5 : 8,
              vertical: compactRow ? 2 : 4,
            ),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.28 : 0.14),
              borderRadius: BorderRadius.circular(7),
              border: Border(
                left: BorderSide(color: accent, width: 3),
              ),
            ),
            child: compactRow
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      width > 130
                          ? '${ZurichTime.formatHHmm(event.startDate)}  ${event.title}'
                          : event.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.captionBold.copyWith(
                        fontSize: 11.5,
                        color: c.inkPrimary,
                        decoration: event.isCancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        event.title,
                        maxLines: height >= 64.0 ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.captionBold.copyWith(
                          fontSize: 12.5,
                          height: 1.15,
                          color: c.inkPrimary,
                          decoration: event.isCancelled
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        detailStr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.micro.copyWith(
                          fontSize: 10.5,
                          height: 1.1,
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    this.topLabel,
    required this.dayLabel,
    required this.isSelected,
    required this.isToday,
    required this.events,
    this.compact = false,
    required this.onTap,
  });

  final DateTime day;
  final String? topLabel;
  final String dayLabel;
  final bool isSelected;
  final bool isToday;
  final List<UnifiedCalendarEvent> events;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final hasCancelled = events.any((e) => e.isCancelled);

    final dotColors = <Color>[];
    if (hasCancelled) {
      dotColors.add(isSelected ? const Color(0xFFFF6B6B) : c.sbbRed);
    }
    for (final event in events) {
      if (dotColors.length >= 3) break;
      final dot = isSelected ? Colors.white : _calendarEventAccentColor(event, c);
      if (!dotColors.contains(dot)) {
        dotColors.add(dot);
      }
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 44 : 56),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: compact ? 4 : 8),
          decoration: BoxDecoration(
            color: isSelected ? c.brandBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (topLabel != null) ...[
                Text(
                  topLabel!,
                  style: BbcTypography.micro.copyWith(
                    color: isSelected ? Colors.white : c.inkTertiary,
                  ),
                ),
                const SizedBox(height: 3),
              ],
              Text(
                dayLabel,
                style: BbcTypography.tabular(
                  (compact ? BbcTypography.bodyMedium : BbcTypography.cardTitle)
                      .copyWith(
                    color: isSelected
                        ? Colors.white
                        : (isToday ? c.brandBlue : c.inkPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 3),
              SizedBox(
                height: 5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dotColors.isEmpty)
                      const SizedBox(width: 5, height: 5)
                    else
                      for (var i = 0; i < dotColors.length; i++) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            color: dotColors[i],
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelledSummaryBanner extends StatelessWidget {
  const _CancelledSummaryBanner({
    required this.cancelledEvents,
    required this.badgeLabel,
  });

  final List<UnifiedCalendarEvent> cancelledEvents;
  final String badgeLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final subjectNames = cancelledEvents.map((e) => e.title).join(', ');

    return CancelledAlertSurface(
      isCancelled: true,
      borderRadius: BbcRadius.control,
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.sm,
        vertical: 8,
      ),
      child: Row(
        children: [
          CancelledPill(label: badgeLabel),
          const SizedBox(width: BbcSpacing.xs),
          Expanded(
            child: Text(
              subjectNames,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.caption.copyWith(color: c.inkSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventsListContainer extends StatelessWidget {
  const _EventsListContainer({
    required this.events,
    required this.language,
    required this.l10n,
    required this.onTapEvent,
  });

  final List<UnifiedCalendarEvent> events;
  final AppLanguage language;
  final L10n l10n;
  final ValueChanged<UnifiedCalendarEvent> onTapEvent;

  @override
  Widget build(BuildContext context) {
    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++) ...[
            _EventRow(
              event: events[i],
              l10n: l10n,
              onTap: () => onTapEvent(events[i]),
            ),
            if (i < events.length - 1) const HairlineDivider(),
          ],
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.l10n,
    this.onTap,
  });

  final UnifiedCalendarEvent event;
  final L10n l10n;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final loc = (event.location ?? '').trim();
    final sub = CalendarViewModel.shortCalendarLabel(event.subtitle ?? '');
    final conciseLine = loc.isNotEmpty ? loc : sub;
    final accent = _calendarEventAccentColor(event, c);

    final content = CancelledAlertSurface(
      isCancelled: event.isCancelled,
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: 10,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 3,
            height: 32,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: BbcSpacing.sm),
          SizedBox(
            width: 64,
            child: event.isAllDay
                ? Text(
                    l10n.allDay,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: BbcTypography.captionBold.copyWith(
                      color: c.inkPrimary,
                      decoration: event.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ZurichTime.formatHHmm(event.startDate),
                        style: BbcTypography.tabular(
                          BbcTypography.captionBold.copyWith(
                            color: c.inkPrimary,
                            decoration: event.isCancelled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      if (event.endDate.isAfter(event.startDate))
                        Text(
                          ZurichTime.formatHHmm(event.endDate),
                          style: BbcTypography.tabular(
                            BbcTypography.caption.copyWith(
                              color: c.inkTertiary,
                              decoration: event.isCancelled
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BbcTypography.bodyMedium.copyWith(
                    color: c.inkPrimary,
                    decoration:
                        event.isCancelled ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (conciseLine.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    conciseLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (event.source == DataSourceKind.moodle && event.url != null) ...[
            const SizedBox(width: BbcSpacing.xs),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: c.inkTertiary,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      child: content,
    );
  }

  static Color _sourceColor(DataSourceKind source, BbcColors c) {
    switch (source) {
      case DataSourceKind.extranet:
        return c.brandBlue;
      case DataSourceKind.moodle:
        return c.brandMagenta;
      case DataSourceKind.icsTimetable:
        return c.interiorBlue;
      case DataSourceKind.outlook:
        return c.mysticBlue;
      case DataSourceKind.deviceCalendar:
        return c.interiorGreen;
      case DataSourceKind.webView:
        return c.inkSecondary;
      case DataSourceKind.tamIntranet:
        return c.brandPrimary;
    }
  }
}
