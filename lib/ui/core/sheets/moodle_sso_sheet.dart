import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../ui_core.dart';
import 'tam_login_and_sync_sheet.dart';

/// Interactive Moodle Mobile SSO (Office 365 OIDC) WebView sheet.
/// Uses the shared default WebView profile so Office 365 OIDC cookies persist.
class MoodleSSOSheet extends StatefulWidget {
  const MoodleSSOSheet({
    super.key,
    required this.store,
    this.request,
  });

  final AppStore store;
  final MoodleLaunchRequest? request;

  @override
  State<MoodleSSOSheet> createState() => _MoodleSSOSheetState();
}

class _MoodleSSOSheetState extends State<MoodleSSOSheet> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  final GlobalKey<LocalAutoLoginBarState> _autoLoginKey =
      GlobalKey<LocalAutoLoginBarState>();

  bool _isLoading = true;
  bool _resumedAfterLogin = false;
  bool _didComplete = false;
  String? _loadError;

  MoodleLaunchRequest? get _effectiveRequest =>
      widget.request ?? widget.store.activeMoodleLaunchRequest;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleInterceptedUrl(IsolatedInterceptedUrl event) {
    if (_didComplete) return;
    final scheme = event.scheme.toLowerCase();
    if (scheme == MoodleAuthService.urlScheme || scheme == 'moodlemobile') {
      _completeWithRawUrl(event.url);
    }
  }

  Future<void> _handlePageFinished(String rawUrl) async {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
    if (_didComplete) return;

    final req = _effectiveRequest;
    final uri = Uri.tryParse(rawUrl);

    if (req != null && uri != null && uri.host == req.url.host) {
      if (!_resumedAfterLogin &&
          (uri.path == '/my/' || uri.path == '/my' || uri.path == '/')) {
        _resumedAfterLogin = true;
        await _resumeLaunch();
        return;
      }

      if (uri.path.endsWith('/admin/tool/mobile/launch.php')) {
        try {
          final rawValue = await _controller.evaluateJavascript(
            "document.querySelector('#launchapp')?.href ?? null",
          );
          if (!mounted || _didComplete || rawValue == null) return;

          final decoded = _decodeJsStringResult(rawValue);
          if (decoded != null && decoded.isNotEmpty) {
            final lower = decoded.toLowerCase();
            if (lower.startsWith('${MoodleAuthService.urlScheme}://') ||
                lower.startsWith('moodlemobile://')) {
              _completeWithRawUrl(decoded);
              return;
            }
          }
        } catch (_) {
          // Ignore transient JS evaluation errors during redirects.
        }
      }
    }

    await _autoLoginKey.currentState?.triggerAutofill(autoSubmit: true);
  }

  String? _decodeJsStringResult(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
      return null;
    }
    if (trimmed.startsWith('"')) {
      try {
        final parsed = jsonDecode(trimmed);
        return parsed is String ? parsed : null;
      } catch (_) {
        return null;
      }
    }
    return trimmed;
  }

  void _completeWithRawUrl(String rawCallbackUrl) {
    if (_didComplete) return;
    _didComplete = true;
    unawaited(widget.store.completeMoodleSSOCallbackUrl(rawCallbackUrl));
  }

  Future<void> _resumeLaunch() async {
    final req = _effectiveRequest;
    if (req == null || !_controller.isAttached) return;
    setState(() {
      _loadError = null;
      _isLoading = true;
    });
    await _controller.loadUrl(req.url.toString());
  }

  void _cancel() {
    if (_didComplete) return;
    _didComplete = true;
    unawaited(widget.store.cancelMoodleSSOSignIn());
  }

  Future<void> _openInExternalBrowser() async {
    final req = _effectiveRequest;
    if (req == null) return;
    final launched = await widget.store.openMoodleSSOInExternalBrowser(
      request: req,
    );
    if (!launched && widget.store.container.enablePlatformChannels) {
      try {
        await launchUrl(req.url, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final req = _effectiveRequest;
    final continueLabel = isDe ? 'Weiter' : 'Continue';
    final openInBrowserLabel = isDe ? 'Im Browser öffnen' : 'Open in Browser';
    final bannerText = isDe
        ? 'Anmeldung über Microsoft 365 / Moodle SSO'
        : 'Sign in via Microsoft 365 / Moodle SSO';
    final guidance = isDe
        ? 'Melde dich mit Microsoft 365 an. Falls die App nicht automatisch startet, tippe oben rechts auf Weiter.'
        : 'Sign in with Microsoft 365. If the app does not return automatically, tap Continue above.';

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
          title: const Text('Moodle'),
          actions: [
            TextButton(
              onPressed: req == null ? null : _resumeLaunch,
              child: Text(continueLabel),
            ),
          ],
        ),
        body: req == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(BbcSpacing.lg),
                  child: StatusBanner(
                    severity: StatusSeverity.error,
                    message: const MoodleAuthError.invalidLaunchURL()
                        .errorDescription,
                  ),
                ),
              )
            : Column(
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
                              label: 'Moodle',
                              color: c.brandMagenta,
                              outlined: true,
                            ),
                            const SizedBox(width: BbcSpacing.xs),
                            Expanded(
                              child: Text(
                                bannerText,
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
                                  color: c.brandMagenta,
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
                        const SizedBox(height: BbcSpacing.xs),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _openInExternalBrowser,
                            style: BbcButtonStyles.compactNeutral(context),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: Text(openInBrowserLabel),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isLoading)
                    LinearProgressIndicator(
                      minHeight: 2,
                      color: c.brandMagenta,
                      backgroundColor: c.surfaceSubtle,
                    )
                  else
                    const HairlineDivider(),
                  LocalAutoLoginBar(
                    key: _autoLoginKey,
                    store: widget.store,
                    serviceKind: LoginServiceKind.moodle,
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
                        onAction: _resumeLaunch,
                      ),
                    ),
                  Expanded(
                    child: IsolatedWebView(
                      controller: _controller,
                      initialUrl: req.url.toString(),
                      interceptSchemes: const [
                        MoodleAuthService.urlScheme,
                        'moodlemobile',
                      ],
                      onPageStarted: (_) {
                        if (!mounted) return;
                        setState(() {
                          _isLoading = true;
                          _loadError = null;
                        });
                      },
                      onPageFinished: _handlePageFinished,
                      onInterceptedUrl: _handleInterceptedUrl,
                      onWebResourceError: (error) {
                        if (!mounted || _didComplete) return;
                        if (error.errorCode == -999 ||
                            error.errorCode == 102) {
                          return;
                        }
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
