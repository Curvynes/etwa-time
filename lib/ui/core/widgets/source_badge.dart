import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Quiet Swiss typographic origin marker (dot + label, with optional icon).
class SourceBadge extends StatelessWidget {
  const SourceBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.outlined = false,
  });

  factory SourceBadge.live({
    Key? key,
    String label = 'Live',
    required BbcColors colors,
    IconData? icon,
  }) {
    return SourceBadge(
      key: key,
      label: label,
      color: colors.positive,
      icon: icon,
    );
  }

  factory SourceBadge.cached({
    Key? key,
    String label = 'Cached',
    required BbcColors colors,
    IconData? icon,
  }) {
    return SourceBadge(
      key: key,
      label: label,
      color: colors.warning,
      icon: icon,
    );
  }

  final String label;
  final Color color;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
        ] else ...[
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
        ],
        Text(
          label,
          style: BbcTypography.micro.copyWith(
            color: outlined ? color : c.inkSecondary,
          ),
        ),
      ],
    );

    if (!outlined) return content;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.08),
        shape: StadiumBorder(
          side: BorderSide(
            color: color.withValues(alpha: 0.24),
            width: BbcBorder.hairline,
          ),
        ),
      ),
      child: content,
    );
  }
}
