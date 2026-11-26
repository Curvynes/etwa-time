import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Consistent editorial section header combining heading, optional subtitle, and trailing widget.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    final headingColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
        ],
      ],
    );

    if (trailing == null) {
      return Padding(
        padding: padding,
        child: headingColumn,
      );
    }

    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final shouldStack = maxWidth.isFinite &&
              _measureTitleWidth(context, c) > maxWidth * 0.64;

          if (shouldStack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                headingColumn,
                const SizedBox(height: BbcSpacing.xxs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: trailing!,
                ),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: headingColumn),
              const SizedBox(width: BbcSpacing.xs),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth.isFinite ? maxWidth * 0.48 : double.infinity,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  child: trailing!,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  double _measureTitleWidth(BuildContext context, BbcColors c) {
    final painter = TextPainter(
      text: TextSpan(
        text: title,
        style: BbcTypography.sectionTitle.copyWith(color: c.inkPrimary),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }
}
