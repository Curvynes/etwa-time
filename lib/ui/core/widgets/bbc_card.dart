import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Clean Material 3 editorial or frosted Liquid Glass container surface.
class BbcCard extends StatelessWidget {
  const BbcCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(BbcSpacing.md),
    this.margin = EdgeInsets.zero,
    this.backgroundColor,
    this.borderRadius = BbcRadius.container,
    this.showBorder = true,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color? backgroundColor;
  final double borderRadius;
  final bool showBorder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final radius = BorderRadius.circular(borderRadius);

    final content = Padding(
      padding: padding,
      child: child,
    );

    if (c.isLiquidGlass) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final baseGlass = backgroundColor != null
          ? backgroundColor!.withValues(alpha: isDark ? 0.62 : 0.72)
          : c.glassSurface;
      final topHighlight = Color.lerp(
        baseGlass,
        Colors.white,
        isDark ? 0.08 : 0.24,
      )!;
      final bottomTint = Color.lerp(
        baseGlass,
        c.ambientBottom,
        isDark ? 0.14 : 0.08,
      )!;

      final interactive = Material(
        type: MaterialType.transparency,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: content,
              )
            : content,
      );

      return Padding(
        padding: margin,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.26 : 0.06),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [topHighlight, bottomTint],
                  ),
                  border: showBorder
                      ? Border.all(
                          color: c.glassBorder,
                          width: BbcBorder.hairline,
                        )
                      : null,
                ),
                child: interactive,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: margin,
      child: Material(
        color: backgroundColor ?? c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: showBorder
              ? BorderSide(color: c.hairline, width: BbcBorder.hairline)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: radius,
                child: content,
              )
            : content,
      ),
    );
  }
}
