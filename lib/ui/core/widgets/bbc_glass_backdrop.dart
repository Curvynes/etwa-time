import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Ambient layered backdrop rendered behind transparent Scaffolds in Liquid Glass mode.
class BbcGlassBackdrop extends StatelessWidget {
  const BbcGlassBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    if (!c.isLiquidGlass) {
      return child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final midColor = isDark ? c.canvas : const Color(0xFFF3F5FC);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.ambientTop, midColor, c.ambientBottom],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
              child: isDark
                  ? null
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.8, -0.85),
                          radius: 1.1,
                          colors: [
                            c.brandPrimary.withValues(alpha: 0.10),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
