import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'courses_view_model.dart';
import 'file_preview_sheet.dart';

/// Detailed Moodle course screen with Overview, Materials, Assignments, and Announcements tabs.
class CourseDetailView extends StatefulWidget {
  const CourseDetailView({
    super.key,
    required this.store,
    required this.course,
  });

  final AppStore store;
  final MoodleCourse course;

  @override
  State<CourseDetailView> createState() => _CourseDetailViewState();
}

class _CourseDetailViewState extends State<CourseDetailView> {
  CourseDetailSectionTab _selectedTab = CourseDetailSectionTab.materials;
  List<MoodleCourseSection> _sections = const [];
  final Set<int> _expandedSectionIds = <int>{};
  bool _isLoadingContents = false;
  String? _contentError;

  @override
  void initState() {
    super.initState();
    _loadContents(forceRefresh: false);
  }

  Future<void> _loadContents({required bool forceRefresh}) async {
    setState(() {
      _isLoadingContents = true;
      _contentError = null;
    });
    try {
      final loaded = await widget.store.loadCourseContents(
        widget.course.id,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _sections = loaded;
        _isLoadingContents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _contentError = e.toString();
        _isLoadingContents = false;
      });
    }
  }

  void _openResourcePreview(MoodleModuleContent content) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FilePreviewSheet(
        store: widget.store,
        content: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final vm = CoursesViewModel(widget.store);

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            title: Text(
              widget.course.shortName.isEmpty
                  ? (widget.store.preferences.language == AppLanguage.german
                      ? 'Kurs'
                      : 'Course')
                  : widget.course.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: RefreshIndicator(
            onRefresh: () => _loadContents(forceRefresh: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                _buildHeaderCard(l10n),
                const SizedBox(height: BbcSpacing.md),
                _buildTabSelector(c, l10n),
                const SizedBox(height: BbcSpacing.md),
                if (_selectedTab == CourseDetailSectionTab.overview)
                  _buildOverviewTab(vm, l10n, c)
                else if (_selectedTab == CourseDetailSectionTab.materials)
                  _buildMaterialsTab(l10n, c)
                else if (_selectedTab == CourseDetailSectionTab.assignments)
                  _buildAssignmentsTab(vm, l10n, c)
                else
                  _buildAnnouncementsTab(vm, l10n, c),
                const SizedBox(height: BbcSpacing.md),
                OutlinedButton(
                  onPressed: () {
                    widget.store.openMoodleWeb(
                      urlString:
                          'https://moodle.bbcag.ch/course/view.php?id=${widget.course.id}',
                      title: widget.course.shortName.isEmpty
                          ? widget.course.fullName
                          : widget.course.shortName,
                    );
                  },
                  style: BbcButtonStyles.secondary(context),
                  child: Row(
                    children: [
                      Expanded(child: Text(l10n.openCourseMoodle)),
                      SourceBadge(
                        label: 'Moodle Web View',
                        color: c.brandMagenta,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: BbcSpacing.xl),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderCard(L10n l10n) {
    final progress = widget.course.progress;
    String? progressText;
    if (progress != null && progress.isFinite) {
      final pct = progress.clamp(0.0, 100.0).round();
      progressText = widget.store.preferences.language == AppLanguage.german
          ? '$pct% erledigt'
          : '$pct% complete';
    }

    final eyebrow = widget.course.shortName.isEmpty
        ? 'MOODLE COURSE'
        : 'MOODLE · ${widget.course.shortName.toUpperCase()}';

    return HeroSummaryCard(
      gradient: BBCBrandGradient.inspirationalPurple,
      eyebrow: eyebrow,
      title: widget.course.fullName,
      subtitle: widget.course.cleanSummary.isEmpty
          ? null
          : widget.course.cleanSummary,
      badgeText: progressText,
    );
  }

  Widget _buildTabSelector(BbcColors c, L10n l10n) {
    final tabs = [
      (CourseDetailSectionTab.overview, l10n.navOverview),
      (CourseDetailSectionTab.materials, l10n.segMaterials),
      (CourseDetailSectionTab.assignments, l10n.segAssignments),
      (CourseDetailSectionTab.announcements, l10n.segAnnouncements),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            ChoiceChip(
              label: Text(tabs[i].$2),
              selected: _selectedTab == tabs[i].$1,
              showCheckmark: false,
              selectedColor: c.brandPrimary,
              labelStyle: BbcTypography.captionBold.copyWith(
                color: _selectedTab == tabs[i].$1 ? Colors.white : c.inkPrimary,
              ),
              onSelected: (_) {
                setState(() => _selectedTab = tabs[i].$1);
              },
            ),
            if (i < tabs.length - 1) const SizedBox(width: BbcSpacing.xs),
          ],
        ],
      ),
    );
  }

  Widget _buildOverviewTab(CoursesViewModel vm, L10n l10n, BbcColors c) {
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final courseGrade = vm.gradeFor(widget.course.id);
    final visibleSections = _sections
        .where(
          (s) =>
              (s.visible ?? 1) != 0 &&
              (s.modules.isNotEmpty || s.cleanSummary.isNotEmpty),
        )
        .toList();
    final assignmentsCount = vm.assignmentsFor(widget.course.id).length;
    final announcementsCount = vm.announcementsFor(widget.course.id).length;
    final dateFmt = DateFormat(
      'dd.MM.yyyy',
      widget.store.preferences.language.localeTag,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MetricStrip(
          items: [
            MetricTileData(
              label: l10n.segMaterials,
              value: '${visibleSections.length}',
              tone: MetricTone.brand,
            ),
            MetricTileData(
              label: l10n.segAssignments,
              value: '$assignmentsCount',
              tone: MetricTone.neutral,
            ),
            MetricTileData(
              label: l10n.segAnnouncements,
              value: '$announcementsCount',
              tone: MetricTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.md),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((widget.course.categoryName ?? '').isNotEmpty) ...[
                _OverviewRow(
                  label: isDe ? 'Kategorie' : 'Category',
                  value: widget.course.categoryName!,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                  child: HairlineDivider(),
                ),
              ],
              if (courseGrade != null &&
                  (courseGrade.grade ?? courseGrade.rawGrade ?? '')
                      .isNotEmpty) ...[
                _OverviewRow(
                  label: isDe ? 'Kursresultat' : 'Course Grade',
                  value: courseGrade.grade ?? courseGrade.rawGrade ?? '',
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                  child: HairlineDivider(),
                ),
              ],
              if (widget.course.startDate != null) ...[
                _OverviewRow(
                  label: isDe ? 'Kursbeginn' : 'Start Date',
                  value: dateFmt.format(
                    ZurichTime.toZurich(widget.course.startDate!),
                  ),
                ),
                if (widget.course.endDate != null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: BbcSpacing.xs),
                    child: HairlineDivider(),
                  ),
              ],
              if (widget.course.endDate != null) ...[
                _OverviewRow(
                  label: isDe ? 'Kursende' : 'End Date',
                  value: dateFmt.format(
                    ZurichTime.toZurich(widget.course.endDate!),
                  ),
                ),
              ],
              if (widget.course.cleanSummary.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.sm),
                Text(
                  widget.course.cleanSummary,
                  style: BbcTypography.body.copyWith(color: c.inkSecondary),
                ),
              ] else if ((widget.course.categoryName ?? '').isEmpty &&
                  courseGrade == null &&
                  widget.course.startDate == null &&
                  widget.course.endDate == null) ...[
                Text(
                  l10n.noData,
                  style: BbcTypography.body.copyWith(color: c.inkSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMaterialsTab(L10n l10n, BbcColors c) {
    if (_isLoadingContents && _sections.isEmpty) {
      return BbcCard(
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: c.brandPrimary,
              ),
            ),
            const SizedBox(width: BbcSpacing.sm),
            Expanded(
              child: Text(
                l10n.loadingMaterials,
                style: BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
            ),
          ],
        ),
      );
    }

    if (_contentError != null && _sections.isEmpty) {
      return StatusBanner(
        severity: StatusSeverity.error,
        message: _contentError!,
        actionTitle: l10n.retry,
        onAction: () => _loadContents(forceRefresh: true),
      );
    }

    final visibleSections = _sections
        .where(
          (s) =>
              (s.visible ?? 1) != 0 &&
              (s.modules.isNotEmpty || s.cleanSummary.isNotEmpty),
        )
        .toList();

    if (visibleSections.isEmpty) {
      return EmptyStateView(
        icon: Icons.folder_outlined,
        title: l10n.noMaterials,
        message: l10n.noMaterialsMessage,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TextButton(
              onPressed: () {
                setState(() {
                  _expandedSectionIds
                    ..clear()
                    ..addAll(visibleSections.map((s) => s.id));
                });
              },
              child: Text(l10n.expandAll),
            ),
            const Spacer(),
            TextButton(
              onPressed: () {
                setState(() => _expandedSectionIds.clear());
              },
              child: Text(l10n.collapseAll),
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.xs),
        for (final section in visibleSections) ...[
          _MaterialSectionCard(
            section: section,
            isExpanded: _expandedSectionIds.contains(section.id),
            l10n: l10n,
            onToggle: (expanded) {
              setState(() {
                if (expanded) {
                  _expandedSectionIds.add(section.id);
                } else {
                  _expandedSectionIds.remove(section.id);
                }
              });
            },
            onOpenWeb: (url, title) =>
                widget.store.openMoodleWeb(urlString: url, title: title),
            onOpenFile: _openResourcePreview,
          ),
          const SizedBox(height: BbcSpacing.sm),
        ],
      ],
    );
  }

  Widget _buildAssignmentsTab(CoursesViewModel vm, L10n l10n, BbcColors c) {
    final items = vm.assignmentsFor(widget.course.id);
    if (items.isEmpty) {
      return EmptyStateView(
        icon: Icons.checklist_rounded,
        title: l10n.noAssignments,
        message: l10n.noAssignmentsMessage,
      );
    }

    final fmt = DateFormat(
      'd.M.yyyy, H:mm',
      widget.store.preferences.language.localeTag,
    );
    final now = DateTime.now().toUtc();

    return BbcCard(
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          items[i].name,
                          style: BbcTypography.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                      ),
                      if (items[i].dueDate != null) ...[
                        const SizedBox(width: BbcSpacing.xs),
                        Text(
                          fmt.format(ZurichTime.toZurich(items[i].dueDate!)),
                          style: BbcTypography.tabular(
                            BbcTypography.captionBold.copyWith(
                              color: items[i].dueDate!.isBefore(now)
                                  ? c.inkTertiary
                                  : c.warning,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (items[i].cleanIntro.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      items[i].cleanIntro,
                      style: BbcTypography.caption.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ],
                  if (items[i].webURL != null) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () {
                        widget.store.openMoodleWeb(
                          urlString: items[i].webURL!,
                          title: items[i].name,
                        );
                      },
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        l10n.openAssignmentMoodle,
                        style: BbcTypography.captionBold.copyWith(
                          color: c.brandBlue,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (i < items.length - 1) const HairlineDivider(),
          ],
        ],
      ),
    );
  }

  Widget _buildAnnouncementsTab(CoursesViewModel vm, L10n l10n, BbcColors c) {
    final items = vm.announcementsFor(widget.course.id);
    if (items.isEmpty) {
      return EmptyStateView(
        icon: Icons.campaign_outlined,
        title: l10n.noAnnouncements,
        message: l10n.noAnnouncementsMessage,
      );
    }

    final fmt = DateFormat(
      'd.M.yyyy, H:mm',
      widget.store.preferences.language.localeTag,
    );

    return BbcCard(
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
                  Text(
                    items[i].subject,
                    style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                  ),
                  const SizedBox(height: 2),
                  Builder(
                    builder: (_) {
                      final metaParts = [
                        items[i].authorName,
                        if (items[i].createdAt != null)
                          fmt.format(ZurichTime.toZurich(items[i].createdAt!)),
                      ].whereType<String>().where((s) => s.isNotEmpty).toList();
                      if (metaParts.isEmpty) return const SizedBox.shrink();
                      return Text(
                        metaParts.join(' · '),
                        style: BbcTypography.caption.copyWith(
                          color: c.inkTertiary,
                        ),
                      );
                    },
                  ),
                  if (items[i].cleanMessage.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      items[i].cleanMessage,
                      style: BbcTypography.body.copyWith(color: c.inkSecondary),
                    ),
                  ],
                ],
              ),
            ),
            if (i < items.length - 1) const HairlineDivider(),
          ],
        ],
      ),
    );
  }
}

class _OverviewRow extends StatelessWidget {
  const _OverviewRow({required this.label, required this.value});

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
            style: BbcTypography.body.copyWith(color: c.inkSecondary),
          ),
        ),
        const SizedBox(width: BbcSpacing.sm),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
          ),
        ),
      ],
    );
  }
}

class _MaterialSectionCard extends StatelessWidget {
  const _MaterialSectionCard({
    required this.section,
    required this.isExpanded,
    required this.l10n,
    required this.onToggle,
    required this.onOpenWeb,
    required this.onOpenFile,
  });

  final MoodleCourseSection section;
  final bool isExpanded;
  final L10n l10n;
  final ValueChanged<bool> onToggle;
  final void Function(String url, String title) onOpenWeb;
  final ValueChanged<MoodleModuleContent> onOpenFile;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => onToggle(!isExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      section.name,
                      style: BbcTypography.cardTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: ShapeDecoration(
                      color: c.surfaceSubtle,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      '${section.modules.length}',
                      style: BbcTypography.tabular(
                        BbcTypography.captionBold.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HairlineDivider(),
                if (section.cleanSummary.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      BbcSpacing.md,
                      BbcSpacing.sm,
                      BbcSpacing.md,
                      0,
                    ),
                    child: Text(
                      section.cleanSummary,
                      style: BbcTypography.caption.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ),
                for (var i = 0; i < section.modules.length; i++) ...[
                  _ModuleRow(
                    module: section.modules[i],
                    l10n: l10n,
                    onOpenWeb: onOpenWeb,
                    onOpenFile: onOpenFile,
                  ),
                  if (i < section.modules.length - 1) const HairlineDivider(),
                ],
              ],
            ),
            crossFadeState: isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }
}

class _ModuleRow extends StatelessWidget {
  const _ModuleRow({
    required this.module,
    required this.l10n,
    required this.onOpenWeb,
    required this.onOpenFile,
  });

  final MoodleCourseModule module;
  final L10n l10n;
  final void Function(String url, String title) onOpenWeb;
  final ValueChanged<MoodleModuleContent> onOpenFile;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final downloadableContents =
        module.contents.where((item) => item.fileURL != null).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  _iconForModName(module.modName),
                  size: 18,
                  color: c.brandPrimary,
                ),
              ),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      module.name,
                      style: BbcTypography.cardTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    if ((module.modPlural ?? '').isNotEmpty)
                      Text(
                        module.modPlural!,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                    if (module.cleanDescription.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        module.cleanDescription,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (module.url != null && module.contents.isEmpty) ...[
                const SizedBox(width: BbcSpacing.xs),
                TextButton(
                  onPressed: () => onOpenWeb(module.url!, module.name),
                  child: Text(
                    l10n.open,
                    style: BbcTypography.captionBold.copyWith(
                      color: c.brandBlue,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (downloadableContents.isNotEmpty) ...[
            const SizedBox(height: BbcSpacing.xs),
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: Column(
                children: [
                  for (var i = 0; i < downloadableContents.length; i++) ...[
                    InkWell(
                      onTap: () => onOpenFile(downloadableContents[i]),
                      borderRadius: BorderRadius.circular(BbcRadius.control),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceSubtle,
                          borderRadius:
                              BorderRadius.circular(BbcRadius.control),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.insert_drive_file_outlined,
                              size: 16,
                              color: c.brandBlue,
                            ),
                            const SizedBox(width: BbcSpacing.xs),
                            Expanded(
                              child: Text(
                                downloadableContents[i].fileName ??
                                    l10n.downloadFile,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BbcTypography.captionBold.copyWith(
                                  color: c.inkPrimary,
                                ),
                              ),
                            ),
                            if (downloadableContents[i].formattedFileSize !=
                                null) ...[
                              const SizedBox(width: BbcSpacing.xs),
                              Text(
                                downloadableContents[i].formattedFileSize!,
                                style: BbcTypography.tabular(
                                  BbcTypography.caption.copyWith(
                                    color: c.inkTertiary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (i < downloadableContents.length - 1)
                      const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconForModName(String modName) {
    switch (modName) {
      case 'resource':
        return Icons.description_outlined;
      case 'folder':
        return Icons.folder_outlined;
      case 'url':
        return Icons.link_rounded;
      case 'assign':
        return Icons.assignment_outlined;
      case 'quiz':
        return Icons.check_circle_outline_rounded;
      case 'forum':
        return Icons.forum_outlined;
      case 'page':
      case 'book':
        return Icons.menu_book_outlined;
      default:
        return Icons.attach_file_rounded;
    }
  }
}
