import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';
import 'bbc_card.dart';
import 'hairline_divider.dart';
import 'metric_strip.dart';

/// Calm Bbc Editorial summary header card with optional gradient accent,
/// hero metric, subtitle, source pill, and nested tabular metric strip.
class HeroSummaryCard extends StatelessWidget {
  const HeroSummaryCard({
    super.key,
    required this.eyebrow,
    this.gradient,
    this.title,
    this.subtitle,
    this.badgeText,
    this.sourcePill,
    this.heroMetricValue,
    this.heroMetricLabel,
    this.heroMetricTone = MetricTone.neutral,
    this.metrics = const [],
    this.trailing,
  });

  final String eyebrow;
  final BBCBrandGradient? gradient;
  final String? title;
  final String? subtitle;
  final String? badgeText;
  final Widget? sourcePill;
  final String? heroMetricValue;
  final String? heroMetricLabel;
  final MetricTone heroMetricTone;
  final List<MetricTileData> metrics;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return BbcCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (gradient != null)
            Container(
              height: 3,
              decoration: BoxDecoration(gradient: gradient!.linearGradient),
            ),
          Padding(
            padding: const EdgeInsets.all(BbcSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        eyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.captionBold.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    if (sourcePill != null) ...[
                      const SizedBox(width: BbcSpacing.xs),
                      sourcePill!,
                    ] else if (badgeText != null && badgeText!.isNotEmpty) ...[
                      const SizedBox(width: BbcSpacing.xs),
                      Text(
                        badgeText!,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                    if (trailing != null) ...[
                      const SizedBox(width: BbcSpacing.xs),
                      trailing!,
                    ],
                  ],
                ),
                if (heroMetricValue != null && heroMetricValue!.isNotEmpty) ...[
                  const SizedBox(height: BbcSpacing.xs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        heroMetricValue!,
                        style: BbcTypography.heroScore.copyWith(
                          color: heroMetricTone.resolve(c),
                        ),
                      ),
                      if (heroMetricLabel != null && heroMetricLabel!.isNotEmpty) ...[
                        const SizedBox(width: BbcSpacing.xs),
                        Flexible(
                          child: Text(
                            heroMetricLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BbcTypography.caption.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (title != null && title!.isNotEmpty) ...[
                  const SizedBox(height: BbcSpacing.xs),
                  Text(
                    title!,
                    style: BbcTypography.sectionTitle.copyWith(
                      color: c.inkPrimary,
                    ),
                  ),
                ],
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: BbcTypography.caption.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                ],
                if (metrics.isNotEmpty) ...[
                  const SizedBox(height: BbcSpacing.sm),
                  _NestedMetricsBlock(metrics: metrics),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NestedMetricsBlock extends StatelessWidget {
  const _NestedMetricsBlock({required this.metrics});

  final List<MetricTileData> metrics;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nestedBackground = c.isLiquidGlass
        ? (isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.58))
        : c.canvas;
    final nestedBorder = c.isLiquidGlass
        ? (isDark ? Colors.white.withValues(alpha: 0.12) : c.glassBorder)
        : c.hairline;

    return Container(
      decoration: BoxDecoration(
        color: nestedBackground,
        borderRadius: BorderRadius.circular(BbcRadius.nested),
        border: Border.all(color: nestedBorder, width: BbcBorder.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final singleRow = !maxWidth.isFinite || maxWidth / metrics.length >= 96;

          if (singleRow) {
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < metrics.length; i++) ...[
                    Expanded(
                      child: MetricTile(
                        data: metrics[i],
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        maxLabelLines: 2,
                        maxDetailLines: 2,
                      ),
                    ),
                    if (i < metrics.length - 1)
                      const HairlineDivider(vertical: true, indent: 6, endIndent: 6),
                  ],
                ],
              ),
            );
          }

          return MetricStrip(
            items: metrics,
            inCard: false,
            backgroundColor: nestedBackground,
            borderRadius: BbcRadius.nested,
          );
        },
      ),
    );
  }
}
