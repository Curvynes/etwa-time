import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'extranet_webview_grade_sync_page.dart';

/// Modal sheet reviewing TAM grades ready for Extranet WebView transfer (at user's own risk)
/// vs. uncertain grades that can be fixed in-app and promoted directly into the WebView queue.
class TamExtranetSyncSheet extends StatefulWidget {
  const TamExtranetSyncSheet({
    super.key,
    required this.store,
  });

  final AppStore store;

  static Future<void> show(
    BuildContext context, {
    required AppStore store,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TamExtranetSyncSheet(store: store),
    );
  }

  @override
  State<TamExtranetSyncSheet> createState() => _TamExtranetSyncSheetState();
}

class _TamExtranetSyncSheetState extends State<TamExtranetSyncSheet> {
  final Set<String> _selectedIds = <String>{};
  final Set<String> _deselectedIds = <String>{};
  final Map<String, TamGradeManualOverride> _manualOverrides =
      <String, TamGradeManualOverride>{};
  bool _acceptedRisk = false;
  bool _isCheckingExtranet = false;
  bool _isSubmitting = false;
  List<TamGradeSubmitResult> _results = const [];

  @override
  void initState() {
    super.initState();
    final plan = widget.store.analyzeTamToExtranetGrades(
      manualOverrides: _manualOverrides,
    );
    for (final c in plan.ready) {
      _selectedIds.add(c.tamGrade.id);
    }
    if (widget.store.extranetConnection.isConnected) {
      unawaited(_recheckExtranet());
    }
  }

  Future<void> _recheckExtranet() async {
    if (_isCheckingExtranet || _isSubmitting) return;
    setState(() => _isCheckingExtranet = true);
    await widget.store.refreshExtranetGradesForSync();
    if (!mounted) return;
    final freshPlan = widget.store.analyzeTamToExtranetGrades(
      manualOverrides: _manualOverrides,
    );
    final freshReadyIds = freshPlan.ready.map((c) => c.tamGrade.id).toSet();
    setState(() {
      _isCheckingExtranet = false;
      _selectedIds.removeWhere((id) => !freshReadyIds.contains(id));
      for (final id in freshReadyIds) {
        if (!_deselectedIds.contains(id)) {
          _selectedIds.add(id);
        }
      }
    });
  }

  Future<void> _submitSelected(TamToExtranetPlan plan) async {
    final chosen = plan.ready
        .where((c) => _selectedIds.contains(c.tamGrade.id))
        .toList();
    if (chosen.isEmpty ||
        !_acceptedRisk ||
        _isSubmitting ||
        _isCheckingExtranet) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _results = const [];
    });

    final filtered = await widget.store.filterNewTamCandidatesForWebSync(
      chosen,
      manualOverrides: _manualOverrides,
    );
    if (!mounted) return;

    final skippedResults = filtered.skippedExisting
        .map(
          (c) => TamGradeSubmitResult(
            candidate: c,
            success: false,
            alreadyExists: true,
          ),
        )
        .toList();

    if (filtered.toSubmit.isEmpty) {
      final updatedPlan = widget.store.analyzeTamToExtranetGrades(
        manualOverrides: _manualOverrides,
      );
      final updatedReadyIds =
          updatedPlan.ready.map((c) => c.tamGrade.id).toSet();
      setState(() {
        _isSubmitting = false;
        _results = skippedResults;
        _selectedIds.removeWhere((id) => !updatedReadyIds.contains(id));
      });
      return;
    }

    setState(() {
      _isSubmitting = false;
      _results = skippedResults;
    });

    final summary = await ExtranetWebViewGradeSyncPage.show(
      context,
      store: widget.store,
      candidates: filtered.toSubmit,
    );
    if (!mounted) return;

    if (summary != null) {
      await widget.store.refreshExtranetGradesForSync();
      if (!mounted) return;
      final completedResults = filtered.toSubmit
          .where((c) => summary.completedIds.contains(c.tamGrade.id))
          .map((c) => TamGradeSubmitResult(candidate: c, success: true))
          .toList();
      final updatedPlan = widget.store.analyzeTamToExtranetGrades(
        manualOverrides: _manualOverrides,
      );
      final updatedReadyIds =
          updatedPlan.ready.map((c) => c.tamGrade.id).toSet();
      setState(() {
        _results = [...skippedResults, ...completedResults];
        _selectedIds.removeWhere((id) => !updatedReadyIds.contains(id));
        for (final id in summary.completedIds) {
          _selectedIds.remove(id);
        }
        for (final item in skippedResults) {
          _selectedIds.remove(item.candidate.tamGrade.id);
        }
      });
    }
  }

  Future<void> _showFixCandidateDialog(
    TamSyncCandidate candidate,
    List<ExtranetModuleTarget> availableTargets,
  ) async {
    final override = await showDialog<TamGradeManualOverride>(
      context: context,
      builder: (_) => _FixCandidateDialog(
        language: widget.store.preferences.language,
        candidate: candidate,
        availableTargets: availableTargets,
        existingOverride: _manualOverrides[candidate.tamGrade.id],
      ),
    );
    if (override == null || !mounted) return;

    final weightStr = (override.weightDisplay ?? '').trim();
    if (weightStr.isNotEmpty && GradeWeight.parse(weightStr) != null) {
      widget.store.updatePreferences((prefs) {
        prefs.customWeightsByGradeID[candidate.tamGrade.id] = weightStr;
      });
    }

    setState(() {
      _manualOverrides[candidate.tamGrade.id] = override;
      _deselectedIds.remove(candidate.tamGrade.id);
      final updatedPlan = widget.store.analyzeTamToExtranetGrades(
        manualOverrides: _manualOverrides,
      );
      final nowReady = updatedPlan.ready
          .any((c) => c.tamGrade.id == candidate.tamGrade.id);
      if (nowReady) {
        _selectedIds.add(candidate.tamGrade.id);
      }
    });
  }

  String _uncertaintyLabel(TamSyncUncertainty u, bool isDe) {
    switch (u) {
      case TamSyncUncertainty.unclearCategory:
        return isDe ? 'Kategorie / Modul unklar' : 'Category / module unclear';
      case TamSyncUncertainty.missingWeight:
        return isDe ? 'Gewichtung fehlt' : 'Missing weight';
      case TamSyncUncertainty.invalidGrade:
        return isDe ? 'Notenwert unklar' : 'Invalid grade value';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final plan = widget.store.analyzeTamToExtranetGrades(
      manualOverrides: _manualOverrides,
    );
    final selectedReadyCount = plan.ready
        .where((item) => _selectedIds.contains(item.tamGrade.id))
        .length;
    final submittedSuccessCount = _results.where((r) => r.success).length;
    final skippedExistingCount = _results.where((r) => r.alreadyExists).length;
    final failedResults =
        _results.where((r) => !r.success && !r.alreadyExists).toList();

    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(BbcRadius.container),
        ),
        side: BorderSide(color: c.hairline, width: BbcBorder.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            BbcSpacing.md,
            BbcSpacing.sm,
            BbcSpacing.md,
            BbcSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: BbcSpacing.sm),
                  decoration: BoxDecoration(
                    color: c.hairline,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tamExtranetSyncTitle,
                          style: BbcTypography.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        Text(
                          isDe
                              ? '${plan.alreadySyncedCount} bereits synchron'
                              : '${plan.alreadySyncedCount} already synced',
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.tamExtranetRecheckTooltip,
                    onPressed: _isCheckingExtranet || _isSubmitting
                        ? null
                        : () => unawaited(_recheckExtranet()),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                  const SizedBox(width: BbcSpacing.xs),
                  FilledButton(
                    style: BbcButtonStyles.compactPrimary(context),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.done),
                  ),
                ],
              ),
              if (_isCheckingExtranet) ...[
                const SizedBox(height: BbcSpacing.xs),
                const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: 4),
                Text(
                  l10n.tamExtranetChecking,
                  style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                ),
              ],
              const SizedBox(height: BbcSpacing.sm),
              StatusBanner(
                severity: StatusSeverity.warning,
                message: l10n.tamExtranetRiskWarning,
              ),
              if (submittedSuccessCount > 0) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.info,
                  message: isDe
                      ? '$submittedSuccessCount Noten ins Extranet eingetragen.'
                      : '$submittedSuccessCount grades submitted to Extranet.',
                ),
              ],
              if (skippedExistingCount > 0) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.info,
                  message: l10n.tamExtranetSkippedExisting(skippedExistingCount),
                ),
              ],
              if (failedResults.isNotEmpty) ...[
                const SizedBox(height: BbcSpacing.xs),
                StatusBanner(
                  severity: StatusSeverity.error,
                  message: isDe
                      ? '${failedResults.length} Einträge fehlgeschlagen: ${failedResults.first.errorMessage ?? ''}'
                      : '${failedResults.length} entries failed: ${failedResults.first.errorMessage ?? ''}',
                ),
              ],
              const SizedBox(height: BbcSpacing.md),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (plan.isEmpty)
                        BbcCard(
                          child: Text(
                            l10n.tamExtranetNothingPending,
                            style: BbcTypography.body.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                        ),
                      if (plan.ready.isNotEmpty) ...[
                        SectionHeader(
                          title:
                              '${l10n.tamExtranetReadySectionTitle} (${plan.ready.length})',
                        ),
                        const SizedBox(height: BbcSpacing.xs),
                        BbcCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < plan.ready.length; i++) ...[
                                CheckboxListTile(
                                  value: _selectedIds.contains(
                                    plan.ready[i].tamGrade.id,
                                  ),
                                  activeColor: c.brandPrimary,
                                  onChanged: _isSubmitting
                                      ? null
                                      : (v) {
                                          setState(() {
                                            final id = plan.ready[i].tamGrade.id;
                                            if (v == true) {
                                              _deselectedIds.remove(id);
                                              _selectedIds.add(id);
                                            } else {
                                              _deselectedIds.add(id);
                                              _selectedIds.remove(id);
                                            }
                                          });
                                        },
                                  title: Text(
                                    plan.ready[i].subjectName,
                                    style: BbcTypography.bodyMedium.copyWith(
                                      color: c.inkPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    [
                                      plan.ready[i].target?.moduleName ?? '',
                                      if ((plan.ready[i].target?.gradeBookName ??
                                              '')
                                          .isNotEmpty)
                                        plan.ready[i].target!.gradeBookName!,
                                      '${isDe ? 'Gewicht' : 'Weight'} ${GradeWeight.format(plan.ready[i].resolvedWeight!)}',
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                    style: BbcTypography.caption.copyWith(
                                      color: c.inkSecondary,
                                    ),
                                  ),
                                  secondary: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        plan.ready[i].tamGrade.grade
                                            .toStringAsFixed(2),
                                        style: BbcTypography.tabular(
                                          BbcTypography.cardTitle.copyWith(
                                            color: plan.ready[i].tamGrade.grade >=
                                                    4.0
                                                ? c.positive
                                                : c.critical,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: l10n.tamFixGradeButton,
                                        onPressed: _isSubmitting
                                            ? null
                                            : () => unawaited(
                                                  _showFixCandidateDialog(
                                                    plan.ready[i],
                                                    plan.availableTargets,
                                                  ),
                                                ),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: c.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (i < plan.ready.length - 1)
                                  const HairlineDivider(),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: BbcSpacing.sm),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _acceptedRisk,
                          activeColor: c.warning,
                          onChanged: _isSubmitting
                              ? null
                              : (v) =>
                                  setState(() => _acceptedRisk = v == true),
                          title: Text(
                            l10n.tamExtranetRiskCheckbox,
                            style: BbcTypography.captionBold.copyWith(
                              color: c.inkPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: BbcSpacing.xs),
                        FilledButton.icon(
                          onPressed: !_acceptedRisk ||
                                  selectedReadyCount == 0 ||
                                  _isSubmitting ||
                                  _isCheckingExtranet
                              ? null
                              : () => unawaited(_submitSelected(plan)),
                          style: BbcButtonStyles.primary(context),
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.auto_fix_high_rounded, size: 18),
                          label: Text(
                            l10n.tamWebSyncStartButton(selectedReadyCount),
                          ),
                        ),
                      ],
                      if (plan.needsManual.isNotEmpty) ...[
                        const SizedBox(height: BbcSpacing.lg),
                        SectionHeader(
                          title:
                              '${l10n.tamExtranetManualSectionTitle} (${plan.needsManual.length})',
                        ),
                        const SizedBox(height: BbcSpacing.xs),
                        BbcCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < plan.needsManual.length;
                                  i++) ...[
                                InkWell(
                                  onTap: () => unawaited(
                                    _showFixCandidateDialog(
                                      plan.needsManual[i],
                                      plan.availableTargets,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(BbcSpacing.md),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                plan.needsManual[i].subjectName,
                                                style: BbcTypography.bodyMedium
                                                    .copyWith(
                                                  color: c.inkPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                plan.needsManual[i].uncertainties
                                                    .map((u) =>
                                                        _uncertaintyLabel(
                                                          u,
                                                          isDe,
                                                        ))
                                                    .join(' · '),
                                                style: BbcTypography.caption
                                                    .copyWith(color: c.warning),
                                              ),
                                              if ((plan.needsManual[i].tamGrade
                                                          .comment ??
                                                      '')
                                                  .trim()
                                                  .isNotEmpty)
                                                Text(
                                                  plan.needsManual[i].tamGrade
                                                      .comment!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: BbcTypography.caption
                                                      .copyWith(
                                                    color: c.inkTertiary,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: BbcSpacing.sm),
                                        Text(
                                          plan.needsManual[i].tamGrade.grade
                                              .toStringAsFixed(2),
                                          style: BbcTypography.tabular(
                                            BbcTypography.cardTitle.copyWith(
                                              color: c.inkPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: BbcSpacing.xs),
                                        OutlinedButton(
                                          style: BbcButtonStyles.secondary(
                                            context,
                                          ).copyWith(
                                            minimumSize:
                                                const WidgetStatePropertyAll(
                                              Size(0, 34),
                                            ),
                                            padding:
                                                const WidgetStatePropertyAll(
                                              EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 6,
                                              ),
                                            ),
                                          ),
                                          onPressed: () => unawaited(
                                            _showFixCandidateDialog(
                                              plan.needsManual[i],
                                              plan.availableTargets,
                                            ),
                                          ),
                                          child: Text(l10n.tamFixGradeButton),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (i < plan.needsManual.length - 1)
                                  const HairlineDivider(),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: BbcSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.store.openExtranetGradeBookWeb();
                          },
                          style: BbcButtonStyles.secondary(context),
                          icon:
                              const Icon(Icons.open_in_new_rounded, size: 16),
                          label: Text(l10n.tamExtranetOpenManualButton),
                        ),
                      ],
                      if (plan.alreadySynced.isNotEmpty) ...[
                        const SizedBox(height: BbcSpacing.lg),
                        SectionHeader(
                          title:
                              '${l10n.tamExtranetAlreadyExistsSectionTitle} (${plan.alreadySynced.length})',
                        ),
                        const SizedBox(height: BbcSpacing.xs),
                        BbcCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < plan.alreadySynced.length;
                                  i++) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: BbcSpacing.md,
                                    vertical: BbcSpacing.sm,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 18,
                                        color: c.positive,
                                      ),
                                      const SizedBox(width: BbcSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              plan.alreadySynced[i].subjectName,
                                              style: BbcTypography.bodyMedium
                                                  .copyWith(
                                                color: c.inkPrimary,
                                              ),
                                            ),
                                            if ((plan.alreadySynced[i].tamGrade
                                                        .comment ??
                                                    '')
                                                .trim()
                                                .isNotEmpty)
                                              Text(
                                                plan.alreadySynced[i].tamGrade
                                                    .comment!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: BbcTypography.caption
                                                    .copyWith(
                                                  color: c.inkSecondary,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: BbcSpacing.sm),
                                      Text(
                                        plan.alreadySynced[i].tamGrade.grade
                                            .toStringAsFixed(2),
                                        style: BbcTypography.tabular(
                                          BbcTypography.bodyMedium.copyWith(
                                            color: c.inkSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (i < plan.alreadySynced.length - 1)
                                  const HairlineDivider(),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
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

class _FixCandidateDialog extends StatefulWidget {
  const _FixCandidateDialog({
    required this.language,
    required this.candidate,
    required this.availableTargets,
    this.existingOverride,
  });

  final AppLanguage language;
  final TamSyncCandidate candidate;
  final List<ExtranetModuleTarget> availableTargets;
  final TamGradeManualOverride? existingOverride;

  @override
  State<_FixCandidateDialog> createState() => _FixCandidateDialogState();
}

class _FixCandidateDialogState extends State<_FixCandidateDialog> {
  static const String _customKey = '__custom__';
  static const List<String> _weightPresets = [
    '1',
    '0.5',
    '0.25',
    '1/3',
    '1/20',
    '2',
  ];

  late String _selectedTargetKey;
  late final TextEditingController _customModuleController;
  late final TextEditingController _weightController;
  late final TextEditingController _gradeController;
  late final TextEditingController _commentController;

  String _keyForTarget(ExtranetModuleTarget t) =>
      '${t.moduleId}|${t.gradeBookId ?? ''}';

  @override
  void initState() {
    super.initState();
    final initialTarget =
        widget.existingOverride?.target ?? widget.candidate.target;
    final matchedExisting = initialTarget != null &&
        widget.availableTargets.any(
          (t) => _keyForTarget(t) == _keyForTarget(initialTarget),
        );

    _selectedTargetKey = matchedExisting
        ? _keyForTarget(initialTarget)
        : (widget.availableTargets.isNotEmpty ? _customKey : _customKey);

    _customModuleController = TextEditingController(
      text: widget.existingOverride?.customModuleName ??
          (matchedExisting ? '' : widget.candidate.subjectName),
    );
    final initialWeight = widget.existingOverride?.weightDisplay ??
        (widget.candidate.resolvedWeight != null
            ? GradeWeight.format(widget.candidate.resolvedWeight!)
            : (widget.candidate.tamGrade.weightDisplay ?? ''));
    _weightController = TextEditingController(text: initialWeight);
    final initialGrade =
        widget.existingOverride?.grade ?? widget.candidate.tamGrade.grade;
    _gradeController = TextEditingController(
      text: initialGrade.isFinite ? initialGrade.toStringAsFixed(2) : '',
    );
    _commentController = TextEditingController(
      text: widget.existingOverride?.comment ??
          (widget.candidate.tamGrade.comment ?? ''),
    );
  }

  @override
  void dispose() {
    _customModuleController.dispose();
    _weightController.dispose();
    _gradeController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  ExtranetModuleTarget? get _resolvedTarget {
    if (_selectedTargetKey == _customKey) return null;
    for (final t in widget.availableTargets) {
      if (_keyForTarget(t) == _selectedTargetKey) return t;
    }
    return null;
  }

  bool get _canApply {
    final parsedGrade =
        double.tryParse(_gradeController.text.trim().replaceAll(',', '.'));
    final parsedWeight = GradeWeight.parse(_weightController.text.trim());
    final hasModule = _resolvedTarget != null ||
        _customModuleController.text.trim().isNotEmpty;
    return hasModule &&
        parsedGrade != null &&
        parsedGrade >= 1.0 &&
        parsedGrade <= 6.0 &&
        parsedWeight != null &&
        parsedWeight > 0;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.language);

    return AlertDialog(
      backgroundColor: c.surface,
      title: Text(
        l10n.tamFixGradeSheetTitle,
        style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.availableTargets.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedTargetKey,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.tamFixModuleLabel),
                items: [
                  for (final t in widget.availableTargets)
                    DropdownMenuItem<String>(
                      value: _keyForTarget(t),
                      child: Text(
                        (t.gradeBookName ?? '').isNotEmpty
                            ? '${t.moduleName} (${t.gradeBookName})'
                            : t.moduleName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  DropdownMenuItem<String>(
                    value: _customKey,
                    child: Text(l10n.tamFixCustomModuleOption),
                  ),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _selectedTargetKey = v);
                },
              ),
              const SizedBox(height: BbcSpacing.sm),
            ],
            if (_selectedTargetKey == _customKey) ...[
              TextField(
                controller: _customModuleController,
                onChanged: (_) => setState(() {}),
                decoration:
                    InputDecoration(labelText: l10n.tamFixCustomModuleLabel),
              ),
              const SizedBox(height: BbcSpacing.sm),
            ],
            TextField(
              controller: _gradeController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration:
                  InputDecoration(labelText: l10n.tamFixGradeValueLabel),
            ),
            const SizedBox(height: BbcSpacing.sm),
            TextField(
              controller: _weightController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l10n.weightLabel,
                helperText: l10n.weightExamples,
              ),
            ),
            const SizedBox(height: BbcSpacing.xs),
            Wrap(
              spacing: 6,
              runSpacing: 4,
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
            TextField(
              controller: _commentController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.tamFixCommentLabel),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: BbcButtonStyles.compactPrimary(context),
          onPressed: _canApply
              ? () {
                  final rawWeight = _weightController.text.trim();
                  final parsedWeight = GradeWeight.parse(rawWeight);
                  final parsedGrade = double.tryParse(
                    _gradeController.text.trim().replaceAll(',', '.'),
                  );
                  Navigator.of(context).pop(
                    TamGradeManualOverride(
                      target: _resolvedTarget,
                      customModuleName: _selectedTargetKey == _customKey
                          ? _customModuleController.text.trim()
                          : null,
                      weight: parsedWeight,
                      weightDisplay: rawWeight,
                      grade: parsedGrade,
                      comment: _commentController.text.trim(),
                    ),
                  );
                }
              : null,
          child: Text(l10n.tamFixApplyButton),
        ),
      ],
    );
  }
}
