import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';
import 'bbc_card.dart';

/// Restrained empty, unconnected, or error state container.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionTitle,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionTitle;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return BbcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: BorderRadius.circular(BbcRadius.small),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 17,
                  color: c.brandPrimary,
                ),
              ),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: BbcTypography.sectionTitle.copyWith(
                    color: c.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: BbcSpacing.sm),
          Text(
            message,
            style: BbcTypography.body.copyWith(color: c.inkSecondary),
          ),
          if (actionTitle != null && onAction != null) ...[
            const SizedBox(height: BbcSpacing.sm),
            BbcGradientButton(
              label: actionTitle!,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
