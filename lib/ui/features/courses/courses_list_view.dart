import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'course_detail_view.dart';
import 'courses_view_model.dart';

/// Searchable Moodle courses list with clean empty and connect states.
class CoursesListView extends StatefulWidget {
  const CoursesListView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<CoursesListView> createState() => _CoursesListViewState();
}

class _CoursesListViewState extends State<CoursesListView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MoodleCourse> _filterCourses(List<MoodleCourse> all) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return all;
    return all.where((course) {
      return course.fullName.toLowerCase().contains(query) ||
          course.shortName.toLowerCase().contains(query) ||
          (course.categoryName ?? '').toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final vm = CoursesViewModel(widget.store);
        final allCourses = vm.courses;
        final filtered = _filterCourses(allCourses);

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            title: Text(l10n.navCourses),
            actions: [
              IconButton(
                onPressed: () => widget.store.openSettings(),
                tooltip: l10n.navSettings,
                icon: Icon(Icons.settings_outlined, color: c.brandPrimary),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => widget.store.refreshMoodle(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                if (!widget.store.moodleConnection.isConnected &&
                    allCourses.isEmpty)
                  EmptyStateView(
                    icon: Icons.menu_book_outlined,
                    title: 'Moodle ${l10n.notConnected}',
                    message: l10n.moodleNotConnected,
                    actionTitle: l10n.connectService('Moodle'),
                    onAction: widget.store.beginMoodleSSOSignIn,
                  )
                else ...[
                  if (widget.store.moodleSync.freshness.isCached) ...[
                    StatusBanner(
                      severity: StatusSeverity.info,
                      message: l10n.cachedAt(
                        widget.store.moodleSync.lastSyncedAt != null
                            ? DateFormat(
                                'd.M, H:mm',
                                widget.store.preferences.language.localeTag,
                              ).format(
                                ZurichTime.toZurich(
                                  widget.store.moodleSync.lastSyncedAt!,
                                ),
                              )
                            : '',
                      ),
                    ),
                    const SizedBox(height: BbcSpacing.md),
                  ],
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: l10n.searchCoursesPrompt,
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: c.inkSecondary,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: Icon(
                                Icons.close_rounded,
                                color: c.inkTertiary,
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: BbcSpacing.md),
                  if (filtered.isEmpty)
                    EmptyStateView(
                      icon: Icons.search_rounded,
                      title: l10n.noMatchingCourses,
                      message: allCourses.isEmpty
                          ? l10n.noData
                          : '"${_searchQuery.trim()}"',
                    )
                  else
                    BbcCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < filtered.length; i++) ...[
                            _CourseRow(
                              course: filtered[i],
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CourseDetailView(
                                      store: widget.store,
                                      course: filtered[i],
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (i < filtered.length - 1)
                              const HairlineDivider(),
                          ],
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: BbcSpacing.xl),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({
    required this.course,
    required this.onTap,
  });

  final MoodleCourse course;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final gradient = BBCBrandGradient.forCourseId(course.id);
    final accent = gradient.solidAccent(c);
    final rawCode = course.shortName.isEmpty ? course.fullName : course.shortName;
    final codeLabel = (rawCode.length > 4 ? rawCode.substring(0, 4) : rawCode)
        .toUpperCase();
    final progress = course.progress;
    final hasProgress = progress != null && progress.isFinite;
    final clampedPct =
        hasProgress ? progress.clamp(0.0, 100.0) : 0.0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: gradient.linearGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                codeLabel,
                style: BbcTypography.micro.copyWith(color: Colors.white),
              ),
            ),
            const SizedBox(width: BbcSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (course.shortName.isNotEmpty)
                        Flexible(
                          child: Text(
                            course.shortName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BbcTypography.captionBold.copyWith(
                              color: accent,
                            ),
                          ),
                        ),
                      if (course.isFavourite == true) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: c.warning,
                        ),
                      ],
                    ],
                  ),
                  Text(
                    course.fullName,
                    style: BbcTypography.cardTitle.copyWith(
                      color: c.inkPrimary,
                    ),
                  ),
                  if ((course.categoryName ?? '').isNotEmpty || hasProgress) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if ((course.categoryName ?? '').isNotEmpty)
                          Flexible(
                            child: Text(
                              course.categoryName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BbcTypography.caption.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ),
                        if (hasProgress) ...[
                          if ((course.categoryName ?? '').isNotEmpty)
                            const SizedBox(width: BbcSpacing.xs),
                          SizedBox(
                            width: 68,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: clampedPct / 100.0,
                                minHeight: 4,
                                backgroundColor: c.hairline,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: BbcSpacing.xs),
            if (hasProgress) ...[
              Text(
                '${clampedPct.round()}%',
                style: BbcTypography.tabular(
                  BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: c.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
