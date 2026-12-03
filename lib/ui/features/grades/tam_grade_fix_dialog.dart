import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Shared in-app dialog for fixing an uncertain TAM exam (module/category, grade, weight,
/// comment, date, or semester) without leaving the app.
class TamGradeFixDialog extends StatefulWidget {
  const TamGradeFixDialog({
    super.key,
    required this.language,
    required this.candidate,
    required this.availableTargets,
    this.existingOverride,
  });

  final AppLanguage language;
  final TamSyncCandidate candidate;
  final List<ExtranetModuleTarget> availableTargets;
  final TamGradeManualOverride? existingOverride;

  static Future<TamGradeManualOverride?> show(
    BuildContext context, {
    required AppLanguage language,
    required TamSyncCandidate candidate,
    required List<ExtranetModuleTarget> availableTargets,
    TamGradeManualOverride? existingOverride,
  }) {
    return showDialog<TamGradeManualOverride>(
      context: context,
      builder: (_) => TamGradeFixDialog(
        language: language,
        candidate: candidate,
        availableTargets: availableTargets,
        existingOverride: existingOverride,
      ),
    );
  }

  @override
  State<TamGradeFixDialog> createState() => _TamGradeFixDialogState();
}

class _TamGradeFixDialogState extends State<TamGradeFixDialog> {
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
  late final TextEditingController _dateController;
  late final TextEditingController _semesterController;

  String _keyForTarget(ExtranetModuleTarget t) =>
      '${t.moduleId}|${t.gradeBookId ?? ''}';

  String _formatSwissDate(DateTime? dt) {
    if (dt == null) return '';
    final z = ZurichTime.toZurich(dt);
    return '${z.day.toString().padLeft(2, '0')}.${z.month.toString().padLeft(2, '0')}.${z.year.toString().padLeft(4, '0')}';
  }

  DateTime? _parseDate(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    final swiss = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(cleaned);
    if (swiss != null) {
      final d = int.tryParse(swiss.group(1)!);
      final m = int.tryParse(swiss.group(2)!);
      final y = int.tryParse(swiss.group(3)!);
      if (d != null && m != null && y != null) {
        return ZurichTime.wallClockToUtc(y, m, d, 12, 0);
      }
    }
    return DateTime.tryParse(cleaned)?.toUtc();
  }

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
        : _customKey;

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
    _dateController = TextEditingController(
      text: _formatSwissDate(
        widget.existingOverride?.createdAt ?? widget.candidate.tamGrade.createdAt,
      ),
    );
    _semesterController = TextEditingController(
      text: widget.existingOverride?.semester ??
          (widget.candidate.tamGrade.semester ?? ''),
    );
  }

  @override
  void dispose() {
    _customModuleController.dispose();
    _weightController.dispose();
    _gradeController.dispose();
    _commentController.dispose();
    _dateController.dispose();
    _semesterController.dispose();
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
            const SizedBox(height: BbcSpacing.sm),
            TextField(
              controller: _dateController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.tamFixDateLabel),
            ),
            const SizedBox(height: BbcSpacing.sm),
            TextField(
              controller: _semesterController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.tamFixSemesterLabel),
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
                      createdAt: _parseDate(_dateController.text),
                      semester: _semesterController.text.trim(),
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
