import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'grades_view_model.dart';

/// Dedicated detail screen for a single subject/module showing complete untruncated grade titles.
class SubjectGradesDetailPage extends StatelessWidget {
  const SubjectGradesDetailPage({
    super.key,
    required this.store,
    required this.tab,
    required this.subjectName,
    required this.onEditWeight,
    required this.onAddGrade,
  });

  final AppStore store;
  final GradesSectionTab tab;
  final String subjectName;
  final void Function(ExtranetGrade grade, GradesViewModel vm) onEditWeight;
  final void Function(SchoolGradeCategory school, String initialSubject)
      onAddGrade;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final c = context.bbcColors;
        final vm = GradesViewModel(store);
        final l10n = vm.l10n;
        final isDe = store.preferences.language == AppLanguage.german;

        SubjectCardItem? subject;
        for (final item in vm.subjectItems(tab, searchQuery: '')) {
          if (item.subjectName == subjectName) {
            subject = item;
            break;
          }
        }

        final grades = subject?.grades ?? const <ExtranetGrade>[];
        final roundedText =
            subject != null ? subject.roundedAverage.toStringAsFixed(1) : '-';
        final exactText =
            subject != null ? subject.exactAverage.toStringAsFixed(2) : '-';
        final avgTone = subject != null
            ? (subject.isPassing ? MetricTone.positive : MetricTone.critical)
            : MetricTone.neutral;

        return BbcGlassBackdrop(
          child: Scaffold(
            appBar: AppBar(
              centerTitle: true,
              title: Text(
                subjectName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                IconButton(
                  icon: Icon(Icons.add_rounded, color: c.brandPrimary),
                  tooltip: l10n.addManualGradeLabel,
                  onPressed: () => onAddGrade(tab.schoolCategory, subjectName),
                ),
              ],
            ),
            body: grades.isEmpty
                ? ListView(
                    padding: const EdgeInsets.all(BbcSpacing.md),
                    children: [
                      EmptyStateView(
                        icon: Icons.school_outlined,
                        title: subjectName,
                        message: l10n.noGradesShort,
                        actionTitle: l10n.addManualGradeLabel,
                        onAction: () =>
                            onAddGrade(tab.schoolCategory, subjectName),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(BbcSpacing.md),
                    children: [
                      BbcCard(
                        padding: EdgeInsets.zero,
                        child: MetricStrip(
                          inCard: false,
                          items: [
                            MetricTileData(
                              id: 'subject-exact',
                              label: l10n.averageLabel,
                              value: exactText,
                              detail: isDe ? 'Exakt' : 'Exact',
                              tone: avgTone,
                            ),
                            MetricTileData(
                              id: 'subject-rounded',
                              label: l10n.roundedAverageShort,
                              value: roundedText,
                              detail: '0.5',
                              tone: avgTone,
                            ),
                            MetricTileData(
                              id: 'subject-count',
                              label: l10n.segGrades,
                              value: '${grades.length}',
                              detail: isDe ? 'Einträge' : 'Entries',
                              tone: MetricTone.neutral,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: BbcSpacing.md),
                      SectionHeader(title: l10n.segGrades),
                      const SizedBox(height: BbcSpacing.xs),
                      BbcCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (var i = 0; i < grades.length; i++) ...[
                              _buildGradeRow(context, c, vm, grades[i], isDe),
                              if (i < grades.length - 1) const HairlineDivider(),
                            ],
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

  Widget _buildGradeRow(
    BuildContext context,
    BbcColors c,
    GradesViewModel vm,
    ExtranetGrade grade,
    bool isDe,
  ) {
    final isManual = grade.id.startsWith('manual-');
    final comment = grade.comment?.trim() ?? '';
    final titleText = comment.isNotEmpty ? comment : subjectName;
    final weightText = vm.effectiveWeightLabel(grade) ?? '1';
    final isM162Remainder = !isManual &&
        !store.preferences.customWeightsByGradeID.containsKey(grade.id) &&
        grade.weightDisplay == null &&
        grade.weight != null &&
        grade.weight! > 0 &&
        grade.weight! < 1.0 &&
        GradeAggregationHelper.extractModuleNumber(grade.moduleName ?? '') ==
            '162';
    final dateText = grade.createdAt != null
        ? DateFormat(
            'd.M.yyyy',
            store.preferences.language.localeTag,
          ).format(ZurichTime.toZurich(grade.createdAt!))
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titleText,
                  softWrap: true,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: BbcSpacing.xs,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (dateText != null)
                      Text(
                        dateText,
                        style: BbcTypography.tabular(
                          BbcTypography.caption.copyWith(color: c.inkSecondary),
                        ),
                      ),
                    InkWell(
                      onTap: () => onEditWeight(grade, vm),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: ShapeDecoration(
                          color: c.brandPrimary.withValues(alpha: 0.10),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          isM162Remainder
                              ? 'x $weightText (M162)'
                              : 'x $weightText',
                          style: BbcTypography.tabular(
                            BbcTypography.micro.copyWith(color: c.brandPrimary),
                          ),
                        ),
                      ),
                    ),
                    if (isManual)
                      Text(
                        isDe ? 'Manuell' : 'Manual',
                        style: BbcTypography.micro.copyWith(
                          color: c.inkTertiary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: BbcSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GradeBadge(value: grade.grade),
                if (isManual) ...[
                  const SizedBox(width: BbcSpacing.xxs),
                  IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: c.critical,
                    ),
                    onPressed: () => store.deleteManualGrade(grade.id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
