import 'package:material_ui/material_ui.dart';

import '../../../domain/models/unified_models.dart';

/// Spacing constants matching `BBCTheme.Spacing`.
abstract final class BbcSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
}

/// Corner radius constants matching `BBCTheme.Radius`.
abstract final class BbcRadius {
  static const double sbbTag = 4;
  static const double small = 8;
  static const double control = 12;
  static const double nested = 14;
  static const double container = 20;
  static const double badge = 999;
  static const double pill = 999;
}

/// Border width constants matching `BBCTheme.Border`.
abstract final class BbcBorder {
  static const double hairline = 1.0;
}

/// Official BBC Brand Portal («Room to Grow») & Bbc Editorial color tokens.
@immutable
class BbcColors extends ThemeExtension<BbcColors> {
  const BbcColors({
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.hairline,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.brandPrimary,
    this.primaryButton = const Color(0xFF302683),
    required this.brandBlue,
    required this.brandLightBlue,
    required this.mysticBlue,
    required this.brandMagenta,
    required this.brandDeep,
    required this.victoryGreen,
    required this.victoryDarkGreen,
    required this.interiorBlue,
    required this.interiorGreen,
    required this.interiorRed,
    required this.sbbRed,
    required this.sbbDarkPill,
    required this.sbbRegional,
    required this.positive,
    required this.warning,
    required this.critical,
    required this.info,
    this.isLiquidGlass = false,
    this.glassSurface = const Color.fromRGBO(255, 255, 255, 0.58),
    this.glassBorder = const Color.fromRGBO(255, 255, 255, 0.65),
    this.ambientTop = const Color(0xFFEDEAFD),
    this.ambientBottom = const Color(0xFFE4ECF9),
  });

  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color hairline;

  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkTertiary;

  final Color brandPrimary;
  final Color primaryButton;
  final Color brandBlue;
  final Color brandLightBlue;
  final Color mysticBlue;
  final Color brandMagenta;
  final Color brandDeep;
  final Color victoryGreen;
  final Color victoryDarkGreen;
  final Color interiorBlue;
  final Color interiorGreen;
  final Color interiorRed;

  final Color sbbRed;
  final Color sbbDarkPill;
  final Color sbbRegional;

  final Color positive;
  final Color warning;
  final Color critical;
  final Color info;

  final bool isLiquidGlass;
  final Color glassSurface;
  final Color glassBorder;
  final Color ambientTop;
  final Color ambientBottom;

  static const Color _lightGlassSurface = Color.fromRGBO(255, 255, 255, 0.78);
  static const Color _lightGlassBorder = Color.fromRGBO(48, 38, 131, 0.14);
  static const Color _darkGlassSurface = Color.fromRGBO(22, 22, 22, 0.80);
  static const Color _darkGlassBorder = Color.fromRGBO(255, 255, 255, 0.12);

  static const BbcColors light = BbcColors(
    canvas: Color(0xFFFFFFFF),
    surface: Color(0xFFF8F8F8),
    surfaceSubtle: Color(0xFFEFEFF4),
    hairline: Color.fromRGBO(20, 24, 31, 0.08),
    inkPrimary: Color(0xFF14181F),
    inkSecondary: Color(0xFF525B66),
    inkTertiary: Color(0xFF7C8591),
    brandPrimary: Color(0xFF302683),
    primaryButton: Color(0xFF302683),
    brandBlue: Color(0xFF2C67AE),
    brandLightBlue: Color(0xFF4FAEE6),
    mysticBlue: Color(0xFF0069B4),
    brandMagenta: Color(0xFFAF1280),
    brandDeep: Color(0xFF1E1757),
    victoryGreen: Color(0xFF95C11E),
    victoryDarkGreen: Color(0xFF009640),
    interiorBlue: Color(0xFF0089B6),
    interiorGreen: Color(0xFF006B47),
    interiorRed: Color(0xFFE8393B),
    sbbRed: Color(0xFFEB0000),
    sbbDarkPill: Color(0xFF11131A),
    sbbRegional: Color(0xFF2D3340),
    positive: Color(0xFF009640),
    warning: Color(0xFFB25E09),
    critical: Color(0xFFE8393B),
    info: Color(0xFF2C67AE),
    isLiquidGlass: false,
    glassSurface: _lightGlassSurface,
    glassBorder: _lightGlassBorder,
    ambientTop: Color(0xFFE5E1FC),
    ambientBottom: Color(0xFFDCE8FA),
  );

  static const BbcColors dark = BbcColors(
    canvas: Color(0xFF0A0A0A),
    surface: Color(0xFF141414),
    surfaceSubtle: Color(0xFF1E1E1E),
    hairline: Color.fromRGBO(255, 255, 255, 0.09),
    inkPrimary: Color(0xFFF2F2F2),
    inkSecondary: Color(0xFFA3A3A3),
    inkTertiary: Color(0xFF737373),
    brandPrimary: Color(0xFF7E78C9),
    primaryButton: Color(0xFF3A346E),
    brandBlue: Color(0xFF5FAEE8),
    brandLightBlue: Color(0xFF70C2F2),
    mysticBlue: Color(0xFF4BA3E3),
    brandMagenta: Color(0xFFE673BF),
    brandDeep: Color(0xFF302683),
    victoryGreen: Color(0xFFA9D632),
    victoryDarkGreen: Color(0xFF4CD980),
    interiorBlue: Color(0xFF4DBAE0),
    interiorGreen: Color(0xFF3BAE82),
    interiorRed: Color(0xFFF26B63),
    sbbRed: Color(0xFFEB0000),
    sbbDarkPill: Color(0xFF242424),
    sbbRegional: Color(0xFF2E2E2E),
    positive: Color(0xFF4CD980),
    warning: Color(0xFFF2A93B),
    critical: Color(0xFFF26B63),
    info: Color(0xFF5FAEE8),
    isLiquidGlass: false,
    glassSurface: _darkGlassSurface,
    glassBorder: _darkGlassBorder,
    ambientTop: Color(0xFF111111),
    ambientBottom: Color(0xFF0A0A0A),
  );

  /// Resolves the palette for [brightness] and [surfaceStyle].
  static BbcColors resolve(
    Brightness brightness, {
    AppSurfaceStyle surfaceStyle = AppSurfaceStyle.material,
  }) {
    final base = brightness == Brightness.dark ? dark : light;
    if (surfaceStyle == AppSurfaceStyle.liquidGlass) {
      return base.copyWith(isLiquidGlass: true);
    }
    return base;
  }

  /// Resolves [BbcColors] from [BuildContext], falling back to [light].
  static BbcColors of(BuildContext context) {
    final ext = Theme.of(context).extension<BbcColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  BbcColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceSubtle,
    Color? hairline,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? brandPrimary,
    Color? primaryButton,
    Color? brandBlue,
    Color? brandLightBlue,
    Color? mysticBlue,
    Color? brandMagenta,
    Color? brandDeep,
    Color? victoryGreen,
    Color? victoryDarkGreen,
    Color? interiorBlue,
    Color? interiorGreen,
    Color? interiorRed,
    Color? sbbRed,
    Color? sbbDarkPill,
    Color? sbbRegional,
    Color? positive,
    Color? warning,
    Color? critical,
    Color? info,
    bool? isLiquidGlass,
    Color? glassSurface,
    Color? glassBorder,
    Color? ambientTop,
    Color? ambientBottom,
  }) {
    return BbcColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      hairline: hairline ?? this.hairline,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      primaryButton: primaryButton ?? this.primaryButton,
      brandBlue: brandBlue ?? this.brandBlue,
      brandLightBlue: brandLightBlue ?? this.brandLightBlue,
      mysticBlue: mysticBlue ?? this.mysticBlue,
      brandMagenta: brandMagenta ?? this.brandMagenta,
      brandDeep: brandDeep ?? this.brandDeep,
      victoryGreen: victoryGreen ?? this.victoryGreen,
      victoryDarkGreen: victoryDarkGreen ?? this.victoryDarkGreen,
      interiorBlue: interiorBlue ?? this.interiorBlue,
      interiorGreen: interiorGreen ?? this.interiorGreen,
      interiorRed: interiorRed ?? this.interiorRed,
      sbbRed: sbbRed ?? this.sbbRed,
      sbbDarkPill: sbbDarkPill ?? this.sbbDarkPill,
      sbbRegional: sbbRegional ?? this.sbbRegional,
      positive: positive ?? this.positive,
      warning: warning ?? this.warning,
      critical: critical ?? this.critical,
      info: info ?? this.info,
      isLiquidGlass: isLiquidGlass ?? this.isLiquidGlass,
      glassSurface: glassSurface ?? this.glassSurface,
      glassBorder: glassBorder ?? this.glassBorder,
      ambientTop: ambientTop ?? this.ambientTop,
      ambientBottom: ambientBottom ?? this.ambientBottom,
    );
  }

  @override
  BbcColors lerp(ThemeExtension<BbcColors>? other, double t) {
    if (other is! BbcColors) return this;
    return BbcColors(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      hairline: Color.lerp(hairline, other.hairline, t) ?? hairline,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t) ?? inkPrimary,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t) ?? inkSecondary,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t) ?? inkTertiary,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t) ?? brandPrimary,
      primaryButton: Color.lerp(primaryButton, other.primaryButton, t) ?? primaryButton,
      brandBlue: Color.lerp(brandBlue, other.brandBlue, t) ?? brandBlue,
      brandLightBlue: Color.lerp(brandLightBlue, other.brandLightBlue, t) ?? brandLightBlue,
      mysticBlue: Color.lerp(mysticBlue, other.mysticBlue, t) ?? mysticBlue,
      brandMagenta: Color.lerp(brandMagenta, other.brandMagenta, t) ?? brandMagenta,
      brandDeep: Color.lerp(brandDeep, other.brandDeep, t) ?? brandDeep,
      victoryGreen: Color.lerp(victoryGreen, other.victoryGreen, t) ?? victoryGreen,
      victoryDarkGreen: Color.lerp(victoryDarkGreen, other.victoryDarkGreen, t) ?? victoryDarkGreen,
      interiorBlue: Color.lerp(interiorBlue, other.interiorBlue, t) ?? interiorBlue,
      interiorGreen: Color.lerp(interiorGreen, other.interiorGreen, t) ?? interiorGreen,
      interiorRed: Color.lerp(interiorRed, other.interiorRed, t) ?? interiorRed,
      sbbRed: Color.lerp(sbbRed, other.sbbRed, t) ?? sbbRed,
      sbbDarkPill: Color.lerp(sbbDarkPill, other.sbbDarkPill, t) ?? sbbDarkPill,
      sbbRegional: Color.lerp(sbbRegional, other.sbbRegional, t) ?? sbbRegional,
      positive: Color.lerp(positive, other.positive, t) ?? positive,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      critical: Color.lerp(critical, other.critical, t) ?? critical,
      info: Color.lerp(info, other.info, t) ?? info,
      isLiquidGlass: t < 0.5 ? isLiquidGlass : other.isLiquidGlass,
      glassSurface: Color.lerp(glassSurface, other.glassSurface, t) ?? glassSurface,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
      ambientTop: Color.lerp(ambientTop, other.ambientTop, t) ?? ambientTop,
      ambientBottom: Color.lerp(ambientBottom, other.ambientBottom, t) ?? ambientBottom,
    );
  }
}

/// Convenience accessor for [BbcColors] on any [BuildContext].
extension BbcThemeBuildContext on BuildContext {
  BbcColors get bbcColors => BbcColors.of(this);
}

/// Purposeful official BBC Brand Portal 135° gradients.
enum BBCBrandGradient {
  mysticBlue,
  innovationBlue,
  victoryGreen,
  inspirationalPurple,
  sunrise,
  editorial;

  static const List<BBCBrandGradient> _coursePool = [
    mysticBlue,
    innovationBlue,
    victoryGreen,
    inspirationalPurple,
  ];

  List<Color> get colors {
    switch (this) {
      case BBCBrandGradient.mysticBlue:
        return const [Color(0xFF0069B4), Color(0xFF302689)];
      case BBCBrandGradient.innovationBlue:
        return const [Color(0xFF4FAEE6), Color(0xFF2C67AE)];
      case BBCBrandGradient.victoryGreen:
        return const [Color(0xFF009640), Color(0xFF006B47)];
      case BBCBrandGradient.inspirationalPurple:
        return const [Color(0xFFAF1280), Color(0xFF302683)];
      case BBCBrandGradient.sunrise:
        return const [Color(0xFFAF1280), Color(0xFFE8393B)];
      case BBCBrandGradient.editorial:
        return const [Color(0xFF302683), Color(0xFFAF1280)];
    }
  }

  LinearGradient get linearGradient => LinearGradient(
        colors: colors,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  Color solidAccent(BbcColors palette) {
    switch (this) {
      case BBCBrandGradient.mysticBlue:
        return palette.mysticBlue;
      case BBCBrandGradient.innovationBlue:
        return palette.brandBlue;
      case BBCBrandGradient.victoryGreen:
        return palette.victoryDarkGreen;
      case BBCBrandGradient.inspirationalPurple:
      case BBCBrandGradient.sunrise:
        return palette.brandMagenta;
      case BBCBrandGradient.editorial:
        return palette.brandPrimary;
    }
  }

  static BBCBrandGradient forCourseId(int id) {
    return _coursePool[id.abs() % _coursePool.length];
  }
}

/// Institutional typography built on bundled SIL-OFL `TitilliumWeb` faces.
abstract final class BbcTypography {
  static const String fontFamily = 'TitilliumWeb';

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static const TextStyle heroScore = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.12,
    letterSpacing: -0.5,
    fontFeatures: _tabular,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.3,
  );

  static const TextStyle pageTitle = screenTitle;

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );

  static const TextStyle captionBold = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  static const TextStyle micro = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: 0.2,
  );

  static const TextStyle badge = micro;

  static const TextStyle controlLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static const TextStyle metricValue = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.2,
    fontFeatures: _tabular,
  );

  static const TextStyle metricLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
    fontFeatures: _tabular,
  );

  static const TextStyle gradePill = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.2,
    fontFeatures: _tabular,
  );

  /// Applies tabular monospaced figures for Swiss numeric alignment.
  static TextStyle tabular(TextStyle style) {
    return style.copyWith(fontFeatures: _tabular);
  }
}

/// Reusable Material 3 editorial button styles.
abstract final class BbcButtonStyles {
  static ButtonStyle primary(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = BbcTheme._contrastOn(c.primaryButton);
    return FilledButton.styleFrom(
      backgroundColor: c.primaryButton,
      foregroundColor: foreground,
      disabledBackgroundColor: c.primaryButton.withValues(alpha: 0.45),
      disabledForegroundColor: foreground.withValues(alpha: 0.75),
      side: isDark
          ? BorderSide(
              color: Colors.white.withValues(alpha: 0.12),
              width: BbcBorder.hairline,
            )
          : BorderSide.none,
      textStyle: BbcTypography.controlLabel,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.lg,
        vertical: 13,
      ),
      minimumSize: const Size(0, 44),
      elevation: 0,
    );
  }

  /// Compact primary purple pill button for AppBar actions like "Fertig".
  static ButtonStyle compactPrimary(BuildContext context) {
    final c = context.bbcColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = BbcTheme._contrastOn(c.primaryButton);
    return FilledButton.styleFrom(
      backgroundColor: c.primaryButton,
      foregroundColor: foreground,
      disabledBackgroundColor: c.primaryButton.withValues(alpha: 0.45),
      disabledForegroundColor: foreground.withValues(alpha: 0.75),
      side: isDark
          ? BorderSide(
              color: Colors.white.withValues(alpha: 0.12),
              width: BbcBorder.hairline,
            )
          : BorderSide.none,
      textStyle: BbcTypography.captionBold,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: 7,
      ),
      minimumSize: const Size(0, 34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      elevation: 0,
    );
  }

  /// Compact neutral non-red secondary / logout button style.
  static ButtonStyle secondary(BuildContext context) {
    final c = context.bbcColors;
    return OutlinedButton.styleFrom(
      backgroundColor: c.surface,
      foregroundColor: c.inkPrimary,
      side: BorderSide(color: c.hairline, width: BbcBorder.hairline),
      textStyle: BbcTypography.controlLabel,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.lg,
        vertical: 12,
      ),
      minimumSize: const Size(0, 42),
    );
  }

  /// Compact neutral pill button for secondary actions like logout or reset.
  static ButtonStyle compactNeutral(BuildContext context) {
    final c = context.bbcColors;
    return OutlinedButton.styleFrom(
      backgroundColor: c.surface,
      foregroundColor: c.inkPrimary,
      side: BorderSide(color: c.hairline, width: BbcBorder.hairline),
      textStyle: BbcTypography.captionBold,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.sm,
        vertical: 7,
      ),
      minimumSize: const Size(0, 32),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// Full-width pill CTA button using the official BBC editorial gradient (`#302683 -> #AF1280`).
class BbcGradientButton extends StatelessWidget {
  const BbcGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.gradient = BBCBrandGradient.editorial,
    this.icon,
    this.isDestructive = false,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final BBCBrandGradient gradient;
  final IconData? icon;
  final bool isDestructive;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final enabled = onPressed != null;

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: isDestructive ? c.critical : null,
          gradient: isDestructive ? null : gradient.linearGradient,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            customBorder: const StadiumBorder(),
            child: Container(
              width: expand ? double.infinity : null,
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.lg,
                vertical: 13,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: Colors.white),
                    const SizedBox(width: BbcSpacing.xs),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BbcTypography.controlLabel.copyWith(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Material 3 + Cupertino-adaptive theme factory for BbcStudent.
abstract final class BbcTheme {
  static ThemeData light({
    AppSurfaceStyle surfaceStyle = AppSurfaceStyle.material,
  }) =>
      _build(
        BbcColors.resolve(
          Brightness.light,
          surfaceStyle: surfaceStyle,
        ),
        Brightness.light,
      );

  static ThemeData dark({
    AppSurfaceStyle surfaceStyle = AppSurfaceStyle.material,
  }) =>
      _build(
        BbcColors.resolve(
          Brightness.dark,
          surfaceStyle: surfaceStyle,
        ),
        Brightness.dark,
      );

  static Color _contrastOn(Color background) {
    const darkInk = Color(0xFF11131A);
    final bgLum = background.computeLuminance();
    final darkRatio = (bgLum + 0.05) / (darkInk.computeLuminance() + 0.05);
    final whiteRatio = (1.0 + 0.05) / (bgLum + 0.05);
    return darkRatio >= whiteRatio ? darkInk : Colors.white;
  }

  static ThemeData _build(BbcColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final onPrimary = _contrastOn(c.brandPrimary);
    final onSecondary = _contrastOn(c.brandBlue);
    final onTertiary = _contrastOn(c.brandMagenta);
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.brandPrimary,
      onPrimary: onPrimary,
      primaryContainer: c.brandPrimary.withValues(alpha: isDark ? 0.24 : 0.12),
      onPrimaryContainer: isDark ? c.inkPrimary : c.brandPrimary,
      secondary: c.brandBlue,
      onSecondary: onSecondary,
      secondaryContainer: c.brandBlue.withValues(alpha: isDark ? 0.22 : 0.12),
      onSecondaryContainer: isDark ? c.inkPrimary : c.brandBlue,
      tertiary: c.brandMagenta,
      onTertiary: onTertiary,
      tertiaryContainer: c.brandMagenta.withValues(alpha: isDark ? 0.22 : 0.12),
      onTertiaryContainer: isDark ? c.inkPrimary : c.brandMagenta,
      error: c.critical,
      onError: Colors.white,
      errorContainer: c.critical.withValues(alpha: isDark ? 0.22 : 0.10),
      onErrorContainer: c.critical,
      surface: c.surface,
      onSurface: c.inkPrimary,
      onSurfaceVariant: c.inkSecondary,
      outline: c.hairline,
      outlineVariant: c.hairline,
      surfaceContainerLowest: c.canvas,
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surfaceSubtle,
      surfaceContainerHighest: c.surfaceSubtle,
      shadow: Colors.black,
      scrim: Colors.black54,
      inverseSurface: c.inkPrimary,
      onInverseSurface: c.canvas,
      inversePrimary: c.brandPrimary,
    );

    final textTheme = TextTheme(
      displaySmall: BbcTypography.heroScore.copyWith(color: c.inkPrimary),
      headlineMedium: BbcTypography.screenTitle.copyWith(color: c.inkPrimary),
      headlineSmall: BbcTypography.metricLarge.copyWith(color: c.inkPrimary),
      titleLarge: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
      titleMedium: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
      titleSmall: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
      bodyLarge: BbcTypography.body.copyWith(color: c.inkPrimary),
      bodyMedium: BbcTypography.body.copyWith(color: c.inkPrimary),
      bodySmall: BbcTypography.caption.copyWith(color: c.inkSecondary),
      labelLarge: BbcTypography.controlLabel.copyWith(color: c.inkPrimary),
      labelMedium: BbcTypography.captionBold.copyWith(color: c.inkSecondary),
      labelSmall: BbcTypography.micro.copyWith(color: c.inkTertiary),
    );

    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(BbcRadius.container),
      side: BorderSide(
        color: c.isLiquidGlass ? c.glassBorder : c.hairline,
        width: BbcBorder.hairline,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: BbcTypography.fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.isLiquidGlass ? Colors.transparent : c.canvas,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: c.isLiquidGlass ? Colors.transparent : c.canvas,
        foregroundColor: c.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
        iconTheme: IconThemeData(color: c.brandPrimary, size: 22),
        actionsIconTheme: IconThemeData(color: c.brandPrimary, size: 22),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.isLiquidGlass ? Colors.transparent : c.canvas,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.brandPrimary.withValues(alpha: isDark ? 0.24 : 0.12),
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return BbcTypography.micro.copyWith(
            color: selected ? c.brandPrimary : c.inkSecondary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? c.brandPrimary : c.inkSecondary,
            size: 22,
          );
        }),
      ),
      cardTheme: CardThemeData(
        color: c.isLiquidGlass ? c.glassSurface : c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: cardShape,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(
        color: c.hairline,
        thickness: BbcBorder.hairline,
        space: BbcBorder.hairline,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primaryButton,
          foregroundColor: _contrastOn(c.primaryButton),
          side: isDark
              ? BorderSide(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: BbcBorder.hairline,
                )
              : BorderSide.none,
          textStyle: BbcTypography.controlLabel,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.lg,
            vertical: 13,
          ),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: c.surface,
          foregroundColor: c.inkPrimary,
          side: BorderSide(color: c.hairline, width: BbcBorder.hairline),
          textStyle: BbcTypography.controlLabel,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(
            horizontal: BbcSpacing.md,
            vertical: 11,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? c.inkPrimary : c.brandPrimary,
          textStyle: BbcTypography.controlLabel,
          shape: const StadiumBorder(),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return isDark ? const Color(0xFF282828) : const Color(0xFFE4E4E8);
            }
            return isDark ? const Color(0xFF141414) : c.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return c.inkPrimary;
            }
            return c.inkSecondary;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.22)
                    : c.inkTertiary.withValues(alpha: 0.35),
                width: BbcBorder.hairline,
              );
            }
            return BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : c.hairline,
              width: BbcBorder.hairline,
            );
          }),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(BbcRadius.control),
            ),
          ),
          textStyle: const WidgetStatePropertyAll(BbcTypography.captionBold),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceSubtle,
        selectedColor: c.primaryButton,
        labelStyle: BbcTypography.captionBold.copyWith(color: c.inkPrimary),
        secondaryLabelStyle: BbcTypography.captionBold.copyWith(
          color: _contrastOn(c.primaryButton),
        ),
        side: BorderSide(color: c.hairline, width: BbcBorder.hairline),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceSubtle,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: BbcSpacing.md,
          vertical: BbcSpacing.sm,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BbcRadius.control),
          borderSide: BorderSide(color: c.hairline, width: BbcBorder.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BbcRadius.control),
          borderSide: BorderSide(color: c.hairline, width: BbcBorder.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(BbcRadius.control),
          borderSide: BorderSide(color: c.brandPrimary, width: 1.5),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(),
      extensions: [c],
    );
  }
}
