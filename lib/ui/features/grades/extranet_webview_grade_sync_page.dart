import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

class ExtranetWebSyncSummary {
  const ExtranetWebSyncSummary({
    required this.completedIds,
    required this.skippedIds,
  });

  final Set<String> completedIds;
  final Set<String> skippedIds;
}

/// Full-screen authenticated WebView automation workflow that logs into Extranet if needed,
/// navigates the student's GradeBook, fills grade forms via JavaScript DOM automation, and
/// walks sequentially through all queued TAM grades without requiring a write REST API.
class ExtranetWebViewGradeSyncPage extends StatefulWidget {
  const ExtranetWebViewGradeSyncPage({
    super.key,
    required this.store,
    required this.candidates,
  });

  final AppStore store;
  final List<TamSyncCandidate> candidates;

  static Future<ExtranetWebSyncSummary?> show(
    BuildContext context, {
    required AppStore store,
    required List<TamSyncCandidate> candidates,
  }) {
    return Navigator.of(context).push<ExtranetWebSyncSummary>(
      MaterialPageRoute<ExtranetWebSyncSummary>(
        fullscreenDialog: true,
        builder: (_) => ExtranetWebViewGradeSyncPage(
          store: store,
          candidates: candidates,
        ),
      ),
    );
  }

  @override
  State<ExtranetWebViewGradeSyncPage> createState() =>
      _ExtranetWebViewGradeSyncPageState();
}

class _ExtranetWebViewGradeSyncPageState
    extends State<ExtranetWebViewGradeSyncPage> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  final Set<String> _completedIds = <String>{};
  final Set<String> _skippedIds = <String>{};

  int _currentIndex = 0;
  bool _autoSubmit = true;
  bool _isPageLoading = true;
  bool _isRunningAutomation = false;
  bool _attemptedForCurrentPage = false;
  String? _statusMessage;
  bool _statusIsError = false;
  String? _loadError;

  bool get _isFinished => _currentIndex >= widget.candidates.length;

  TamSyncCandidate? get _currentCandidate =>
      _isFinished ? null : widget.candidates[_currentIndex];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finishAndReturn() {
    Navigator.of(context).pop(
      ExtranetWebSyncSummary(
        completedIds: Set<String>.from(_completedIds),
        skippedIds: Set<String>.from(_skippedIds),
      ),
    );
  }

  Future<void> _reload() async {
    setState(() {
      _loadError = null;
      _isPageLoading = true;
      _attemptedForCurrentPage = false;
    });
    if (_controller.isAttached) {
      final current = await _controller.getCurrentUrl();
      if (!mounted) return;
      if (current == null || current.isEmpty) {
        await _controller.loadUrl(widget.store.extranetGradeBookUri.toString());
      } else {
        await _controller.reload();
      }
    }
  }

  Future<void> _handlePageFinished(String url) async {
    if (!mounted) return;
    setState(() {
      _isPageLoading = false;
      _loadError = null;
    });

    if (_isFinished || _isRunningAutomation) return;
    final l10n = L10n(widget.store.preferences.language);

    // Wait briefly so SPAs (Angular / Material) finish initial component mount.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted || !_controller.isAttached || _isFinished) return;

    try {
      final rawState = await _controller.callAsyncJavaScript(
        ExtranetWebViewAutomation.detectPageStateFunctionBody,
      );
      if (!mounted) return;
      final state = ExtranetWebViewAutomation.parsePageState(rawState);
      if (state == ExtranetWebPageState.needsLogin) {
        setState(() {
          _attemptedForCurrentPage = false;
          _statusMessage = l10n.tamWebSyncLoginPrompt;
          _statusIsError = false;
        });
        return;
      }

      if (state == ExtranetWebPageState.gradeBookReady &&
          !_attemptedForCurrentPage) {
        _attemptedForCurrentPage = true;
        await _runFillForCurrent();
      }
    } catch (_) {
      // Allow manual trigger via Auto-fill button if state probe is interrupted by redirect.
    }
  }

  Future<void> _runFillForCurrent() async {
    final candidate = _currentCandidate;
    if (candidate == null || _isRunningAutomation || !_controller.isAttached) {
      return;
    }

    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;

    setState(() {
      _isRunningAutomation = true;
      _statusMessage = isDe ? 'Fülle Formular aus...' : 'Filling form...';
      _statusIsError = false;
    });

    try {
      final payload = ExtranetWebViewAutomation.buildPayload(
        candidate,
        autoSubmit: _autoSubmit,
      );
      final rawResult = await _controller.callAsyncJavaScript(
        ExtranetWebViewAutomation.fillGradeFunctionBody,
        arguments: payload,
      );
      if (!mounted) return;

      final result = ExtranetWebFillResult.fromJsResult(rawResult);
      switch (result.status) {
        case ExtranetWebFillStatus.needsLogin:
          setState(() {
            _isRunningAutomation = false;
            _attemptedForCurrentPage = false;
            _statusMessage = l10n.tamWebSyncLoginPrompt;
            _statusIsError = false;
          });
        case ExtranetWebFillStatus.submitted:
          setState(() {
            _completedIds.add(candidate.tamGrade.id);
            _currentIndex++;
            _isRunningAutomation = false;
            _attemptedForCurrentPage = false;
            _statusIsError = false;
            _statusMessage = _isFinished
                ? l10n.tamWebSyncCompletedSummary(_completedIds.length)
                : (isDe
                    ? 'Gespeichert. Nächste Note wird vorbereitet...'
                    : 'Saved. Preparing next grade...');
          });
          if (!_isFinished) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            if (mounted && _controller.isAttached && !_isFinished) {
              unawaited(_runFillForCurrent());
            }
          }
        case ExtranetWebFillStatus.filledNeedsSave:
          setState(() {
            _isRunningAutomation = false;
            _statusMessage = l10n.tamWebSyncFilledManualSave;
            _statusIsError = false;
          });
        case ExtranetWebFillStatus.moduleNotFound:
        case ExtranetWebFillStatus.formNotFound:
          setState(() {
            _isRunningAutomation = false;
            _statusMessage = l10n.tamWebSyncOpenModuleHint;
            _statusIsError = false;
          });
        case ExtranetWebFillStatus.alreadyVisible:
          _advanceCurrent(markCompleted: true);
        case ExtranetWebFillStatus.error:
          setState(() {
            _isRunningAutomation = false;
            _statusMessage = result.message ?? l10n.tamWebSyncOpenModuleHint;
            _statusIsError = true;
          });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRunningAutomation = false;
        _statusMessage = e.toString();
        _statusIsError = true;
      });
    }
  }

  void _advanceCurrent({required bool markCompleted}) {
    final candidate = _currentCandidate;
    if (candidate == null) return;
    final l10n = L10n(widget.store.preferences.language);
    setState(() {
      if (markCompleted) {
        _completedIds.add(candidate.tamGrade.id);
      } else {
        _skippedIds.add(candidate.tamGrade.id);
      }
      _currentIndex++;
      _attemptedForCurrentPage = false;
      _isRunningAutomation = false;
      _statusIsError = false;
      if (_isFinished) {
        _statusMessage = l10n.tamWebSyncCompletedSummary(_completedIds.length);
      } else {
        _statusMessage = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final total = widget.candidates.length;
    final stepNumber = (_currentIndex + 1).clamp(1, total == 0 ? 1 : total);
    final current = _currentCandidate;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _finishAndReturn();
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(
          backgroundColor: c.surface,
          surfaceTintColor: Colors.transparent,
          leadingWidth: 84,
          leading: TextButton(
            onPressed: _finishAndReturn,
            child: Text(
              l10n.done,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          title: Text(
            total == 0
                ? l10n.tamWebSyncTitle
                : '${l10n.tamWebSyncTitle} ($stepNumber/$total)',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
          ),
          actions: [
            IconButton(
              onPressed: _reload,
              tooltip: l10n.retry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              color: c.surface,
              padding: const EdgeInsets.fromLTRB(
                BbcSpacing.md,
                BbcSpacing.xs,
                BbcSpacing.md,
                BbcSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_isPageLoading || _isRunningAutomation) ...[
                    const LinearProgressIndicator(minHeight: 2),
                    const SizedBox(height: BbcSpacing.xs),
                  ],
                  if (current != null) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current.target?.moduleName ??
                                    current.subjectName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BbcTypography.bodyMedium
                                    .copyWith(color: c.inkPrimary),
                              ),
                              Text(
                                [
                                  '${isDe ? 'Gewicht' : 'Weight'} ${GradeWeight.format(current.resolvedWeight ?? 1.0)}',
                                  if ((current.tamGrade.comment ?? '')
                                      .trim()
                                      .isNotEmpty)
                                    current.tamGrade.comment!.trim(),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BbcTypography.caption
                                    .copyWith(color: c.inkSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: BbcSpacing.sm),
                        Text(
                          current.tamGrade.grade.toStringAsFixed(2),
                          style: BbcTypography.tabular(
                            BbcTypography.sectionTitle.copyWith(
                              color: current.tamGrade.grade >= 4.0
                                  ? c.positive
                                  : c.critical,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: BbcSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.tamWebSyncAutoSaveLabel,
                            style: BbcTypography.caption
                                .copyWith(color: c.inkSecondary),
                          ),
                        ),
                        Switch(
                          value: _autoSubmit,
                          activeThumbColor: c.brandPrimary,
                          onChanged: (v) => setState(() => _autoSubmit = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: BbcSpacing.xs),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: BbcButtonStyles.compactPrimary(context),
                            onPressed: _isRunningAutomation
                                ? null
                                : () => unawaited(_runFillForCurrent()),
                            icon: const Icon(
                              Icons.auto_fix_high_rounded,
                              size: 16,
                            ),
                            label: Text(l10n.tamWebSyncFillNowButton),
                          ),
                        ),
                        const SizedBox(width: BbcSpacing.xs),
                        OutlinedButton(
                          style: BbcButtonStyles.secondary(context).copyWith(
                            minimumSize:
                                const WidgetStatePropertyAll(Size(0, 36)),
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                          ),
                          onPressed: _isRunningAutomation
                              ? null
                              : () => _advanceCurrent(markCompleted: true),
                          child: Text(l10n.tamWebSyncMarkDoneButton),
                        ),
                        const SizedBox(width: BbcSpacing.xs),
                        TextButton(
                          onPressed: _isRunningAutomation
                              ? null
                              : () => _advanceCurrent(markCompleted: false),
                          child: Text(l10n.tamWebSyncSkipButton),
                        ),
                      ],
                    ),
                  ] else ...[
                    StatusBanner(
                      severity: StatusSeverity.info,
                      message:
                          l10n.tamWebSyncCompletedSummary(_completedIds.length),
                      actionTitle: l10n.done,
                      onAction: _finishAndReturn,
                    ),
                  ],
                  if (_statusMessage != null) ...[
                    const SizedBox(height: BbcSpacing.xs),
                    StatusBanner(
                      severity: _statusIsError
                          ? StatusSeverity.error
                          : StatusSeverity.info,
                      message: _statusMessage!,
                    ),
                  ],
                  if (_loadError != null) ...[
                    const SizedBox(height: BbcSpacing.xs),
                    StatusBanner(
                      severity: StatusSeverity.error,
                      message: _loadError!,
                      actionTitle: l10n.retry,
                      onAction: _reload,
                    ),
                  ],
                ],
              ),
            ),
            const HairlineDivider(),
            Expanded(
              child: IsolatedWebView(
                controller: _controller,
                profileName: 'extranet',
                initialUrl: widget.store.extranetGradeBookUri.toString(),
                onPageStarted: (_) {
                  if (!mounted) return;
                  setState(() {
                    _isPageLoading = true;
                    _loadError = null;
                  });
                },
                onPageFinished: (url) => unawaited(_handlePageFinished(url)),
                onWebResourceError: (error) {
                  if (!mounted) return;
                  if (error.errorCode == -999 || error.errorCode == 102) return;
                  setState(() {
                    _isPageLoading = false;
                    _loadError = error.description;
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
