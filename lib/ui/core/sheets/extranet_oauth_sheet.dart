import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../ui_core.dart';
import 'tam_login_and_sync_sheet.dart';

/// Shared Extranet OAuth 2.0 + PKCE presentation sheet capturing only the final
/// redirect to `extranet.bbcag.ch` (`?code=` or `?error=`).
class ExtranetOAuthSheet extends StatefulWidget {
  const ExtranetOAuthSheet({
    super.key,
    required this.store,
    required this.request,
  });

  final AppStore store;
  final ExtranetAuthorizationRequest request;

  @override
  State<ExtranetOAuthSheet> createState() => _ExtranetOAuthSheetState();
}

class _ExtranetOAuthSheetState extends State<ExtranetOAuthSheet> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  final GlobalKey<LocalAutoLoginBarState> _autoLoginKey =
      GlobalKey<LocalAutoLoginBarState>();

  bool _isLoading = true;
  bool _didComplete = false;
  String? _loadError;

  String get _expectedHost {
    final host = Uri.tryParse(widget.request.redirectURI)?.host;
    return (host != null && host.isNotEmpty) ? host : 'extranet.bbcag.ch';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleIntercepted(IsolatedInterceptedUrl event) {
    if (_didComplete) return;
    final uri = Uri.tryParse(event.url);
    if (uri == null) return;
    if (uri.host.toLowerCase() != _expectedHost.toLowerCase()) return;

    final params = uri.queryParameters;
    final err = params['error'];
    if (err != null && err.isNotEmpty) {
      _didComplete = true;
      final description = params['error_description'] ?? err;
      unawaited(
        widget.store.handleExtranetOAuthCallback(
          error: ExtranetAuthError.authorizationRejected(description),
          request: widget.request,
        ),
      );
      return;
    }

    final code = params['code'];
    if (code != null && code.isNotEmpty) {
      _didComplete = true;
      unawaited(
        widget.store.handleExtranetOAuthCallback(
          code: code,
          state: params['state'],
          request: widget.request,
        ),
      );
    }
  }

  Future<void> _retry() async {
    setState(() {
      _loadError = null;
      _isLoading = true;
    });
    if (_controller.isAttached) {
      await _controller.loadUrl(widget.request.url.toString());
    }
  }

  void _cancel() {
    if (_didComplete) return;
    _didComplete = true;
    unawaited(widget.store.cancelExtranetSignIn());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final subtitle = isDe
        ? 'Anmeldung über offizielles Bbc-Extranet OAuth'
        : 'Sign in via official BBCAG Extranet OAuth';
    final guidance = isDe
        ? 'Melde dich mit deinem Bbc-Konto an. Nach erfolgreicher Anmeldung wirst du automatisch zurückgeleitet.'
        : 'Sign in with your BBCAG account. You will be redirected back automatically once signed in.';

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_didComplete) {
          _cancel();
        }
      },
      child: Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(
          centerTitle: true,
          leadingWidth: 96,
          leading: TextButton(
            onPressed: _cancel,
            child: Text(
              l10n.cancel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          title: const Text('BBCAG Extranet'),
          actions: [
            IconButton(
              onPressed: _retry,
              tooltip: l10n.retry,
              icon: const Icon(Icons.refresh_rounded, size: 21),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              color: c.surfaceSubtle,
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      SourceBadge(
                        label: 'Extranet',
                        color: c.brandBlue,
                        outlined: true,
                      ),
                      const SizedBox(width: BbcSpacing.xs),
                      Expanded(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BbcTypography.caption.copyWith(
                            color: c.inkSecondary,
                          ),
                        ),
                      ),
                      if (_isLoading) ...[
                        const SizedBox(width: BbcSpacing.xs),
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: c.brandBlue,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    guidance,
                    style: BbcTypography.micro.copyWith(
                      color: c.inkSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (_isLoading)
              LinearProgressIndicator(
                minHeight: 2,
                color: c.brandBlue,
                backgroundColor: c.surfaceSubtle,
              )
            else
              const HairlineDivider(),
            LocalAutoLoginBar(
              key: _autoLoginKey,
              store: widget.store,
              serviceKind: LoginServiceKind.extranet,
              webViewController: _controller,
            ),
            const HairlineDivider(),
            if (_loadError != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.xs,
                ),
                child: StatusBanner(
                  severity: StatusSeverity.error,
                  message: _loadError!,
                  actionTitle: l10n.retry,
                  onAction: _retry,
                ),
              ),
            Expanded(
              child: IsolatedWebView(
                controller: _controller,
                profileName: 'extranet',
                initialUrl: widget.request.url.toString(),
                interceptHost: _expectedHost,
                onPageStarted: (_) {
                  if (!mounted) return;
                  setState(() {
                    _isLoading = true;
                    _loadError = null;
                  });
                },
                onPageFinished: (_) {
                  if (!mounted) return;
                  setState(() {
                    _isLoading = false;
                  });
                  if (!_didComplete) {
                    unawaited(
                      _autoLoginKey.currentState
                          ?.triggerAutofill(autoSubmit: true),
                    );
                  }
                },
                onInterceptedUrl: _handleIntercepted,
                onWebResourceError: (error) {
                  if (!mounted || _didComplete) return;
                  if (error.errorCode == -999 || error.errorCode == 102) return;
                  setState(() {
                    _isLoading = false;
                    _loadError = error.description;
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
