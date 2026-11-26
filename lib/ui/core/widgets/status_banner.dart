import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Severity levels for [StatusBanner].
enum StatusSeverity {
  info,
  warning,
  error;

  Color accent(BbcColors colors) {
    switch (this) {
      case StatusSeverity.info:
        return colors.info;
      case StatusSeverity.warning:
        return colors.warning;
      case StatusSeverity.error:
        return colors.critical;
    }
  }

  IconData get defaultIcon {
    switch (this) {
      case StatusSeverity.info:
        return Icons.schedule_outlined;
      case StatusSeverity.warning:
        return Icons.wifi_off_rounded;
      case StatusSeverity.error:
        return Icons.warning_amber_rounded;
    }
  }
}

/// Inline status strip communicating offline mode, cached data timestamps, or sync errors.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.severity,
    required this.message,
    this.icon,
    this.actionTitle,
    this.onAction,
  });

  final StatusSeverity severity;
  final String message;
  final IconData? icon;
  final String? actionTitle;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final accent = severity.accent(c);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.sm,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(BbcRadius.control),
        border: Border.all(
          color: accent.withValues(alpha: 0.24),
          width: BbcBorder.hairline,
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon ?? severity.defaultIcon,
            size: 16,
            color: accent,
          ),
          const SizedBox(width: BbcSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: BbcTypography.caption.copyWith(color: c.inkPrimary),
            ),
          ),
          if (actionTitle != null && onAction != null) ...[
            const SizedBox(width: BbcSpacing.xs),
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.xs,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                actionTitle!,
                style: BbcTypography.captionBold.copyWith(color: accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
