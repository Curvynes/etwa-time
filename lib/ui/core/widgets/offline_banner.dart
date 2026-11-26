import 'package:material_ui/material_ui.dart';

import 'status_banner.dart';

/// Compact offline status strip built on [StatusBanner] with optional sync timestamp & retry action.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    super.key,
    this.message = 'Offline - showing cached data',
    this.lastSyncedText,
    this.retryLabel,
    this.onRetry,
  });

  final String message;
  final String? lastSyncedText;
  final String? retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final fullMessage = (lastSyncedText != null && lastSyncedText!.isNotEmpty)
        ? '$message ($lastSyncedText)'
        : message;

    return StatusBanner(
      severity: StatusSeverity.warning,
      icon: Icons.wifi_off_rounded,
      message: fullMessage,
      actionTitle: retryLabel,
      onAction: onRetry,
    );
  }
}
