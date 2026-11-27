import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../widgets/bbc_card.dart';
import '../widgets/hairline_divider.dart';
import '../theme/bbc_theme.dart';

/// Matte Swiss-editorial modal displaying release notes & install actions for an [AppUpdateRelease].
class UpdateChangelogSheet extends StatelessWidget {
  const UpdateChangelogSheet({
    super.key,
    required this.store,
    required this.release,
  });

  final AppStore store;
  final AppUpdateRelease release;

  static Future<void> show(
    BuildContext context, {
    required AppStore store,
    required AppUpdateRelease release,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => UpdateChangelogSheet(store: store, release: release),
    );
  }

  String? _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) return null;
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(store.preferences.language);
    final entries = release.changelogLines;
    final sizeLabel = _formatSize(release.sizeBytes);

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(BbcRadius.container),
        ),
        border: Border(
          top: BorderSide(color: c.hairline, width: BbcBorder.hairline),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            BbcSpacing.md,
            BbcSpacing.sm,
            BbcSpacing.md,
            BbcSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: BbcSpacing.sm),
                  decoration: BoxDecoration(
                    color: c.hairline,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Etwa Time v${release.version}',
                          style: BbcTypography.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            '${AppVersion.versionName} -> ${release.version}',
                            if (sizeLabel != null) sizeLabel,
                          ].join(' · '),
                          style: BbcTypography.tabular(
                            BbcTypography.caption.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: BbcButtonStyles.compactPrimary(context),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.done),
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.md),
              Text(
                l10n.changelogTitle,
                style: BbcTypography.captionBold.copyWith(
                  color: c.inkSecondary,
                ),
              ),
              const SizedBox(height: BbcSpacing.xs),
              Flexible(
                child: SingleChildScrollView(
                  child: BbcCard(
                    padding: const EdgeInsets.all(BbcSpacing.md),
                    child: entries.isEmpty
                        ? Text(
                            l10n.changelogEmptyMessage,
                            style: BbcTypography.body.copyWith(
                              color: c.inkSecondary,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < entries.length; i++) ...[
                                if (i > 0)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: BbcSpacing.xs,
                                    ),
                                    child: HairlineDivider(),
                                  ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 7),
                                      child: Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: c.brandPrimary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: BbcSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        entries[i],
                                        style: BbcTypography.body.copyWith(
                                          color: c.inkPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: BbcSpacing.md),
              Wrap(
                spacing: BbcSpacing.xs,
                runSpacing: BbcSpacing.xs,
                children: [
                  FilledButton.icon(
                    style: BbcButtonStyles.primary(context),
                    onPressed: store.isDownloadingAppUpdate
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            unawaited(store.downloadAndInstallAppUpdate());
                          },
                    icon: const Icon(Icons.system_update_rounded, size: 18),
                    label: Text(l10n.installUpdateLabel),
                  ),
                  if (release.releasePageUrl != null)
                    OutlinedButton.icon(
                      style: BbcButtonStyles.secondary(context),
                      onPressed: () {
                        if (!store.container.enablePlatformChannels) return;
                        unawaited(
                          launchUrl(
                            release.releasePageUrl!,
                            mode: LaunchMode.externalApplication,
                          ),
                        );
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(l10n.openReleaseOnGithubLabel),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
