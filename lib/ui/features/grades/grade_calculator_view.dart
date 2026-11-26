import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Interactive Swiss weighted grade and target-grade calculator.
class GradeCalculatorView extends StatefulWidget {
  const GradeCalculatorView({
    super.key,
    required this.store,
    required this.availableSubjects,
    required this.allGrades,
  });

  final AppStore store;
  final List<String> availableSubjects;
  final List<ExtranetGrade> allGrades;

  @override
  State<GradeCalculatorView> createState() => _GradeCalculatorViewState();
}

class _GradeCalculatorRow {
  _GradeCalculatorRow({
    required this.id,
    String gradeText = '',
    String weightText = '1',
  })  : gradeController = TextEditingController(text: gradeText),
        weightController = TextEditingController(text: weightText);

  final String id;
  final TextEditingController gradeController;
  final TextEditingController weightController;

  void dispose() {
    gradeController.dispose();
    weightController.dispose();
  }
}

class _GradeCalculatorViewState extends State<GradeCalculatorView> {
  static const List<String> _weightPresets = ['1', '0.5', '0.25', '1/20', '2'];

  String _selectedSubject = '';
  int _rowCounter = 0;
  final List<_GradeCalculatorRow> _rows = [];

  late final TextEditingController _targetController;
  late final TextEditingController _nextWeightController;

  @override
  void initState() {
    super.initState();
    _targetController = TextEditingController(text: '4.5');
    _nextWeightController = TextEditingController(text: '1');
    _resetBlankEntries();
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _targetController.dispose();
    _nextWeightController.dispose();
    super.dispose();
  }

  void _resetBlankEntries() {
    for (final row in _rows) {
      row.dispose();
    }
    _rows
      ..clear()
      ..add(
        _GradeCalculatorRow(
          id: 'row-${++_rowCounter}',
          gradeText: '',
          weightText: '1',
        ),
      )
      ..add(
        _GradeCalculatorRow(
          id: 'row-${++_rowCounter}',
          gradeText: '',
          weightText: '0.5',
        ),
      );
  }

  void _loadSubject(String subject) {
    final matching = widget.allGrades.where((grade) {
      final raw = grade.moduleName?.trim() ?? '';
      final name = raw.isNotEmpty ? raw : 'Module ${grade.moduleID}';
      return name == subject;
    }).toList();

    for (final row in _rows) {
      row.dispose();
    }
    _rows.clear();

    if (matching.isEmpty) {
      _rows.add(
        _GradeCalculatorRow(
          id: 'row-${++_rowCounter}',
          gradeText: '',
          weightText: '1',
        ),
      );
    } else {
      for (final grade in matching) {
        final custom = widget.store.preferences.customWeightsByGradeID[grade.id];
        final String weightText;
        if (custom != null && GradeWeight.parse(custom) != null) {
          weightText = custom;
        } else if (grade.weight != null && grade.weight! > 0) {
          weightText = GradeWeight.format(
            grade.weight!,
            rawDisplay: grade.weightDisplay,
          );
        } else {
          weightText = '1';
        }
        _rows.add(
          _GradeCalculatorRow(
            id: 'row-${++_rowCounter}',
            gradeText: GradeBadge.format(grade.grade),
            weightText: weightText,
          ),
        );
      }
    }

    setState(() {
      _selectedSubject = subject;
    });
  }

  List<(double grade, double weight)> get _parsedEntries {
    final list = <(double, double)>[];
    for (final row in _rows) {
      final gStr = row.gradeController.text.trim().replaceAll(',', '.');
      final g = double.tryParse(gStr);
      final w = GradeWeight.parse(row.weightController.text);
      if (g != null && g.isFinite && g >= 1.0 && g <= 6.0 && w != null) {
        list.add((g, w));
      }
    }
    return list;
  }

  double? get _currentExactAverage =>
      GradeCalculator.weightedAverage(_parsedEntries);

  RequiredGradeOutcome? get _requiredOutcome {
    final targetStr = _targetController.text.trim().replaceAll(',', '.');
    final target = double.tryParse(targetStr);
    final nextWeight = GradeWeight.parse(_nextWeightController.text);
    if (target == null || nextWeight == null) return null;
    return GradeCalculator.requiredGrade(
      currentEntries: _parsedEntries,
      targetAverage: target,
      nextWeight: nextWeight,
    );
  }

  L10n get _l10n => L10n(widget.store.preferences.language);

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = _l10n;
    final parsed = _parsedEntries;
    final exact = _currentExactAverage;

    final exactText = exact != null ? exact.toStringAsFixed(2) : '-';
    final roundedText = exact != null
        ? GradeCalculator.roundToHalfGrade(exact).toStringAsFixed(1)
        : '-';
    final tone = exact != null
        ? (exact >= 4.0 ? MetricTone.positive : MetricTone.critical)
        : MetricTone.neutral;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.availableSubjects.isNotEmpty) ...[
          BbcCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.calcImportTitle,
                  style: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
                ),
                const SizedBox(height: BbcSpacing.xs),
                DropdownButtonFormField<String>(
                  initialValue: widget.availableSubjects.contains(_selectedSubject)
                      ? _selectedSubject
                      : '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: BbcSpacing.sm,
                      vertical: 10,
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: '',
                      child: Text(
                        l10n.calcBlankEntry,
                        style: BbcTypography.cardTitle
                            .copyWith(color: c.inkPrimary),
                      ),
                    ),
                    for (final subject in widget.availableSubjects)
                      DropdownMenuItem<String>(
                        value: subject,
                        child: Text(
                          subject,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.cardTitle
                              .copyWith(color: c.inkPrimary),
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null || value.isEmpty) {
                      setState(() {
                        _selectedSubject = '';
                        _resetBlankEntries();
                      });
                    } else {
                      _loadSubject(value);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: BbcSpacing.md),
        ],
        HeroSummaryCard(
          gradient: BBCBrandGradient.mysticBlue,
          eyebrow: l10n.segCalculator.toUpperCase(),
          title: _selectedSubject.isEmpty ? null : _selectedSubject,
          metrics: [
            MetricTileData(
              id: 'exact',
              label: l10n.calcCurrentAverage,
              value: exactText,
              detail: '${parsed.length} ${l10n.segGrades.toLowerCase()}',
              tone: tone,
            ),
            MetricTileData(
              id: 'rounded',
              label: l10n.calcHalfGradeRounded,
              value: roundedText,
              detail: '0.5',
              tone: tone,
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.md),
        SectionHeader(
          title: l10n.calcEntriesTitle,
          trailing: TextButton.icon(
            onPressed: () {
              setState(() {
                _rows.add(
                  _GradeCalculatorRow(
                    id: 'row-${++_rowCounter}',
                    gradeText: '',
                    weightText: '1',
                  ),
                );
              });
            },
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(l10n.calcAddEntry),
          ),
        ),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _rows.length; i++) ...[
                _buildEntryRow(c, l10n, _rows[i]),
                if (i < _rows.length - 1) const HairlineDivider(),
              ],
            ],
          ),
        ),
        const SizedBox(height: BbcSpacing.md),
        SectionHeader(title: l10n.calcTargetTitle),
        const SizedBox(height: BbcSpacing.xs),
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.calcTargetGradeLabel,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _targetController,
                          onChanged: (_) => setState(() {}),
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: BbcTypography.tabular(
                            BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                          ),
                          decoration: const InputDecoration(hintText: '4.5'),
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
                          l10n.calcNextWeightLabel,
                          style: BbcTypography.caption
                              .copyWith(color: c.inkSecondary),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          controller: _nextWeightController,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.text,
                          style: BbcTypography.tabular(
                            BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                          ),
                          decoration: const InputDecoration(hintText: '1'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.sm),
              const HairlineDivider(),
              const SizedBox(height: BbcSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.calcRequiredLabel,
                      style:
                          BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                    ),
                  ),
                  _buildRequiredOutcome(c, l10n),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEntryRow(
    BbcColors c,
    L10n l10n,
    _GradeCalculatorRow row,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: BbcSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: row.gradeController,
                  onChanged: (_) => setState(() {}),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: BbcTypography.tabular(
                    BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                  ),
                  decoration: InputDecoration(
                    hintText: l10n.calcGradePlaceholder,
                  ),
                ),
              ),
              const SizedBox(width: BbcSpacing.xs),
              Expanded(
                child: TextField(
                  controller: row.weightController,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.text,
                  style: BbcTypography.tabular(
                    BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
                  ),
                  decoration: InputDecoration(
                    hintText: l10n.calcWeightPlaceholder,
                  ),
                ),
              ),
              if (_rows.length > 1)
                IconButton(
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: c.inkTertiary,
                    size: 20,
                  ),
                  onPressed: () {
                    setState(() {
                      _rows.remove(row);
                      row.dispose();
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: BbcSpacing.xs),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${l10n.weightLabel}:',
                style: BbcTypography.caption.copyWith(color: c.inkTertiary),
              ),
              for (final preset in _weightPresets)
                InkWell(
                  onTap: () {
                    setState(() {
                      row.weightController.text = preset;
                    });
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: row.weightController.text.trim() == preset
                          ? c.brandPrimary
                          : c.surfaceSubtle,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      preset,
                      style: BbcTypography.tabular(
                        BbcTypography.micro.copyWith(
                          color: row.weightController.text.trim() == preset
                              ? Colors.white
                              : c.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRequiredOutcome(BbcColors c, L10n l10n) {
    final outcome = _requiredOutcome;
    if (outcome == null) {
      return Text(
        '-',
        style: BbcTypography.metricValue.copyWith(color: c.inkTertiary),
      );
    }
    switch (outcome.kind) {
      case RequiredGradeOutcomeKind.needed:
        return Text(
          outcome.value.toStringAsFixed(2),
          style: BbcTypography.tabular(
            BbcTypography.metricValue.copyWith(
              color: outcome.value <= 5.5 ? c.brandPrimary : c.warning,
            ),
          ),
        );
      case RequiredGradeOutcomeKind.alreadySecured:
        return Flexible(
          child: Text(
            l10n.calcAlreadySecured(outcome.value.toStringAsFixed(2)),
            textAlign: TextAlign.end,
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: c.positive),
            ),
          ),
        );
      case RequiredGradeOutcomeKind.impossible:
        return Flexible(
          child: Text(
            l10n.calcImpossible(outcome.value.toStringAsFixed(2)),
            textAlign: TextAlign.end,
            style: BbcTypography.tabular(
              BbcTypography.captionBold.copyWith(color: c.critical),
            ),
          ),
        );
    }
  }
}
