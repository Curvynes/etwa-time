import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/data.dart';
import '../ui_core.dart';

/// Clearly labeled web fallback sheet using the app's persistent WebView store
/// for areas without direct REST APIs (such as Extranet GradeBook or Moodle quizzes).
class AuthenticatedWebViewSheet extends StatefulWidget {
  const AuthenticatedWebViewSheet({
    super.key,
    required this.destination,
    required this.doneTitle,
    required this.retryTitle,
  });

  final WebFallbackDestination destination;
  final String doneTitle;
  final String retryTitle;

  @override
  State<AuthenticatedWebViewSheet> createState() =>
      _AuthenticatedWebViewSheetState();
}

class _AuthenticatedWebViewSheetState extends State<AuthenticatedWebViewSheet> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  late Uri _currentUrl;
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.destination.url;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Uri get _externalUrl {
    final scheme = _currentUrl.scheme.toLowerCase();
    return (scheme == 'https' || scheme == 'http')
        ? _currentUrl
        : widget.destination.url;
  }

  Future<void> _reload() async {
    setState(() {
      _loadError = null;
      _isLoading = true;
    });
    if (_controller.isAttached) {
      final current = await _controller.getCurrentUrl();
      if (!mounted) return;
      if (current == null || current.isEmpty) {
        await _controller.loadUrl(widget.destination.url.toString());
      } else {
        await _controller.reload();
      }
    }
  }

  Future<void> _openInExternalBrowser() async {
    await launchUrl(_externalUrl, mode: LaunchMode.externalApplication);
  }

  void _updateUrlIfSupported(String rawUrl) {
    final parsed = Uri.tryParse(rawUrl);
    if (parsed == null) return;
    final scheme = parsed.scheme.toLowerCase();
    if (scheme == 'https' || scheme == 'http') {
      _currentUrl = parsed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 88,
        leading: TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(
            widget.doneTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        title: Text(
          widget.destination.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            onPressed: _reload,
            tooltip: widget.retryTitle,
            icon: const Icon(Icons.refresh_rounded, size: 21),
          ),
          IconButton(
            onPressed: _openInExternalBrowser,
            tooltip: _externalUrl.host,
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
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
            child: Row(
              children: [
                SourceBadge(
                  label: widget.destination.sourceLabel,
                  color: c.inkSecondary,
                ),
                const SizedBox(width: BbcSpacing.xs),
                Expanded(
                  child: Text(
                    _currentUrl.host.isNotEmpty
                        ? _currentUrl.host
                        : widget.destination.url.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ),
                if (_isLoading) ...[
                  const SizedBox(width: BbcSpacing.xs),
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.brandPrimary,
                    ),
                  ),
                ],
              ],
            ),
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
                actionTitle: widget.retryTitle,
                onAction: _reload,
              ),
            ),
          Expanded(
            child: IsolatedWebView(
              controller: _controller,
              profileName: widget.destination.sourceLabel
                      .toLowerCase()
                      .contains('extranet')
                  ? 'extranet'
                  : null,
              initialUrl: widget.destination.url.toString(),
              onPageStarted: (url) {
                if (!mounted) return;
                setState(() {
                  _isLoading = true;
                  _loadError = null;
                  _updateUrlIfSupported(url);
                });
              },
              onPageFinished: (url) {
                if (!mounted) return;
                setState(() {
                  _isLoading = false;
                  _loadError = null;
                  _updateUrlIfSupported(url);
                });
              },
              onWebResourceError: (error) {
                if (!mounted) return;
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
    );
  }
}
