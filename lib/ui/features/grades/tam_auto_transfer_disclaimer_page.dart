import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../core/ui_core.dart';

/// Full-screen disclaimer route shown before enabling automatic TAM -> Extranet grade transfer.
/// Makes explicit that the developer neither condones any outcome nor assumes liability if anything breaks.
class TamAutoTransferDisclaimerPage extends StatefulWidget {
  const TamAutoTransferDisclaimerPage({
    super.key,
    required this.store,
  });

  final AppStore store;

  static Future<bool> show(
    BuildContext context, {
    required AppStore store,
  }) async {
    final accepted = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => TamAutoTransferDisclaimerPage(store: store),
      ),
    );
    return accepted == true;
  }

  @override
  State<TamAutoTransferDisclaimerPage> createState() =>
      _TamAutoTransferDisclaimerPageState();
}

class _TamAutoTransferDisclaimerPageState
    extends State<TamAutoTransferDisclaimerPage> {
  bool _acknowledged = false;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          l10n.tamAutoTransferDisclaimerTitle,
          style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
        ),
        leading: IconButton(
          tooltip: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.close_rounded),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(BbcSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StatusBanner(
                    severity: StatusSeverity.warning,
                    message: l10n.tamAutoTransferDisclaimerLead,
                  ),
                  const SizedBox(height: BbcSpacing.md),
                  BbcCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        _DisclaimerPointRow(
                          icon: Icons.gavel_rounded,
                          iconColor: c.warning,
                          title: l10n.tamAutoTransferDisclaimerPoint1Title,
                          body: l10n.tamAutoTransferDisclaimerPoint1Body,
                        ),
                        const HairlineDivider(),
                        _DisclaimerPointRow(
                          icon: Icons.warning_amber_rounded,
                          iconColor: c.critical,
                          title: l10n.tamAutoTransferDisclaimerPoint2Title,
                          body: l10n.tamAutoTransferDisclaimerPoint2Body,
                        ),
                        const HairlineDivider(),
                        _DisclaimerPointRow(
                          icon: Icons.fact_check_outlined,
                          iconColor: c.inkSecondary,
                          title: l10n.tamAutoTransferDisclaimerPoint3Title,
                          body: l10n.tamAutoTransferDisclaimerPoint3Body,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: BbcSpacing.md),
                  BbcCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: BbcSpacing.xs,
                      vertical: 2,
                    ),
                    child: CheckboxListTile(
                      value: _acknowledged,
                      activeColor: c.warning,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (v) => setState(() => _acknowledged = v == true),
                      title: Text(
                        l10n.tamAutoTransferDisclaimerAck,
                        style: BbcTypography.bodyMedium.copyWith(
                          color: c.inkPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                BbcSpacing.md,
                BbcSpacing.sm,
                BbcSpacing.md,
                BbcSpacing.md,
              ),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(
                  top: BorderSide(color: c.hairline, width: BbcBorder.hairline),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: BbcButtonStyles.secondary(context),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: BbcButtonStyles.primary(context),
                      onPressed: _acknowledged
                          ? () => Navigator.of(context).pop(true)
                          : null,
                      child: Text(l10n.tamAutoTransferDisclaimerEnableButton),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DisclaimerPointRow extends StatelessWidget {
  const _DisclaimerPointRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Padding(
      padding: const EdgeInsets.all(BbcSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(width: BbcSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: BbcTypography.bodyMedium.copyWith(color: c.inkPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: BbcTypography.body.copyWith(color: c.inkSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
