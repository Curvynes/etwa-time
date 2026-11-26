import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// SBB line visual categories matching Swiss timetable conventions.
enum SbbLineCategory {
  sBahn,
  longDistance,
  regional,
  busOrTram,
}

/// Authentic SBB line pill badge (dark charcoal S-Bahn, red IC/IR/RE, slate regional, bus/tram).
class SbbLineBadge extends StatelessWidget {
  const SbbLineBadge({
    super.key,
    required this.line,
    this.category,
  });

  final String line;
  final SbbLineCategory? category;

  static const List<String> _longDistancePrefixes = [
    'IR',
    'IC',
    'EC',
    'ICE',
    'TGV',
    'RJX',
    'PE',
    'RE',
  ];

  static const List<String> _busTramPrefixes = [
    'BUS',
    'TRAM',
    'NFB',
    'NFT',
    'B ',
    'T ',
    'N ',
  ];

  /// Determines the SBB visual category from a line designation such as `S5`, `IC 8`, `RE 11`, or `Bus 31`.
  static SbbLineCategory categorize(String line) {
    final upper = line.trim().toUpperCase();
    if (upper.isEmpty) return SbbLineCategory.regional;

    if (_longDistancePrefixes.any((prefix) => upper.startsWith(prefix))) {
      return SbbLineCategory.longDistance;
    }

    if (upper.startsWith('SN')) {
      return SbbLineCategory.sBahn;
    }

    if (upper.startsWith('S')) {
      final rest = upper.substring(1).trimLeft();
      if (rest.isNotEmpty && RegExp(r'^[0-9]').hasMatch(rest)) {
        return SbbLineCategory.sBahn;
      }
    }

    if (_busTramPrefixes.any((prefix) => upper.startsWith(prefix)) ||
        RegExp(r'^(B|T)[0-9]').hasMatch(upper) ||
        RegExp(r'^[0-9]{1,3}$').hasMatch(upper)) {
      return SbbLineCategory.busOrTram;
    }

    return SbbLineCategory.regional;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final resolved = category ?? categorize(line);

    final Color bgColor;
    final Color fgColor;
    final BorderSide borderSide;

    switch (resolved) {
      case SbbLineCategory.sBahn:
        bgColor = c.sbbDarkPill;
        fgColor = Colors.white;
        borderSide = BorderSide.none;
      case SbbLineCategory.longDistance:
        bgColor = c.sbbRed;
        fgColor = Colors.white;
        borderSide = BorderSide.none;
      case SbbLineCategory.regional:
        bgColor = c.sbbRegional;
        fgColor = Colors.white;
        borderSide = BorderSide.none;
      case SbbLineCategory.busOrTram:
        bgColor = c.surfaceSubtle;
        fgColor = c.inkPrimary;
        borderSide = BorderSide(color: c.hairline, width: BbcBorder.hairline);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(BbcRadius.sbbTag),
        border: borderSide == BorderSide.none
            ? null
            : Border.fromBorderSide(borderSide),
      ),
      child: Text(
        line.trim(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BbcTypography.micro.copyWith(
          fontWeight: FontWeight.w700,
          color: fgColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Compact horizontal strip of up to [maxVisible] SBB line badges separated by chevrons.
class SbbLineStrip extends StatelessWidget {
  const SbbLineStrip({
    super.key,
    required this.lines,
    this.maxVisible = 3,
  });

  final List<String> lines;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    final c = context.bbcColors;
    final visible = lines.take(maxVisible).toList();
    final overflow = lines.length - visible.length;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 4,
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0)
            Icon(
              Icons.chevron_right_rounded,
              size: 12,
              color: c.inkTertiary,
            ),
          SbbLineBadge(line: visible[i]),
        ],
        if (overflow > 0)
          Text(
            '+$overflow',
            style: BbcTypography.micro.copyWith(
              color: c.inkTertiary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

/// Compact high-contrast pill indicating a cancelled lesson or SBB train.
class CancelledPill extends StatelessWidget {
  const CancelledPill({
    super.key,
    required this.label,
  });

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: ShapeDecoration(
        color: c.sbbRed.withValues(alpha: isDark ? 0.20 : 0.10),
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BbcTypography.micro.copyWith(color: c.sbbRed),
      ),
    );
  }
}

/// Sleek Swiss-editorial cancellation surface with a thin 2px left SBB red stripe
/// and whisper-soft red tint without heavy boxiness.
class CancelledAlertSurface extends StatelessWidget {
  const CancelledAlertSurface({
    super.key,
    required this.isCancelled,
    required this.child,
    this.padding = const EdgeInsets.symmetric(
      horizontal: BbcSpacing.md,
      vertical: BbcSpacing.sm,
    ),
    this.borderRadius = 0,
  });

  final bool isCancelled;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final padded = Padding(
      padding: padding,
      child: child,
    );

    if (!isCancelled) return padded;

    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: c.sbbRed.withValues(alpha: isDark ? 0.11 : 0.045),
          border: Border(
            left: BorderSide(
              color: c.sbbRed,
              width: 2,
            ),
          ),
        ),
        child: padded,
      ),
    );
  }
}
