import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';
import 'bbc_card.dart';
import 'hairline_divider.dart';

/// Semantic color tone for a [MetricTile] / [MetricTileData].
enum MetricTone {
  neutral,
  brand,
  positive,
  warning,
  critical;

  Color resolve(BbcColors colors) {
    switch (this) {
      case MetricTone.neutral:
        return colors.inkPrimary;
      case MetricTone.brand:
        return colors.brandPrimary;
      case MetricTone.positive:
        return colors.positive;
      case MetricTone.warning:
        return colors.warning;
      case MetricTone.critical:
        return colors.critical;
    }
  }
}

/// Immutable data model for a metric cell inside [MetricStrip] or [HeroSummaryCard].
@immutable
class MetricTileData {
  const MetricTileData({
    String? id,
    required this.label,
    required this.value,
    this.detail,
    this.tone = MetricTone.neutral,
  }) : id = id ?? label;

  final String id;
  final String label;
  final String value;
  final String? detail;
  final MetricTone tone;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is MetricTileData &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            label == other.label &&
            value == other.value &&
            detail == other.detail &&
            tone == other.tone;
  }

  @override
  int get hashCode => Object.hash(id, label, value, detail, tone);
}

/// Individual tabular key-figure tile with uppercase micro label and optional detail.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.data,
    this.padding = const EdgeInsets.symmetric(
      horizontal: BbcSpacing.sm,
      vertical: BbcSpacing.sm,
    ),
    this.maxLabelLines = 1,
    this.maxDetailLines = 1,
  });

  final MetricTileData data;
  final EdgeInsetsGeometry padding;
  final int maxLabelLines;
  final int maxDetailLines;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            data.label.toUpperCase(),
            maxLines: maxLabelLines,
            overflow: TextOverflow.ellipsis,
            style: BbcTypography.micro.copyWith(color: c.inkTertiary),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              data.value,
              maxLines: 1,
              style: BbcTypography.metricValue.copyWith(
                color: data.tone.resolve(c),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (data.detail != null && data.detail!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              data.detail!,
              maxLines: maxDetailLines,
              overflow: TextOverflow.ellipsis,
              style: BbcTypography.caption.copyWith(
                color: c.inkSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// High-density tabular key-figure strip separated by Swiss hairline dividers,
/// automatically wrapping into a responsive grid on narrow viewports.
class MetricStrip extends StatelessWidget {
  const MetricStrip({
    super.key,
    required this.items,
    this.minTileWidth = 104,
    this.wrapWhenNarrow = true,
    this.inCard = true,
    this.backgroundColor,
    this.borderRadius = BbcRadius.container,
  });

  final List<MetricTileData> items;
  final double minTileWidth;
  final bool wrapWhenNarrow;
  final bool inCard;
  final Color? backgroundColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final fitsSingleRow =
            !wrapWhenNarrow || !maxWidth.isFinite || maxWidth / items.length >= minTileWidth;

        if (fitsSingleRow) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  Expanded(child: MetricTile(data: items[i])),
                  if (i < items.length - 1) const HairlineDivider(vertical: true),
                ],
              ],
            ),
          );
        }

        final columns = (maxWidth / minTileWidth).floor().clamp(1, items.length);
        final rows = <List<MetricTileData>>[];
        for (var i = 0; i < items.length; i += columns) {
          final end = (i + columns).clamp(0, items.length);
          rows.add(items.sublist(i, end));
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      Expanded(
                        child: c < rows[r].length
                            ? MetricTile(
                                data: rows[r][c],
                                maxLabelLines: 2,
                                maxDetailLines: 2,
                              )
                            : const SizedBox.shrink(),
                      ),
                      if (c < columns - 1) const HairlineDivider(vertical: true),
                    ],
                  ],
                ),
              ),
              if (r < rows.length - 1) const HairlineDivider(),
            ],
          ],
        );
      },
    );

    if (!inCard) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor ?? context.bbcColors.canvas,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: context.bbcColors.hairline,
            width: BbcBorder.hairline,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: content,
        ),
      );
    }

    return BbcCard(
      padding: EdgeInsets.zero,
      backgroundColor: backgroundColor,
      borderRadius: borderRadius,
      child: content,
    );
  }
}
