import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Institutional setup sheet allowing independent connection to BBCAG Extranet and BBCAG Moodle.
class ConnectionSetupSheet extends StatefulWidget {
  const ConnectionSetupSheet({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<ConnectionSetupSheet> createState() => _ConnectionSetupSheetState();
}

class _ConnectionSetupSheetState extends State<ConnectionSetupSheet> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _showLocalMoodleForm = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final c = context.bbcColors;
        final l10n = L10n(widget.store.preferences.language);
        final isDe = widget.store.preferences.language == AppLanguage.german;

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            centerTitle: true,
            automaticallyImplyLeading: false,
            title: Text(l10n.navConnectAccounts),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: BbcSpacing.sm),
                child: FilledButton(
                  style: BbcButtonStyles.compactPrimary(context),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(l10n.done),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(BbcSpacing.md),
            children: [
              Text(
                l10n.connectSubtitle,
                style: BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: BbcSpacing.md),
              _buildExtranetCard(context, c, l10n, isDe),
              const SizedBox(height: BbcSpacing.md),
              _buildMoodleCard(context, c, l10n, isDe),
              const SizedBox(height: BbcSpacing.xl),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExtranetCard(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final state = widget.store.extranetConnection;
    final isConnecting = state.kind == PlatformConnectionKind.connecting;

    return BbcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(Icons.account_balance_outlined, c.brandBlue),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDe ? 'Bbc Extranet' : 'BBCAG Extranet',
                      style: BbcTypography.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    Text(
                      l10n.extranetSubtitle,
                      style: BbcTypography.caption.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BbcSpacing.xs),
              _ConnectionStatusBadge(state: state, l10n: l10n),
            ],
          ),
          if (state.kind == PlatformConnectionKind.error &&
              (state.errorMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: BbcSpacing.sm),
            StatusBanner(
              severity: StatusSeverity.error,
              message: state.errorMessage!,
            ),
          ] else if (state.kind == PlatformConnectionKind.sessionExpired) ...[
            const SizedBox(height: BbcSpacing.sm),
            StatusBanner(
              severity: StatusSeverity.warning,
              message: l10n.sessionExpiredMessage,
            ),
          ],
          const SizedBox(height: BbcSpacing.md),
          if (state.isConnected)
            Wrap(
              spacing: BbcSpacing.xs,
              runSpacing: BbcSpacing.xs,
              children: [
                OutlinedButton(
                  onPressed: () => widget.store.beginExtranetSignIn(),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.reconnect),
                ),
                OutlinedButton(
                  onPressed: () => widget.store.logoutExtranet(),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.signOut),
                ),
              ],
            )
          else
            FilledButton(
              onPressed: isConnecting
                  ? null
                  : () => widget.store.beginExtranetSignIn(),
              style: BbcButtonStyles.primary(context),
              child: Text(
                isConnecting ? l10n.openingExtranetLogin : l10n.signInExtranet,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMoodleCard(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
  ) {
    final state = widget.store.moodleConnection;
    final isConnecting = state.kind == PlatformConnectionKind.connecting;

    return BbcCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(Icons.menu_book_outlined, c.brandMagenta),
              const SizedBox(width: BbcSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isDe ? 'Bbc Moodle' : 'BBCAG Moodle',
                      style: BbcTypography.sectionTitle.copyWith(
                        color: c.inkPrimary,
                      ),
                    ),
                    Text(
                      l10n.moodleSubtitle,
                      style: BbcTypography.caption.copyWith(
                        color: c.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BbcSpacing.xs),
              _ConnectionStatusBadge(state: state, l10n: l10n),
            ],
          ),
          if (state.kind == PlatformConnectionKind.error &&
              (state.errorMessage ?? '').isNotEmpty) ...[
            const SizedBox(height: BbcSpacing.sm),
            StatusBanner(
              severity: StatusSeverity.error,
              message: state.errorMessage!,
            ),
          ] else if (state.kind == PlatformConnectionKind.sessionExpired) ...[
            const SizedBox(height: BbcSpacing.sm),
            StatusBanner(
              severity: StatusSeverity.warning,
              message: l10n.sessionExpiredMessage,
            ),
          ],
          const SizedBox(height: BbcSpacing.md),
          if (state.isConnected)
            Wrap(
              spacing: BbcSpacing.xs,
              runSpacing: BbcSpacing.xs,
              children: [
                OutlinedButton(
                  onPressed: () => widget.store.beginMoodleSSOSignIn(),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.reconnect),
                ),
                OutlinedButton(
                  onPressed: () => widget.store.logoutMoodle(),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(l10n.signOut),
                ),
              ],
            )
          else ...[
            FilledButton(
              onPressed: isConnecting
                  ? null
                  : () => widget.store.beginMoodleSSOSignIn(),
              style: BbcButtonStyles.primary(context),
              child: Text(
                isConnecting ? l10n.connectingMoodle : l10n.signInMoodleSSO,
              ),
            ),
            const SizedBox(height: BbcSpacing.sm),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: BbcSpacing.xs),
                initiallyExpanded: _showLocalMoodleForm,
                onExpansionChanged: (v) =>
                    setState(() => _showLocalMoodleForm = v),
                title: Text(
                  l10n.moodleLocalDisclosure,
                  style: BbcTypography.captionBold.copyWith(
                    color: c.inkSecondary,
                  ),
                ),
                children: [
                  Text(
                    l10n.moodleLocalCredsHint,
                    style: BbcTypography.caption.copyWith(
                      color: c.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: BbcSpacing.xs),
                  TextField(
                    controller: _usernameController,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: l10n.usernamePlaceholder,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: BbcSpacing.xs),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: l10n.passwordPlaceholder,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: BbcSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: isConnecting ||
                              _usernameController.text.trim().isEmpty ||
                              _passwordController.text.isEmpty
                          ? null
                          : () {
                              final user = _usernameController.text.trim();
                              final pass = _passwordController.text;
                              _passwordController.clear();
                              widget.store.signInMoodleWithCredentials(
                                username: user,
                                password: pass,
                              );
                            },
                      style: BbcButtonStyles.secondary(context),
                      child: Text(l10n.signInWithCredentials),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _iconTile(IconData icon, Color tint) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 18, color: tint),
    );
  }
}

class _ConnectionStatusBadge extends StatelessWidget {
  const _ConnectionStatusBadge({
    required this.state,
    required this.l10n,
  });

  final PlatformConnectionState state;
  final L10n l10n;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    switch (state.kind) {
      case PlatformConnectionKind.connected:
        return SourceBadge(
          label: (state.accountLabel ?? '').isNotEmpty
              ? state.accountLabel!
              : l10n.connected,
          color: c.positive,
        );
      case PlatformConnectionKind.connecting:
        return SourceBadge(label: l10n.connecting, color: c.brandBlue);
      case PlatformConnectionKind.sessionExpired:
        return SourceBadge(label: l10n.expired, color: c.warning);
      case PlatformConnectionKind.error:
        return SourceBadge(label: l10n.errorLabel, color: c.critical);
      case PlatformConnectionKind.disconnected:
        return SourceBadge(label: l10n.notConnected, color: c.inkTertiary);
    }
  }
}
