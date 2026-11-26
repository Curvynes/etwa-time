import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Displays a Swiss school grade (`1.0`–`6.0`) with tabular digits and pass/fail coloring (`< 4.0`).
class GradeBadge extends StatelessWidget {
  const GradeBadge({
    super.key,
    required this.value,
    this.passThreshold = 4.0,
    this.compact = false,
  });

  final double value;
  final double passThreshold;
  final bool compact;

  /// Formats a Swiss grade using 1 decimal when tenth-exact, otherwise 2 decimals.
  static String format(double value) {
    final tenths = value * 10;
    if ((tenths - tenths.roundToDouble()).abs() < 0.001) {
      return value.toStringAsFixed(1);
    }
    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final color = value >= passThreshold ? c.positive : c.critical;

    return SizedBox(
      width: compact ? 46 : 54,
      height: compact ? 26 : 32,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(BbcRadius.small),
          border: Border.all(
            color: color.withValues(alpha: 0.22),
            width: BbcBorder.hairline,
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                format(value),
                maxLines: 1,
                style:
                    (compact ? BbcTypography.captionBold : BbcTypography.gradePill)
                        .copyWith(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
