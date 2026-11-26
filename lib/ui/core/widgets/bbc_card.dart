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
          ? backgroundColor!.withValues(alpha: isDark ? 0.72 : 0.80)
          : c.glassSurface;
      final topHighlight = Color.lerp(
        baseGlass,
        Colors.white,
        isDark ? 0.06 : 0.18,
      )!;
      final bottomTint = Color.lerp(
        baseGlass,
        c.ambientBottom,
        isDark ? 0.10 : 0.06,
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

      // Avoid a filled BoxShadow behind ClipRRect(BackdropFilter), which causes Impeller/Android
      // to blur the shadow rect inside the card and turn glass surfaces muddy grey.
      return Padding(
        padding: margin,
        child: CustomPaint(
          painter: _OuterGlassShadowPainter(
            radius: borderRadius,
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.06),
            blurSigma: 8,
            offsetY: 3,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: 12,
                sigmaY: 12,
                tileMode: TileMode.clamp,
              ),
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

class _OuterGlassShadowPainter extends CustomPainter {
  const _OuterGlassShadowPainter({
    required this.radius,
    required this.color,
    required this.blurSigma,
    required this.offsetY,
  });

  final double radius;
  final Color color;
  final double blurSigma;
  final double offsetY;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset(0, offsetY) & size,
      Radius.circular(radius),
    );
    final paint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.outer, blurSigma);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _OuterGlassShadowPainter oldDelegate) {
    return oldDelegate.radius != radius ||
        oldDelegate.color != color ||
        oldDelegate.blurSigma != blurSigma ||
        oldDelegate.offsetY != offsetY;
  }
}
