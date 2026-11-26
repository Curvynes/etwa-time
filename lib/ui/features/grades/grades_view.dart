import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'grade_calculator_view.dart';
import 'grades_view_model.dart';

/// Grades screen supporting Berufsschule, Bbc, and BMS tabs, BMS promotion check,
/// M162 remainder weights, custom weight overrides, manual grade entry, and grade calculator.
class GradesView extends StatefulWidget {
  const GradesView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<GradesView> createState() => _GradesViewState();
}

class _GradesViewState extends State<GradesView> {
  GradesSectionTab _sectionTab = GradesSectionTab.berufsschule;
  final _searchController = TextEditingController();
  final Set<String> _expandedSubjects = <String>{};
  bool _isMoodleSectionExpanded = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  AppStore get _store => widget.store;

  GradesSectionTab get _activeTab {
    if (!_store.preferences.showBMSTab && _sectionTab == GradesSectionTab.bms) {
      return GradesSectionTab.berufsschule;
    }
    return _sectionTab;
  }

  String _expansionKey(GradesSectionTab tab, String subject) =>
      '${tab.id}::$subject';

  void _openCalculatorSheet(GradesViewModel vm, L10n l10n) {
    final c = context.bbcColors;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: c.canvas,
      builder: (sheetContext) {
        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            leading: const SizedBox(width: 72),
            title: Text(l10n.openCalculatorLabel),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: Text(l10n.done),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(BbcSpacing.md),
            children: [
              GradeCalculatorView(
                store: _store,
                availableSubjects: vm.distinctSubjectNames,
                allGrades: vm.combinedGrades,
              ),
            ],
          ),
        );
      },
    );
  }

  void _openManualGradeSheet(SchoolGradeCategory initialSchool) {
    final distinctSubjects = GradesViewModel(_store).distinctSubjectNames;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (sheetContext) {
        return _AddManualGradeSheet(
          store: _store,
          initialSchool: initialSchool,
          distinctSubjects: distinctSubjects,
          onSaved: (targetSchool, cleanSubject) {
            final targetTab = switch (targetSchool) {
              SchoolGradeCategory.berufsschule => GradesSectionTab.berufsschule,
              SchoolGradeCategory.bbc => GradesSectionTab.bbc,
              SchoolGradeCategory.bms => _store.preferences.showBMSTab
                  ? GradesSectionTab.bms
                  : GradesSectionTab.berufsschule,
            };
            setState(() {
              _sectionTab = targetTab;
              _expandedSubjects.add(_expansionKey(targetTab, cleanSubject));
            });
          },
        );
      },
    );
  }

  void _openWeightEditorSheet(ExtranetGrade grade, GradesViewModel vm) {
    final initial = vm.effectiveWeightLabel(grade) ?? '';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (sheetContext) {
        return _WeightEditorSheet(
          store: _store,
          grade: grade,
          initialDraft: initial,
        );
      },
    );
  }

  void _openSubjectPicker(GradesSectionTab tab) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.bbcColors.canvas,
      builder: (sheetContext) {
        return AnimatedBuilder(
          animation: _store,
          builder: (context, _) {
            final vm = GradesViewModel(_store);
            final l10n = vm.l10n;
            final String title;
            final Set<String> activeSet;
            switch (tab) {
              case GradesSectionTab.berufsschule:
                title = l10n.berufsschuleSelectSubjects;
                activeSet = vm.activeBerufsschuleSubjectSet;
              case GradesSectionTab.bbc:
                title = l10n.bbcGradesSelectSubjects;
                activeSet = vm.activeBBCSubjectSet;
              case GradesSectionTab.bms:
                title = l10n.bmsSelectSubjects;
                activeSet = vm.activeBMSSubjectSet;
            }
            final subjects = vm.distinctSubjectNames;
            final c = context.bbcColors;

            return Scaffold(
              backgroundColor: c.canvas,
              appBar: AppBar(
                centerTitle: true,
                automaticallyImplyLeading: false,
                leading: const SizedBox(width: 72),
                title: Text(title),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: Text(l10n.done),
                  ),
                ],
              ),
              body: ListView.separated(
                itemCount: subjects.length,
                separatorBuilder: (_, __) => const HairlineDivider(),
                itemBuilder: (context, index) {
                  final subject = subjects[index];
                  final isSelected = activeSet.contains(subject);
                  return ListTile(
                    title: Text(
                      subject,
                      style: BbcTypography.body.copyWith(color: c.inkPrimary),
                    ),
                    trailing: isSelected
                        ? Icon(Icons.check_rounded, color: c.brandPrimary)
                        : null,
                    onTap: () => _toggleSubjectSelection(tab, subject, isSelected),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  void _toggleSubjectSelection(
    GradesSectionTab tab,
    String subject,
    bool isCurrentlySelected,
  ) {
    _store.updatePreferences((prefs) {
      final List<String> included;
      final List<String> excluded;
      switch (tab) {
        case GradesSectionTab.berufsschule:
          included = prefs.berufsschuleIncludedSubjects;
          excluded = prefs.berufsschuleExcludedSubjects;
        case GradesSectionTab.bbc:
          included = prefs.bbcIncludedSubjects;
          excluded = prefs.bbcExcludedSubjects;
        case GradesSectionTab.bms:
          included = prefs.bmsIncludedSubjects;
          excluded = prefs.bmsExcludedSubjects;
      }

      if (isCurrentlySelected) {
        included.removeWhere((s) => s == subject);
        if (!excluded.contains(subject)) {
          excluded.add(subject);
        }
      } else {
        excluded.removeWhere((s) => s == subject);
        if (!included.contains(subject)) {
          included.add(subject);
        }
      }
    });
  }

  bool get _hasTAMSessionOrData =>
      _store.preferences.tam.isConnected ||
      _store.preferences.tam.vocationalIsConnected ||
      _store.tamStundenplanEvents.isNotEmpty ||
      _store.tamImportedGrades.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _store,
      builder: (context, _) {
        final c = context.bbcColors;
        final vm = GradesViewModel(_store);
        final l10n = vm.l10n;
        final activeTab = _activeTab;
        final visibleTabs = vm.visibleTabs;

        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            title: Text(l10n.navGrades),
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
                icon: Icon(Icons.calculate_outlined, color: c.brandPrimary),
                tooltip: l10n.openCalculatorLabel,
                onPressed: () => _openCalculatorSheet(vm, l10n),
              ),
              IconButton(
                icon: Icon(Icons.settings_outlined, color: c.brandPrimary),
                tooltip: l10n.navSettings,
                onPressed: () => _store.openSettings(),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _store.refreshExtranet,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(BbcSpacing.md),
              children: [
                SegmentedButton<GradesSectionTab>(
                  showSelectedIcon: false,
                  segments: [
                    for (final tab in visibleTabs)
                      ButtonSegment<GradesSectionTab>(
                        value: tab,
                        label: Text(
                          tab.title(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  selected: {activeTab},
                  onSelectionChanged: (selected) {
                    setState(() {
                      _sectionTab = selected.first;
                    });
                  },
                ),
                const SizedBox(height: BbcSpacing.sm),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: c.inkTertiary,
                      size: 20,
                    ),
                    hintText: l10n.filterGradesPrompt,
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.clear_rounded,
                              size: 18,
                              color: c.inkTertiary,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: BbcSpacing.md),
                ..._buildSchoolTabContent(context, c, vm, l10n, activeTab),
                const SizedBox(height: BbcSpacing.lg),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _buildSchoolTabContent(
    BuildContext context,
    BbcColors c,
    GradesViewModel vm,
    L10n l10n,
    GradesSectionTab tab,
  ) {
    final unfilteredSubjects = vm.subjectItems(tab, searchQuery: '');
    final hasUnfilteredSubjects = unfilteredSubjects.isNotEmpty;
    final subjects = vm.subjectItems(tab, searchQuery: _searchController.text);
    final widgets = <Widget>[];

    if (_store.extranetSync.freshness.isCached) {
      widgets.add(
        StatusBanner(
          severity: StatusSeverity.info,
          message: l10n.cachedAt(
            _store.extranetSync.lastSyncedAt != null
                ? _formatDateTime(
                    ZurichTime.toZurich(_store.extranetSync.lastSyncedAt!),
                  )
                : '',
          ),
        ),
      );
      widgets.add(const SizedBox(height: BbcSpacing.md));
    }

    switch (tab) {
      case GradesSectionTab.berufsschule:
        if (hasUnfilteredSubjects) {
          widgets.add(
            _buildSchoolCategoryHeroCard(
              vm.berufsschuleSummary,
              l10n: l10n,
              gradient: BBCBrandGradient.innovationBlue,
              eyebrow: l10n.berufsschuleHeaderTitle.toUpperCase(),
              title: l10n.segBerufsschule,
              moduleDetail: 'ICT / ABU',
            ),
          );
          widgets.add(const SizedBox(height: BbcSpacing.md));
        }
      case GradesSectionTab.bbc:
        if (hasUnfilteredSubjects) {
          widgets.add(
            _buildSchoolCategoryHeroCard(
              vm.bbcSummary,
              l10n: l10n,
              gradient: BBCBrandGradient.mysticBlue,
              eyebrow: 'BBCAG · ÜK / BASISLEHRJAHR',
              title: l10n.segBbcGrades,
              moduleDetail: 'Bbc / ÜK',
            ),
          );
          widgets.add(const SizedBox(height: BbcSpacing.md));
        }
      case GradesSectionTab.bms:
        if (hasUnfilteredSubjects) {
          widgets.addAll(
            _buildBmsHeroAndCriteria(
              c,
              vm.bmsEvaluation,
              l10n,
            ),
          );
          widgets.add(const SizedBox(height: BbcSpacing.md));
        }
    }

    widgets.add(
      _buildSchoolControlsCard(
        c,
        vm,
        l10n,
        tab: tab,
        subjectCount: unfilteredSubjects.length,
      ),
    );
    widgets.add(const SizedBox(height: BbcSpacing.md));

    if (!hasUnfilteredSubjects) {
      widgets.addAll(_buildEmptySchoolState(context, vm, l10n, tab));
    } else if (subjects.isEmpty) {
      widgets.add(
        EmptyStateView(
          icon: Icons.search_rounded,
          title: l10n.segGrades,
          message: '"${_searchController.text}"',
        ),
      );
    } else {
      widgets.add(_buildExpandableSubjectsSection(c, vm, l10n, tab, subjects));
    }

    widgets.add(const SizedBox(height: BbcSpacing.md));

    switch (tab) {
      case GradesSectionTab.berufsschule:
      case GradesSectionTab.bms:
        widgets.add(_buildTamSettingsLinkRow(context, c, l10n));
      case GradesSectionTab.bbc:
        if (_store.extranetConnection.isConnected ||
            (_store.extranetSnapshot?.grades.isNotEmpty ?? false)) {
          widgets.add(
            OutlinedButton(
              style: BbcButtonStyles.secondary(context),
              onPressed: _store.openExtranetGradeBookWeb,
              child: Row(
                children: [
                  Expanded(child: Text(l10n.openFullGradebook)),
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

    if (vm.moodleCourseGrades.isNotEmpty) {
      widgets.add(const SizedBox(height: BbcSpacing.md));
      widgets.add(_buildMoodleGradesSection(c, vm, l10n));
    }

    return widgets;
  }

  Widget _buildSchoolCategoryHeroCard(
    SchoolTabSummary summary, {
    required L10n l10n,
    required BBCBrandGradient gradient,
    required String eyebrow,
    required String title,
    required String moduleDetail,
  }) {
    final overallText = summary.overallAverage != null
        ? summary.overallAverage!.toStringAsFixed(2)
        : '-';
    final overallTone = summary.overallAverage != null
        ? (summary.overallAverage! >= 4.0
            ? MetricTone.positive
            : MetricTone.critical)
        : MetricTone.neutral;

    return HeroSummaryCard(
      gradient: gradient,
      eyebrow: eyebrow,
      title: title,
      metrics: [
        MetricTileData(
          id: '$title-avg',
          label: l10n.averageLabel,
          value: overallText,
          detail: l10n.gradesCountLabel(summary.gradeCount),
          tone: overallTone,
        ),
        MetricTileData(
          id: '$title-modules',
          label: l10n.modulesLabel,
          value: '${summary.subjects.length}',
          detail: moduleDetail,
          tone: MetricTone.brand,
        ),
        MetricTileData(
          id: '$title-pass',
          label: '>= 4.0',
          value: '${summary.passingCount} / ${summary.subjects.countSafe}',
          detail: summary.failingCount == 0
              ? l10n.passedShort
              : '${summary.failingCount} < 4.0',
          tone: summary.failingCount == 0
              ? MetricTone.positive
              : MetricTone.critical,
        ),
      ],
    );
  }

  List<Widget> _buildBmsHeroAndCriteria(
    BbcColors c,
    BMSPromotionResult result,
    L10n l10n,
  ) {
    return [
      HeroSummaryCard(
        gradient: result.isPassed
            ? BBCBrandGradient.victoryGreen
            : BBCBrandGradient.inspirationalPurple,
        eyebrow: l10n.bmsHeaderTitle.toUpperCase(),
        title: result.isPassed ? l10n.bmsPassedTitle : l10n.bmsFailedTitle,
        subtitle:
            result.isPassed ? l10n.bmsPassedSubtitle : l10n.bmsFailedSubtitle,
        metrics: [
          MetricTileData(
            id: 'bms-avg',
            label: l10n.averageLabel,
            value: result.overallAverage.toStringAsFixed(2),
            detail: '>= 4.0',
            tone: result.meetsAverageCriterion
                ? MetricTone.positive
                : MetricTone.critical,
          ),
          MetricTileData(
            id: 'bms-below',
            label: '< 4.0',
            value: '${result.countBelowFour} / 2',
            detail: l10n.segGrades,
            tone: result.meetsCountCriterion
                ? MetricTone.positive
                : MetricTone.critical,
          ),
          MetricTileData(
            id: 'bms-deficit',
            label: 'Minus',
            value: '-${result.deficitSum.toStringAsFixed(1)}',
            detail: 'max -2.0',
            tone: result.meetsDeficitCriterion
                ? MetricTone.positive
                : MetricTone.critical,
          ),
        ],
      ),
      const SizedBox(height: BbcSpacing.sm),
      BbcCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            _buildCriterionRow(
              c,
              title: l10n.bmsCriterionAverage,
              detail: result.overallAverage.toStringAsFixed(2),
              passed: result.meetsAverageCriterion,
            ),
            const HairlineDivider(),
            _buildCriterionRow(
              c,
              title: l10n.bmsCriterionBelowFourCount,
              detail: '${result.countBelowFour} / 2',
              passed: result.meetsCountCriterion,
            ),
            const HairlineDivider(),
            _buildCriterionRow(
              c,
              title: l10n.bmsCriterionDeficit,
              detail: '-${result.deficitSum.toStringAsFixed(1)} / -2.0',
              passed: result.meetsDeficitCriterion,
            ),
          ],
        ),
      ),
    ];
  }

  Widget _buildCriterionRow(
    BbcColors c, {
    required String title,
    required String detail,
    required bool passed,
  }) {
    final statusColor = passed ? c.positive : c.critical;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(
            passed ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 18,
            color: statusColor,
          ),
          const SizedBox(width: BbcSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
            ),
          ),
          const SizedBox(width: BbcSpacing.xs),
          Text(
            detail,
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: statusColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSchoolControlsCard(
    BbcColors c,
    GradesViewModel vm,
    L10n l10n, {
    required GradesSectionTab tab,
    required int subjectCount,
  }) {
    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (vm.distinctSubjectNames.isNotEmpty) ...[
            ListTile(
              title: Text(
                _subjectPickerLabel(tab, l10n),
                style: BbcTypography.bodyMedium.copyWith(color: c.brandPrimary),
              ),
              trailing: Text(
                '$subjectCount / ${vm.distinctSubjectNames.length}',
                style: BbcTypography.tabular(
                  BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
              ),
              onTap: () => _openSubjectPicker(tab),
            ),
            const HairlineDivider(),
          ],
          ListTile(
            leading: Icon(
              Icons.add_circle_outline_rounded,
              color: c.brandPrimary,
              size: 20,
            ),
            title: Text(
              l10n.addManualGradeLabel,
              style: BbcTypography.bodyMedium.copyWith(color: c.brandPrimary),
            ),
            onTap: () => _openManualGradeSheet(tab.schoolCategory),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildEmptySchoolState(
    BuildContext context,
    GradesViewModel vm,
    L10n l10n,
    GradesSectionTab tab,
  ) {
    final IconData icon = switch (tab) {
      GradesSectionTab.berufsschule => Icons.laptop_mac_rounded,
      GradesSectionTab.bbc => Icons.build_outlined,
      GradesSectionTab.bms => Icons.verified_user_outlined,
    };
    final String title = switch (tab) {
      GradesSectionTab.berufsschule => l10n.berufsschuleHeaderTitle,
      GradesSectionTab.bbc => l10n.segBbcGrades,
      GradesSectionTab.bms => l10n.bmsHeaderTitle,
    };

    if (vm.combinedGrades.isEmpty) {
      if (tab == GradesSectionTab.bbc) {
        return [
          EmptyStateView(
            icon: icon,
            title: title,
            message: _store.extranetConnection.isConnected
                ? l10n.noGradesMessage
                : l10n.extranetNotConnectedGrades,
            actionTitle: l10n.addManualGradeLabel,
            onAction: () => _openManualGradeSheet(SchoolGradeCategory.bbc),
          ),
          if (!_store.extranetConnection.isConnected) ...[
            const SizedBox(height: BbcSpacing.sm),
            OutlinedButton(
              style: BbcButtonStyles.secondary(context),
              onPressed: _store.beginExtranetSignIn,
              child: Text('${l10n.connect} Extranet'),
            ),
          ],
        ];
      }

      final usesTam = tab == GradesSectionTab.bms
          ? vm.usesTamForBms
          : vm.usesTamForBerufsschule;
      if (usesTam) {
        return [
          EmptyStateView(
            icon: icon,
            title: title,
            message: _hasTAMSessionOrData
                ? l10n.tamApiInfoNote
                : l10n.tamLoginPrompt,
            actionTitle: _hasTAMSessionOrData
                ? l10n.addManualGradeLabel
                : l10n.configureTAMInSettingsLabel,
            onAction: () {
              if (_hasTAMSessionOrData) {
                _openManualGradeSheet(tab.schoolCategory);
              } else {
                _store.openSettings(tab: SettingsTab.connections);
              }
            },
          ),
        ];
      }

      return [
        EmptyStateView(
          icon: icon,
          title: title,
          message: _store.extranetConnection.isConnected
              ? l10n.noGradesMessage
              : l10n.extranetNotConnectedGrades,
          actionTitle: _store.extranetConnection.isConnected
              ? l10n.addManualGradeLabel
              : '${l10n.navSettings} · ${l10n.settingsTabConnections}',
          onAction: () {
            if (_store.extranetConnection.isConnected) {
              _openManualGradeSheet(tab.schoolCategory);
            } else {
              _store.openSettings(tab: SettingsTab.connections);
            }
          },
        ),
      ];
    }

    final message = tab == GradesSectionTab.bms
        ? l10n.bmsNoSubjectsMessage
        : l10n.berufsschuleNoSubjectsMessage;
    return [
      EmptyStateView(
        icon: Icons.checklist_rounded,
        title: title,
        message: message,
        actionTitle: _subjectPickerLabel(tab, l10n),
        onAction: () => _openSubjectPicker(tab),
      ),
    ];
  }

  Widget _buildExpandableSubjectsSection(
    BbcColors c,
    GradesViewModel vm,
    L10n l10n,
    GradesSectionTab tab,
    List<SubjectCardItem> subjects,
  ) {
    final headerTitle = switch (tab) {
      GradesSectionTab.berufsschule => l10n.berufsschuleSubjectsHeader,
      GradesSectionTab.bbc => l10n.segBbcGrades,
      GradesSectionTab.bms => l10n.bmsSubjectsHeader,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: headerTitle,
          trailing: TextButton.icon(
            onPressed: () => _openManualGradeSheet(tab.schoolCategory),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: Text(l10n.addManualGradeLabel),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        for (var i = 0; i < subjects.length; i++) ...[
          _buildSubjectCard(c, vm, l10n, tab, subjects[i]),
          if (i < subjects.length - 1) const SizedBox(height: BbcSpacing.sm),
        ],
      ],
    );
  }

  Widget _buildSubjectCard(
    BbcColors c,
    GradesViewModel vm,
    L10n l10n,
    GradesSectionTab tab,
    SubjectCardItem subject,
  ) {
    final key = _expansionKey(tab, subject.subjectName);
    final isExpanded = _expandedSubjects.contains(key);
    final accentColor = subject.isPassing ? c.positive : c.critical;
    final isDe = _store.preferences.language == AppLanguage.german;
    final countText =
        '${subject.grades.length} ${subject.grades.length == 1 ? (isDe ? 'Note' : 'grade') : (isDe ? 'Noten' : 'grades')}';

    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedSubjects.remove(key);
                } else {
                  _expandedSubjects.add(key);
                }
              });
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 74),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 3,
                      height: 38,
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.sm),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            subject.subjectName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BbcTypography.cardTitle
                                .copyWith(color: c.inkPrimary),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              children: [
                                Text(
                                  'Ø ${subject.exactAverage.toStringAsFixed(2)}',
                                  style: BbcTypography.tabular(
                                    BbcTypography.captionBold
                                        .copyWith(color: c.inkSecondary),
                                  ),
                                ),
                                Text(
                                  ' · ${l10n.roundedAverageShort} ${subject.roundedAverage.toStringAsFixed(1)}',
                                  style: BbcTypography.tabular(
                                    BbcTypography.caption
                                        .copyWith(color: c.inkTertiary),
                                  ),
                                ),
                                Text(
                                  ' · $countText',
                                  style: BbcTypography.tabular(
                                    BbcTypography.caption
                                        .copyWith(color: c.inkTertiary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    GradeBadge(value: subject.displayGrade),
                    const SizedBox(width: BbcSpacing.xs),
                    Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: c.inkTertiary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              color: c.surfaceSubtle.withValues(alpha: 0.45),
              child: Column(
                children: [
                  for (final grade in subject.grades) ...[
                    const HairlineDivider(),
                    _buildIndividualGradeRow(
                      c,
                      vm,
                      grade,
                      fallbackSubject: subject.subjectName,
                    ),
                  ],
                ],
              ),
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

  Widget _buildIndividualGradeRow(
    BbcColors c,
    GradesViewModel vm,
    ExtranetGrade grade, {
    required String fallbackSubject,
  }) {
    final isManual = grade.id.startsWith('manual-');
    final comment = grade.comment?.trim() ?? '';
    final titleText = comment.isNotEmpty ? comment : fallbackSubject;
    final weightText = vm.effectiveWeightLabel(grade) ?? '1';
    final isM162Remainder = !isManual &&
        !_store.preferences.customWeightsByGradeID.containsKey(grade.id) &&
        grade.weightDisplay == null &&
        grade.weight != null &&
        grade.weight! > 0 &&
        grade.weight! < 1.0 &&
        GradeAggregationHelper.extractModuleNumber(grade.moduleName ?? '') ==
            '162';

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.xs,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                titleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
              ),
            ),
            const SizedBox(width: BbcSpacing.xs),
            InkWell(
              onTap: () => _openWeightEditorSheet(grade, vm),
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
                  isM162Remainder ? 'x $weightText (M162)' : 'x $weightText',
                  style: BbcTypography.tabular(
                    BbcTypography.micro.copyWith(color: c.brandPrimary),
                  ),
                ),
              ),
            ),
            const SizedBox(width: BbcSpacing.xs),
            GradeBadge(value: grade.grade),
            if (isManual) ...[
              const SizedBox(width: BbcSpacing.xxs),
              IconButton(
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: c.critical,
                ),
                onPressed: () => _store.deleteManualGrade(grade.id),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTamSettingsLinkRow(
    BuildContext context,
    BbcColors c,
    L10n l10n,
  ) {
    return OutlinedButton(
      style: BbcButtonStyles.secondary(context),
      onPressed: () => _store.openSettings(tab: SettingsTab.connections),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.configureTAMInSettingsLabel,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                if (_hasTAMSessionOrData)
                  Text(
                    l10n.tamImportedSummary(
                      lessons: _store.tamStundenplanEvents.length,
                      grades: _store.tamImportedGrades.length,
                    ),
                    style: BbcTypography.tabular(
                      BbcTypography.caption.copyWith(color: c.inkSecondary),
                    ),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 18, color: c.inkTertiary),
        ],
      ),
    );
  }

  Widget _buildMoodleGradesSection(
    BbcColors c,
    GradesViewModel vm,
    L10n l10n,
  ) {
    final grades = vm.moodleCourseGrades;
    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _isMoodleSectionExpanded = !_isMoodleSectionExpanded;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.moodleCourseTotals,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.cardTitle
                          .copyWith(color: c.inkPrimary),
                    ),
                  ),
                  Text(
                    '${grades.length}',
                    style: BbcTypography.tabular(
                      BbcTypography.caption.copyWith(color: c.inkSecondary),
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  Icon(
                    _isMoodleSectionExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: c.inkTertiary,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_isMoodleSectionExpanded)
            for (final item in grades) ...[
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
                        (item.courseName ?? '').trim().isNotEmpty
                            ? item.courseName!.trim()
                            : 'Course ${item.courseID}',
                        style: BbcTypography.bodyMedium
                            .copyWith(color: c.inkPrimary),
                      ),
                    ),
                    Text(
                      item.grade ?? '',
                      style: BbcTypography.tabular(
                        BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }

  String _subjectPickerLabel(GradesSectionTab tab, L10n l10n) {
    switch (tab) {
      case GradesSectionTab.berufsschule:
        return l10n.berufsschuleSelectSubjects;
      case GradesSectionTab.bbc:
        return l10n.bbcGradesSelectSubjects;
      case GradesSectionTab.bms:
        return l10n.bmsSelectSubjects;
    }
  }

  static String _formatDateTime(DateTime date) =>
      DateFormat('d.M, H:mm').format(date);
}

extension _ListCountExt<T> on List<T> {
  int get countSafe => length;
}

class _AddManualGradeSheet extends StatefulWidget {
  const _AddManualGradeSheet({
    required this.store,
    required this.initialSchool,
    required this.distinctSubjects,
    required this.onSaved,
  });

  final AppStore store;
  final SchoolGradeCategory initialSchool;
  final List<String> distinctSubjects;
  final void Function(SchoolGradeCategory school, String subject) onSaved;

  @override
  State<_AddManualGradeSheet> createState() => _AddManualGradeSheetState();
}

class _AddManualGradeSheetState extends State<_AddManualGradeSheet> {
  static const List<String> _weightPresets = ['1', '0.5', '0.25', '1/20', '2'];

  late SchoolGradeCategory _school;
  final _subjectController = TextEditingController();
  final _titleController = TextEditingController();
  final _gradeController = TextEditingController();
  final _weightController = TextEditingController(text: '1');
  DateTime _date = DateTime.now();
  bool _didSave = false;

  @override
  void initState() {
    super.initState();
    _school = widget.initialSchool;
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _titleController.dispose();
    _gradeController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  double? get _parsedGrade {
    final normalized = _gradeController.text.trim().replaceAll(',', '.');
    final val = double.tryParse(normalized);
    if (val == null || !val.isFinite || val < 1.0 || val > 6.0) return null;
    return val;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = picked;
    });
  }

  void _save() {
    final gradeVal = _parsedGrade;
    final cleanSubject = _subjectController.text.trim();
    final cleanWeight = _weightController.text.trim();
    if (_didSave || gradeVal == null || cleanSubject.isEmpty) return;

    _didSave = true;
    final weightToSave = cleanWeight.isEmpty ? '1' : cleanWeight;
    widget.store.addManualGrade(
      school: _school,
      subject: cleanSubject,
      title: _titleController.text.trim(),
      grade: gradeVal,
      weightDisplay: weightToSave,
      date: _date.toUtc(),
    );
    widget.onSaved(_school, cleanSubject);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final cleanSubject = _subjectController.text.trim();
    final cleanWeight = _weightController.text.trim();
    final isValidWeight =
        cleanWeight.isEmpty || GradeWeight.parse(cleanWeight) != null;
    final canSave =
        cleanSubject.isNotEmpty && _parsedGrade != null && isValidWeight && !_didSave;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: const SizedBox(width: 96),
        title: Text(l10n.addManualGradeLabel),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(BbcSpacing.md),
        children: [
          SegmentedButton<SchoolGradeCategory>(
            showSelectedIcon: false,
            segments: [
              for (final cat in SchoolGradeCategory.values)
                ButtonSegment<SchoolGradeCategory>(
                  value: cat,
                  label: Text(
                    cat.displayLabel(widget.store.preferences.language),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            selected: {_school},
            onSelectionChanged: (selected) {
              setState(() => _school = selected.first);
            },
          ),
          const SizedBox(height: BbcSpacing.md),
          TextField(
            controller: _subjectController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.gradeSubjectPlaceholder),
          ),
          if (widget.distinctSubjects.isNotEmpty) ...[
            const SizedBox(height: BbcSpacing.xs),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final subject in widget.distinctSubjects.take(8))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(subject),
                        selected: _subjectController.text == subject,
                        onSelected: (_) {
                          setState(() => _subjectController.text = subject);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: BbcSpacing.sm),
          TextField(
            controller: _titleController,
            decoration: InputDecoration(labelText: l10n.gradeTitlePlaceholder),
          ),
          const SizedBox(height: BbcSpacing.sm),
          TextField(
            controller: _gradeController,
            onChanged: (_) => setState(() {}),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: BbcTypography.tabular(
              BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
            ),
            decoration: InputDecoration(labelText: l10n.gradeValuePlaceholder),
          ),
          const SizedBox(height: BbcSpacing.sm),
          TextField(
            controller: _weightController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.weightLabel),
          ),
          const SizedBox(height: BbcSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final preset in _weightPresets)
                ChoiceChip(
                  label: Text(preset),
                  selected: _weightController.text.trim() == preset,
                  onSelected: (_) {
                    setState(() => _weightController.text = preset);
                  },
                ),
            ],
          ),
          const SizedBox(height: BbcSpacing.sm),
          BbcCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.calendar_today_outlined, color: c.brandPrimary),
              title: Text(
                widget.store.preferences.language == AppLanguage.german
                    ? 'Datum'
                    : 'Date',
                style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
              ),
              trailing: Text(
                DateFormat('d.M.yyyy').format(_date),
                style: BbcTypography.tabular(
                  BbcTypography.bodyMedium.copyWith(color: c.brandPrimary),
                ),
              ),
              onTap: _pickDate,
            ),
          ),
          const SizedBox(height: BbcSpacing.lg),
          BbcGradientButton(
            label: l10n.saveWeight,
            onPressed: canSave ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _WeightEditorSheet extends StatefulWidget {
  const _WeightEditorSheet({
    required this.store,
    required this.grade,
    required this.initialDraft,
  });

  final AppStore store;
  final ExtranetGrade grade;
  final String initialDraft;

  @override
  State<_WeightEditorSheet> createState() => _WeightEditorSheetState();
}

class _WeightEditorSheetState extends State<_WeightEditorSheet> {
  static const List<String> _weightPresets = ['1', '0.5', '0.25', '1/20', '2'];
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialDraft);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final rawName = widget.grade.moduleName?.trim() ?? '';
    final subjectTitle =
        rawName.isNotEmpty ? rawName : 'Module ${widget.grade.moduleID}';

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: const SizedBox(width: 96),
        title: Text(l10n.editWeightTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(BbcSpacing.md),
        children: [
          Text(
            subjectTitle,
            style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.weightExamples,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
          const SizedBox(height: BbcSpacing.sm),
          TextField(
            controller: _controller,
            onChanged: (_) => setState(() {}),
            style: BbcTypography.tabular(
              BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
            ),
            decoration: InputDecoration(labelText: l10n.weightLabel),
          ),
          const SizedBox(height: BbcSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final preset in _weightPresets)
                ChoiceChip(
                  label: Text(preset),
                  selected: _controller.text.trim() == preset,
                  onSelected: (_) {
                    setState(() => _controller.text = preset);
                  },
                ),
            ],
          ),
          const SizedBox(height: BbcSpacing.lg),
          BbcGradientButton(
            label: l10n.saveWeight,
            onPressed: () {
              final cleaned = _controller.text.trim();
              widget.store.updatePreferences((prefs) {
                if (GradeWeight.parse(cleaned) != null) {
                  prefs.customWeightsByGradeID[widget.grade.id] = cleaned;
                } else {
                  prefs.customWeightsByGradeID.remove(widget.grade.id);
                }
              });
              Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: BbcSpacing.sm),
          OutlinedButton(
            style: BbcButtonStyles.secondary(context),
            onPressed: () {
              widget.store.updatePreferences((prefs) {
                prefs.customWeightsByGradeID.remove(widget.grade.id);
              });
              Navigator.of(context).pop();
            },
            child: Text(l10n.resetToDefaultWeight),
          ),
        ],
      ),
    );
  }
}
