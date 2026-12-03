import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';
import 'extranet_webview_grade_sync_page.dart';
import 'tam_grade_fix_dialog.dart';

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
  bool _acceptedRisk = false;
  bool _isCheckingExtranet = false;
  bool _isSubmitting = false;
  List<TamGradeSubmitResult> _results = const [];

  @override
  void initState() {
    super.initState();
    final plan = widget.store.analyzeTamToExtranetGrades();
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
    final freshPlan = widget.store.analyzeTamToExtranetGrades();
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
      final updatedPlan = widget.store.analyzeTamToExtranetGrades();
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
      availableTargets: plan.availableTargets,
    );
    if (!mounted) return;

    if (summary != null) {
      await widget.store.refreshExtranetGradesForSync();
      if (!mounted) return;
      final completedResults = filtered.toSubmit
          .where((c) => summary.completedIds.contains(c.tamGrade.id))
          .map((c) => TamGradeSubmitResult(candidate: c, success: true))
          .toList();
      final updatedPlan = widget.store.analyzeTamToExtranetGrades();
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
    final override = await TamGradeFixDialog.show(
      context,
      language: widget.store.preferences.language,
      candidate: candidate,
      availableTargets: availableTargets,
      existingOverride:
          widget.store.tamSyncManualOverrides[candidate.tamGrade.id],
    );
    if (override == null || !mounted) return;

    widget.store.setTamSyncManualOverride(candidate.tamGrade.id, override);
    setState(() {
      _deselectedIds.remove(candidate.tamGrade.id);
      final updatedPlan = widget.store.analyzeTamToExtranetGrades();
      final nowReady =
          updatedPlan.ready.any((c) => c.tamGrade.id == candidate.tamGrade.id);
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
    final plan = widget.store.analyzeTamToExtranetGrades();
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
