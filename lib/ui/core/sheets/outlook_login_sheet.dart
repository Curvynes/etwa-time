import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../ui_core.dart';
import 'tam_login_and_sync_sheet.dart';

enum _OutlookStep {
  signIn,
  selectCalendars,
  done,
}

/// Interactive 3-step Microsoft Outlook Web login and pick-before-display calendar sheet.
/// Discovered calendars always start unchecked on fresh login so nothing appears
/// without explicit user selection.
class OutlookLoginSheet extends StatefulWidget {
  const OutlookLoginSheet({
    super.key,
    required this.store,
    this.autoSyncSelected = false,
  });

  final AppStore store;
  final bool autoSyncSelected;

  @override
  State<OutlookLoginSheet> createState() => _OutlookLoginSheetState();
}

class _OutlookLoginSheetState extends State<OutlookLoginSheet> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  final GlobalKey<LocalAutoLoginBarState> _autoLoginKey =
      GlobalKey<LocalAutoLoginBarState>();

  _OutlookStep _step = _OutlookStep.signIn;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _hasAutoDiscovered = false;
  bool _isDisposed = false;
  Uri? _currentUrl = Uri.tryParse(OutlookCalendarService.initialUrl);

  String? _errorMessage;
  String? _accountEmail;
  List<OutlookCalendarChoice> _discoveredCalendars = const [];
  int _importedEventsCount = 0;

  @override
  void initState() {
    super.initState();
    final existing = widget.store.preferences.outlookCalendars;
    if (widget.store.preferences.isOutlookConnected && existing.isNotEmpty) {
      _accountEmail = widget.store.preferences.outlookAccountEmail;
      _discoveredCalendars = existing.map((c) => c.copyWith()).toList();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller.dispose();
    super.dispose();
  }

  bool get _isOnOutlookCalendarHost =>
      OutlookCalendarService.isOutlookCalendarHost(_currentUrl);

  Future<void> _installObserverIfOutlook(Uri? uri) async {
    if (!_controller.isAttached) return;
    if (!OutlookCalendarService.isOutlookCalendarHost(uri)) return;
    try {
      await _controller.evaluateJavascript(
        OutlookCalendarService.installPassiveObserverScript,
      );
    } catch (_) {}
  }

  Future<void> _handlePageFinished(String rawUrl) async {
    if (!mounted || _isDisposed) return;
    final parsed = Uri.tryParse(rawUrl);
    setState(() {
      _isLoading = false;
      if (parsed != null) _currentUrl = parsed;
    });

    if (parsed == null || _step != _OutlookStep.signIn) return;
    await _installObserverIfOutlook(parsed);
    if (!mounted || _isDisposed) return;

    final path = parsed.path.toLowerCase();
    final isOutlookCalendar =
        OutlookCalendarService.isOutlookCalendarHost(parsed) &&
            path.contains('/calendar');

    if (!isOutlookCalendar) {
      await _autoLoginKey.currentState?.triggerAutofill(autoSubmit: true);
      return;
    }

    final authenticated = await _checkAuthenticatedUI();
    if (!mounted || _isDisposed) return;
    if (!authenticated) {
      await _autoLoginKey.currentState?.triggerAutofill(autoSubmit: true);
      return;
    }

    if (!_hasAutoDiscovered && !_isBusy) {
      _hasAutoDiscovered = true;
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted || _isDisposed || _step != _OutlookStep.signIn) return;
      await _loadCalendars(silentIfEmpty: true);
    }
  }

  Future<bool> _checkAuthenticatedUI() async {
    if (!_controller.isAttached) return false;
    const script = '''
      (() => {
        const hasPassword = Array.from(document.querySelectorAll('input[type="password"], input[name="loginfmt"]'))
          .some(el => el.getClientRects().length > 0);
        const textLen = ((document.body && document.body.innerText) || '').trim().length;
        return !hasPassword && textLen > 20;
      })();
    ''';
    try {
      final raw = await _controller.evaluateJavascript(script);
      if (raw == null) return false;
      final normalized = raw.trim().toLowerCase();
      return normalized == 'true' || normalized == '"true"';
    } catch (_) {
      return false;
    }
  }

  String _formatError(Object error) {
    if (error is PlatformException) {
      final message = error.message?.trim();
      if (message != null && message.isNotEmpty) return message;
      return error.code;
    }
    return error.toString();
  }

  Future<void> _loadCalendars({bool silentIfEmpty = false}) async {
    if (_isBusy || !_controller.isAttached) return;
    final isDe = widget.store.preferences.language == AppLanguage.german;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      await _installObserverIfOutlook(_currentUrl);
      final raw = await _controller.callAsyncJavaScript(
        OutlookCalendarService.extractUserAndCalendarsScript,
      );
      if (!mounted || _isDisposed) return;

      final previouslySelectedIds = widget.store.preferences.outlookCalendars
          .where((c) => c.isSelected)
          .map((c) => c.id)
          .toSet();
      final parsed = OutlookCalendarService.parseCalendarsResponse(
        raw,
        previouslySelectedIds: previouslySelectedIds,
      );

      if (parsed.calendars.isEmpty) {
        setState(() {
          _isBusy = false;
          _errorMessage = silentIfEmpty
              ? null
              : (isDe
                  ? 'Noch keine Outlook-Kalender gefunden. Bitte schliesse die Anmeldung im Fenster ab und tippe dann auf Kalender laden.'
                  : 'No Outlook calendars found yet. Please finish signing in above and tap Load Calendars.');
        });
        return;
      }

      setState(() {
        _isBusy = false;
        _errorMessage = null;
        _accountEmail = parsed.accountEmail ?? _accountEmail ?? '';
        _discoveredCalendars = parsed.calendars;
        _step = _OutlookStep.selectCalendars;
      });
      if (widget.autoSyncSelected &&
          parsed.calendars.any((c) => c.isSelected)) {
        unawaited(_applySelectedCalendars());
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isBusy = false;
        _errorMessage = silentIfEmpty ? null : _formatError(e);
      });
    }
  }

  Future<void> _applySelectedCalendars() async {
    if (_isBusy) return;
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final selectedIds = _discoveredCalendars
        .where((c) => c.isSelected)
        .map((c) => c.id)
        .toList();

    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });

    try {
      var eventsByCalendarId = <String, List<ICSEvent>>{};
      if (selectedIds.isNotEmpty) {
        if (!_controller.isAttached) {
          if (!mounted || _isDisposed) return;
          setState(() {
            _isBusy = false;
            _errorMessage = isDe
                ? 'Die Outlook-Sitzung ist nicht mehr aktiv. Bitte tippe auf Zurück und lade die Kalender erneut.'
                : 'The Outlook session is no longer attached. Please go back and load your calendars again.';
          });
          return;
        }
        final now = DateTime.now().toUtc();
        final startUtc = ZurichTime.addZurichDays(now, -14);
        final endUtc = ZurichTime.addZurichDays(now, 90);
        final ownerEmailsById = <String, String>{
          for (final cal in _discoveredCalendars)
            if ((cal.accountEmail ?? '').trim().isNotEmpty)
              cal.id: cal.accountEmail!.trim(),
        };
        final raw = await _controller.callAsyncJavaScript(
          OutlookCalendarService.buildFetchEventsScript(
            selectedIds,
            startUtc,
            endUtc,
            ownerEmailsByCalendarId: ownerEmailsById,
          ),
        );
        if (!mounted || _isDisposed) return;

        final namesById = {
          for (final cal in _discoveredCalendars) cal.id: cal.name,
        };
        eventsByCalendarId = OutlookCalendarService.parseEventsResponse(
          raw,
          calendarNamesById: namesById,
        );
        if (kDebugMode) {
          final diag = OutlookCalendarService.extractEventDiagnostics(raw);
          debugPrint(
            'OutlookLoginSheet: selected=${selectedIds.length}, '
            'events=${eventsByCalendarId.values.fold<int>(0, (s, l) => s + l.length)}, '
            'diag=$diag',
          );
        }
      }

      await widget.store.applyOutlookSelection(
        accountEmail: _accountEmail ?? '',
        calendars: _discoveredCalendars,
        eventsByCalendarId: eventsByCalendarId,
      );
      if (!mounted || _isDisposed) return;

      final totalEvents = eventsByCalendarId.values.fold<int>(
        0,
        (sum, list) => sum + list.length,
      );
      setState(() {
        _isBusy = false;
        _importedEventsCount = totalEvents;
        _step = _OutlookStep.done;
      });
      if (widget.autoSyncSelected) {
        widget.store.dismissOutlookLoginSheet();
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isBusy = false;
        _errorMessage = _formatError(e);
      });
    }
  }

  Future<void> _clearSessionAndRetry() async {
    setState(() {
      _errorMessage = null;
      _hasAutoDiscovered = false;
      _discoveredCalendars = const [];
      _step = _OutlookStep.signIn;
      _isLoading = true;
    });
    await IsolatedWebViewController.clearProfile(
      profileName: OutlookCalendarService.webProfileName,
      domains: const [
        'office.com',
        'office365.com',
        'cloud.microsoft',
        'microsoftonline.com',
        'live.com',
        'outlook.com',
      ],
    );
    if (!mounted || !_controller.isAttached) return;
    await _controller.loadUrl(OutlookCalendarService.initialUrl);
  }

  Color? _parseHexColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final clean = hex.replaceFirst('#', '');
    if (clean.length != 6) return null;
    final value = int.tryParse(clean, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final loadCalendarsLabel = isDe ? 'Kalender laden' : 'Load Calendars';
    final signInInstruction = isDe
        ? 'Melde dich mit deinem Microsoft-Konto an. Danach kannst du genau auswählen, welche Outlook-Kalender angezeigt werden.'
        : 'Sign in with your Microsoft account. Afterwards you can choose exactly which Outlook calendars to display.';

    final stepIndex = switch (_step) {
      _OutlookStep.signIn => 0,
      _OutlookStep.selectCalendars => 1,
      _OutlookStep.done => 2,
    };

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 96,
        leading: TextButton(
          onPressed: () => widget.store.dismissOutlookLoginSheet(),
          child: Text(
            _step == _OutlookStep.done ? l10n.done : l10n.cancel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        title: Text(
          l10n.microsoftOutlookTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_step == _OutlookStep.signIn)
            IconButton(
              onPressed: () {
                if (_controller.isAttached) {
                  setState(() => _isLoading = true);
                  unawaited(_controller.reload());
                }
              },
              tooltip: l10n.retry,
              icon: const Icon(Icons.refresh_rounded, size: 21),
            ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: c.surfaceSubtle,
            padding: const EdgeInsets.fromLTRB(
              BbcSpacing.md,
              BbcSpacing.xs,
              BbcSpacing.md,
              BbcSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AuthStepHeader(
                  steps: [
                    l10n.loginStepSignIn,
                    '2. ${l10n.manageCalendarsLabel}',
                    l10n.loginStepDone,
                  ],
                  activeStep: stepIndex,
                  accentColor: c.mysticBlue,
                ),
                const SizedBox(height: BbcSpacing.xs),
                Row(
                  children: [
                    SourceBadge(
                      label: 'Outlook',
                      color: c.mysticBlue,
                      outlined: true,
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Expanded(
                      child: Text(
                        (_accountEmail != null && _accountEmail!.isNotEmpty)
                            ? _accountEmail!
                            : ((_currentUrl?.host.isNotEmpty ?? false)
                                ? _currentUrl!.host
                                : 'outlook.office.com'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    if (_isLoading || _isBusy) ...[
                      const SizedBox(width: BbcSpacing.xs),
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.mysticBlue,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (_isLoading || _isBusy)
            LinearProgressIndicator(
              minHeight: 2,
              color: c.mysticBlue,
              backgroundColor: c.surfaceSubtle,
            )
          else
            const HairlineDivider(),
          if (_step == _OutlookStep.signIn) ...[
            LocalAutoLoginBar(
              key: _autoLoginKey,
              store: widget.store,
              serviceKind: LoginServiceKind.outlook,
              webViewController: _controller,
            ),
            const HairlineDivider(),
          ],
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.xs,
              ),
              child: StatusBanner(
                severity: StatusSeverity.error,
                message: _errorMessage!,
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: stepIndex,
              children: [
                Column(
                  children: [
                    Container(
                      width: double.infinity,
                      color: c.surface,
                      padding: const EdgeInsets.symmetric(
                        horizontal: BbcSpacing.md,
                        vertical: BbcSpacing.xs,
                      ),
                      child: Text(
                        signInInstruction,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const HairlineDivider(),
                    Expanded(
                      child: IsolatedWebView(
                        key: const ValueKey('outlook_isolated_webview'),
                        controller: _controller,
                        profileName: OutlookCalendarService.webProfileName,
                        initialUrl: OutlookCalendarService.initialUrl,
                        userAgent: OutlookCalendarService.mobileUserAgent,
                        onPageStarted: (url) {
                          if (!mounted) return;
                          final parsed = Uri.tryParse(url);
                          setState(() {
                            _isLoading = true;
                            if (parsed != null) _currentUrl = parsed;
                          });
                          unawaited(_installObserverIfOutlook(parsed));
                        },
                        onPageFinished: _handlePageFinished,
                        onWebResourceError: (error) {
                          if (!mounted) return;
                          if (error.errorCode == -999 ||
                              error.errorCode == 102) {
                            return;
                          }
                          setState(() {
                            _isLoading = false;
                            _errorMessage = error.description;
                          });
                        },
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: c.surface,
                      padding: const EdgeInsets.all(BbcSpacing.md),
                      child: Text(
                        l10n.outlookCalendarPickerSubtitle,
                        style: BbcTypography.body.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    const HairlineDivider(),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          vertical: BbcSpacing.xs,
                        ),
                        itemCount: _discoveredCalendars.length,
                        separatorBuilder: (_, __) => const HairlineDivider(),
                        itemBuilder: (context, index) {
                          final cal = _discoveredCalendars[index];
                          final dotColor =
                              _parseHexColor(cal.colorHex) ?? c.mysticBlue;
                          return CheckboxListTile(
                            value: cal.isSelected,
                            activeColor: c.mysticBlue,
                            onChanged: _isBusy
                                ? null
                                : (checked) {
                                    setState(() {
                                      _discoveredCalendars[index] =
                                          cal.copyWith(
                                        isSelected: checked ?? false,
                                      );
                                    });
                                  },
                            secondary: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: dotColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            title: Text(
                              cal.name,
                              style: BbcTypography.bodyMedium.copyWith(
                                color: c.inkPrimary,
                              ),
                            ),
                            subtitle: (cal.accountEmail != null &&
                                    cal.accountEmail!.isNotEmpty)
                                ? Text(
                                    cal.accountEmail!,
                                    style: BbcTypography.caption.copyWith(
                                      color: c.inkSecondary,
                                    ),
                                  )
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(BbcSpacing.lg),
                    child: BbcCard(
                      padding: const EdgeInsets.all(BbcSpacing.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 40,
                            color: c.positive,
                          ),
                          const SizedBox(height: BbcSpacing.sm),
                          Text(
                            l10n.microsoftOutlookTitle,
                            textAlign: TextAlign.center,
                            style: BbcTypography.sectionTitle.copyWith(
                              color: c.inkPrimary,
                            ),
                          ),
                          const SizedBox(height: BbcSpacing.xs),
                          Text(
                            isDe
                                ? '${_discoveredCalendars.where((c) => c.isSelected).length} Kalender ausgewählt · $_importedEventsCount Termine übernommen'
                                : '${_discoveredCalendars.where((c) => c.isSelected).length} calendars selected · $_importedEventsCount events imported',
                            textAlign: TextAlign.center,
                            style: BbcTypography.body.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: BbcSpacing.md),
                          BbcGradientButton(
                            label: l10n.done,
                            onPressed: () =>
                                widget.store.dismissOutlookLoginSheet(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_step != _OutlookStep.done) ...[
            const HairlineDivider(),
            SafeArea(
              top: false,
              child: Container(
                color: c.canvas,
                padding: const EdgeInsets.symmetric(
                  horizontal: BbcSpacing.md,
                  vertical: BbcSpacing.sm,
                ),
                child: _step == _OutlookStep.signIn
                    ? Row(
                        children: [
                          OutlinedButton(
                            onPressed: _isBusy ? null : _clearSessionAndRetry,
                            style: BbcButtonStyles.compactNeutral(context),
                            child: Text(
                              isDe ? 'Sitzung leeren' : 'Clear Session',
                            ),
                          ),
                          const SizedBox(width: BbcSpacing.sm),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: (_isBusy || !_isOnOutlookCalendarHost)
                                  ? null
                                  : _loadCalendars,
                              style: BbcButtonStyles.primary(context),
                              icon: const Icon(
                                Icons.calendar_month_rounded,
                                size: 17,
                              ),
                              label: Text(
                                loadCalendarsLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          OutlinedButton(
                            onPressed: _isBusy
                                ? null
                                : () => setState(() {
                                      _step = _OutlookStep.signIn;
                                    }),
                            style: BbcButtonStyles.secondary(context),
                            child: Text(l10n.onboardingBack),
                          ),
                          const SizedBox(width: BbcSpacing.sm),
                          Expanded(
                            child: BbcGradientButton(
                              label: l10n.applySelectionLabel,
                              onPressed:
                                  _isBusy ? null : _applySelectedCalendars,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
