import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../domain/domain.dart';
import '../../core/ui_core.dart';

/// Downloads a Moodle resource via [FileDownloadService] and hands it off to
/// [NativeSystemBridge.openFile], showing a localized unavailable alert on failure.
class FilePreviewSheet extends StatefulWidget {
  const FilePreviewSheet({
    super.key,
    required this.store,
    required this.content,
  });

  final AppStore store;
  final MoodleModuleContent content;

  @override
  State<FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<FilePreviewSheet> {
  bool _isLoading = true;
  bool _isUnavailable = false;
  File? _downloadedFile;
  String? _errorDetail;

  @override
  void initState() {
    super.initState();
    _downloadAndOpen();
  }

  Future<void> _downloadAndOpen() async {
    setState(() {
      _isLoading = true;
      _isUnavailable = false;
      _errorDetail = null;
    });

    try {
      final file = await widget.store.downloadMoodleResource(
        widget.content,
        openAfterDownload: false,
      );
      if (!mounted) return;
      final exists = await file.exists();
      if (!exists) {
        setState(() {
          _isLoading = false;
          _isUnavailable = true;
        });
        return;
      }

      _downloadedFile = file;
      final opened = await widget.store.container.systemBridge.openFile(
        path: file.path,
        mimeType: widget.content.mimeType,
      );
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _isUnavailable = !opened;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isUnavailable = true;
        _errorDetail = e.toString();
      });
    }
  }

  Future<void> _reopenDownloadedFile() async {
    final file = _downloadedFile;
    if (file == null || !await file.exists()) {
      await _downloadAndOpen();
      return;
    }
    final opened = await widget.store.container.systemBridge.openFile(
      path: file.path,
      mimeType: widget.content.mimeType,
    );
    if (!mounted) return;
    if (!opened) {
      setState(() => _isUnavailable = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final title = widget.content.fileName ?? l10n.downloadFile;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(l10n.done),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(BbcSpacing.md),
        child: _buildBody(context, c, l10n, isDe, title),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    BbcColors c,
    L10n l10n,
    bool isDe,
    String title,
  ) {
    if (_isLoading) {
      return Center(
        child: BbcCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: c.brandPrimary),
              const SizedBox(height: BbcSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
              if (widget.content.formattedFileSize != null) ...[
                const SizedBox(height: 4),
                Text(
                  widget.content.formattedFileSize!,
                  style: BbcTypography.tabular(
                    BbcTypography.caption.copyWith(color: c.inkSecondary),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_isUnavailable) {
      final message = (_errorDetail != null && _errorDetail!.isNotEmpty)
          ? '${l10n.fileUnavailableMessage}\n\n$_errorDetail'
          : l10n.fileUnavailableMessage;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyStateView(
            icon: Icons.description_outlined,
            title: l10n.fileUnavailableTitle,
            message: message,
            actionTitle: l10n.retry,
            onAction: _downloadAndOpen,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BbcCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.brandBlue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(BbcRadius.small),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.description_outlined,
                      size: 18,
                      color: c.brandBlue,
                    ),
                  ),
                  const SizedBox(width: BbcSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: BbcTypography.cardTitle.copyWith(
                            color: c.inkPrimary,
                          ),
                        ),
                        if (widget.content.formattedFileSize != null)
                          Text(
                            widget.content.formattedFileSize!,
                            style: BbcTypography.tabular(
                              BbcTypography.caption.copyWith(
                                color: c.inkSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: BbcSpacing.md),
              Text(
                isDe
                    ? 'Die Datei wurde heruntergeladen und im System-Viewer geöffnet.'
                    : 'The file was downloaded and opened in the system viewer.',
                style: BbcTypography.body.copyWith(color: c.inkSecondary),
              ),
              const SizedBox(height: BbcSpacing.md),
              BbcGradientButton(
                label: l10n.open,
                icon: Icons.open_in_new_rounded,
                onPressed: _reopenDownloadedFile,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
