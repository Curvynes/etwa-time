import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_store.dart';
import '../../../core/core.dart';
import '../../../data/data.dart';
import '../../../domain/domain.dart';
import '../ui_core.dart';

/// Compact 3-step visual progress bar shared across login sheets.
class AuthStepHeader extends StatelessWidget {
  const AuthStepHeader({
    super.key,
    required this.steps,
    required this.activeStep,
    required this.accentColor,
  });

  final List<String> steps;
  final int activeStep;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 14,
                color: c.inkTertiary,
              ),
            ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.xs,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: i == activeStep
                    ? accentColor.withValues(alpha: 0.12)
                    : i < activeStep
                        ? c.positive.withValues(alpha: 0.10)
                        : c.surfaceSubtle,
                borderRadius: BorderRadius.circular(BbcRadius.small),
                border: Border.all(
                  color: i == activeStep
                      ? accentColor.withValues(alpha: 0.35)
                      : i < activeStep
                          ? c.positive.withValues(alpha: 0.30)
                          : c.hairline,
                  width: BbcBorder.hairline,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (i < activeStep) ...[
                    Icon(
                      Icons.check_circle_rounded,
                      size: 13,
                      color: c.positive,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      steps[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: BbcTypography.micro.copyWith(
                        color: i == activeStep
                            ? accentColor
                            : i < activeStep
                                ? c.positive
                                : c.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Collapsible local-only credential auto-login bar backed by [LocalCredentialStore].
class LocalAutoLoginBar extends StatefulWidget {
  const LocalAutoLoginBar({
    super.key,
    required this.store,
    required this.serviceKind,
    required this.webViewController,
  });

  final AppStore store;
  final LoginServiceKind serviceKind;
  final IsolatedWebViewController webViewController;

  @override
  State<LocalAutoLoginBar> createState() => LocalAutoLoginBarState();
}

class LocalAutoLoginBarState extends State<LocalAutoLoginBar> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _expanded = false;
  bool _obscurePassword = true;
  bool _hasSaved = false;
  bool _isLoaded = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedCredential());
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedCredential() async {
    final cred =
        await widget.store.loadLocalLoginCredential(widget.serviceKind);
    if (!mounted) return;
    setState(() {
      _isLoaded = true;
      if (cred != null) {
        _hasSaved = true;
        _usernameController.text = cred.username;
        _passwordController.text = cred.password;
      } else {
        _hasSaved = false;
      }
    });
  }

  /// Injects [WebLoginAutofill] JS into the attached WebView when saved
  /// credentials are available. Returns the JS status string if executed.
  Future<String?> triggerAutofill({bool autoSubmit = true}) async {
    if (!widget.webViewController.isAttached) return null;
    if (!_isLoaded) {
      await _loadSavedCredential();
    }
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) return null;

    final script = WebLoginAutofill.fillAndSubmitScript(
      username: username,
      password: password,
      autoSubmit: autoSubmit,
    );
    try {
      final raw = await widget.webViewController.evaluateJavascript(script);
      if (!mounted) return raw;
      final normalized = raw?.replaceAll('"', '').trim();
      final isDe = widget.store.preferences.language == AppLanguage.german;
      if (normalized == 'paused_mfa') {
        setState(() {
          _statusMessage = isDe
              ? 'MFA/Code erkannt. Bitte Bestätigung manuell abschliessen.'
              : 'MFA prompt detected. Please complete verification manually.';
        });
      } else if (normalized == 'paused_error') {
        setState(() {
          _statusMessage = isDe
              ? 'Anmeldefehler auf der Seite erkannt. Auto-Submit pausiert.'
              : 'Login error detected on page. Auto-submit paused.';
        });
      }
      return normalized;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCredential() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    final isDe = widget.store.preferences.language == AppLanguage.german;
    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _statusMessage = isDe
            ? 'Bitte Benutzername und Passwort eingeben.'
            : 'Please enter username and password.';
      });
      return;
    }

    await widget.store.saveLocalLoginCredential(
      widget.serviceKind,
      username: username,
      password: password,
    );
    if (!mounted) return;
    setState(() {
      _hasSaved = true;
      _statusMessage = widget.store.preferences.language == AppLanguage.german
          ? 'Lokal verschlüsselt gespeichert.'
          : 'Saved encrypted locally.';
    });
  }

  Future<void> _clearCredential() async {
    await widget.store.deleteLocalLoginCredential(widget.serviceKind);
    if (!mounted) return;
    _usernameController.clear();
    _passwordController.clear();
    setState(() {
      _hasSaved = false;
      _statusMessage = widget.store.preferences.language == AppLanguage.german
          ? 'Lokale Zugangsdaten gelöscht.'
          : 'Local credentials deleted.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final fillLabel = isDe ? 'Ausfüllen' : 'Fill';
    final saveLabel = l10n.saveWeight;
    final savedBadge = isDe ? 'Gespeichert' : 'Saved';

    return Container(
      color: c.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: BbcSpacing.md,
        vertical: 6,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  borderRadius: BorderRadius.circular(BbcRadius.small),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 15,
                          color: _hasSaved ? c.positive : c.inkSecondary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            l10n.autoLoginLocalTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BbcTypography.captionBold.copyWith(
                              color: c.inkPrimary,
                            ),
                          ),
                        ),
                        if (_hasSaved) ...[
                          const SizedBox(width: 6),
                          SourceBadge(
                            label: savedBadge,
                            color: c.positive,
                            outlined: true,
                          ),
                        ],
                        const SizedBox(width: 4),
                        Icon(
                          _expanded
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                          color: c.inkSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_hasSaved) ...[
                const SizedBox(width: BbcSpacing.xs),
                OutlinedButton(
                  onPressed: () => unawaited(triggerAutofill(autoSubmit: false)),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(fillLabel),
                ),
              ],
            ],
          ),
          if (_expanded) ...[
            const SizedBox(height: BbcSpacing.xs),
            Text(
              l10n.savedLoginsPrivacyNote,
              style: BbcTypography.micro.copyWith(
                color: c.inkSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
            const SizedBox(height: BbcSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _usernameController,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.emailAddress,
                    style: BbcTypography.caption.copyWith(color: c.inkPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.usernamePlaceholder,
                      hintStyle:
                          BbcTypography.caption.copyWith(color: c.inkTertiary),
                    ),
                  ),
                ),
                const SizedBox(width: BbcSpacing.xs),
                Expanded(
                  child: TextField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: BbcTypography.caption.copyWith(color: c.inkPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.passwordPlaceholder,
                      hintStyle:
                          BbcTypography.caption.copyWith(color: c.inkTertiary),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: BbcSpacing.xs),
            Wrap(
              spacing: BbcSpacing.xs,
              runSpacing: BbcSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: () => unawaited(_saveCredential()),
                  style: FilledButton.styleFrom(
                    backgroundColor: c.brandPrimary,
                    foregroundColor: Colors.white,
                    textStyle: BbcTypography.captionBold,
                    padding: const EdgeInsets.symmetric(
                      horizontal: BbcSpacing.sm,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(saveLabel),
                ),
                OutlinedButton(
                  onPressed: () => unawaited(triggerAutofill(autoSubmit: false)),
                  style: BbcButtonStyles.compactNeutral(context),
                  child: Text(fillLabel),
                ),
                if (_hasSaved)
                  OutlinedButton(
                    onPressed: () => unawaited(_clearCredential()),
                    style: BbcButtonStyles.compactNeutral(context),
                    child: Text(l10n.clearLabel),
                  ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                _statusMessage!,
                style: BbcTypography.micro.copyWith(color: c.inkSecondary),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Authenticated WebView sheet for signing into TAM Intranet (`intranet.tam.ch/<school>/`)
/// and extracting timetable lessons, `.ics` links, and BMS/Berufsschule grades.
class TAMLoginAndSyncSheet extends StatefulWidget {
  const TAMLoginAndSyncSheet({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  State<TAMLoginAndSyncSheet> createState() => _TAMLoginAndSyncSheetState();
}

class _TAMLoginAndSyncSheetState extends State<TAMLoginAndSyncSheet> {
  final IsolatedWebViewController _controller = IsolatedWebViewController();
  final GlobalKey<LocalAutoLoginBarState> _autoLoginKey =
      GlobalKey<LocalAutoLoginBarState>();

  late final bool _vocational;
  late final String _loginSlug;
  late final TAMSchool _school;
  late final Uri? _portalUrl;

  Uri? _currentUrl;
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _hasAutoSynced = false;
  bool _isExtracting = false;
  bool _isDisposed = false;
  final Set<String> _requestedGradePages = <String>{};

  String? _syncStatusMessage;
  String? _syncError;
  TAMSyncPayload? _lastSyncPayload;

  @override
  void initState() {
    super.initState();
    _vocational = widget.store.tamLoginIsVocational;
    _loginSlug = _vocational
        ? widget.store.preferences.tam.vocationalSchoolSlug
        : widget.store.preferences.tam.schoolSlug;
    _school = TAMIntranetService.schoolForSlug(_loginSlug);
    _portalUrl = TAMIntranetService.portalURL(_school.slug);
    _currentUrl = _portalUrl;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _controller.dispose();
    super.dispose();
  }

  String get _profileName =>
      TAMIntranetService.webProfileName(vocational: _vocational);

  bool get _isOnTAMHost {
    final host = _currentUrl?.host.toLowerCase();
    if (host == null || host.isEmpty) return false;
    return host == 'intranet.tam.ch' || host.endsWith('.intranet.tam.ch');
  }

  Future<void> _reload() async {
    if (!_controller.isAttached) return;
    setState(() {
      _syncError = null;
      _isLoading = true;
    });
    final current = await _controller.getCurrentUrl();
    if (!mounted) return;
    if ((current == null || current.isEmpty) && _portalUrl != null) {
      await _controller.loadUrl(_portalUrl.toString());
    } else {
      await _controller.reload();
    }
  }

  Future<void> _clearSession() async {
    setState(() {
      _syncError = null;
      _syncStatusMessage = null;
      _hasAutoSynced = false;
      _lastSyncPayload = null;
      _requestedGradePages.clear();
      _isLoading = true;
    });
    await IsolatedWebViewController.clearProfile(
      profileName: _profileName,
      domains: const ['tam.ch'],
    );
    if (!mounted) return;
    if (_portalUrl != null && _controller.isAttached) {
      await _controller.loadUrl(_portalUrl.toString());
    }
  }

  Future<void> _handlePageFinished(String rawUrl) async {
    if (!mounted || _isDisposed) return;
    final parsed = Uri.tryParse(rawUrl);
    setState(() {
      _isLoading = false;
      if (parsed != null) _currentUrl = parsed;
    });

    if (parsed == null) return;
    final host = parsed.host.toLowerCase();
    final path = parsed.path.toLowerCase();
    final isTamHost =
        host == 'intranet.tam.ch' || host.endsWith('.intranet.tam.ch');
    final isTamPortal = isTamHost &&
        !path.contains('/login') &&
        !path.contains('/oauth') &&
        !path.contains('/saml');
    final isGradePage = path.contains('grade') ||
        path.contains('mark') ||
        path.contains('noten');

    final authenticated =
        isTamPortal ? await _checkAuthenticatedSession() : false;
    if (!mounted || _isDisposed) return;

    if (!authenticated) {
      await _autoLoginKey.currentState?.triggerAutofill(autoSubmit: true);
      return;
    }

    if ((_hasAutoSynced && !isGradePage) || _isExtracting) {
      return;
    }

    if (!_hasAutoSynced || isGradePage) {
      await _extractAndReport(includeRemoteFetches: true);
    }
  }

  Future<bool> _checkAuthenticatedSession() async {
    if (!_controller.isAttached) return false;
    const script = '''
      (() => {
        const textLen = ((document.body && document.body.innerText) || '').trim().length;
        const visiblePassword = Array.from(document.querySelectorAll('input[type="password"]'))
          .some(el => el.getClientRects().length > 0);
        return !visiblePassword && textLen > 0;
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

  Future<void> _extractAndReport({required bool includeRemoteFetches}) async {
    if (_isExtracting || !_controller.isAttached) return;
    setState(() {
      _isExtracting = true;
      _isSyncing = true;
      _syncError = null;
    });

    try {
      final raw = await _controller.callAsyncJavaScript(
        TAMPageExtractor.javaScript,
        arguments: <String, dynamic>{
          'schoolSlug': _school.slug,
          'includeRemoteFetches': includeRemoteFetches,
        },
      );
      if (!mounted || _isDisposed) return;

      final dict = raw is Map
          ? raw.map((k, v) => MapEntry(k.toString(), v))
          : null;
      if (dict == null) {
        _completeExtraction(const TAMSyncPayload());
        return;
      }

      final rawDetectedSlug = (dict['detectedSlug'] as String?)?.trim();
      final detectedSlug =
          (rawDetectedSlug != null && rawDetectedSlug.isNotEmpty)
              ? TAMIntranetService.normalizeSlug(rawDetectedSlug)
              : TAMIntranetService.normalizeSlug(_school.slug);

      final discoveredICS = (dict['discoveredICSURL'] as String?)?.trim();
      final cleanICS = (discoveredICS != null && discoveredICS.isNotEmpty)
          ? discoveredICS
          : null;

      final gradePageRaw = (dict['gradePageURL'] as String?)?.trim();
      final cleanGradePage =
          (gradePageRaw != null && gradePageRaw.isNotEmpty) ? gradePageRaw : null;

      var events = <ICSEvent>[];
      final timetableJSON = dict['timetableJSON'] as String?;
      if (timetableJSON != null && timetableJSON.isNotEmpty) {
        events = TAMIntranetService.parseAjaxTimetableResponse(
          timetableJSON,
          schoolSlug: detectedSlug,
        );
      }

      if (cleanICS != null) {
        try {
          final feedEvents = await widget.store.container.tamIntranetService
              .fetchStundenplan(cleanICS);
          if (!mounted || _isDisposed) return;
          if (feedEvents.isNotEmpty) {
            events = feedEvents
                .map(
                  (item) => item.copyWith(id: 'tam-$detectedSlug-${item.id}'),
                )
                .toList();
          }
        } catch (_) {
          // Keep AJAX/DOM timetable fallback if ICS fetch fails.
        }
      }

      var grades = <ExtranetGrade>[];
      final gradesJSON = dict['gradesJSON'] as String?;
      if (gradesJSON != null && gradesJSON.isNotEmpty) {
        grades = TAMIntranetService.parseExtractedGradesJSON(
          gradesJSON,
          schoolSlug: detectedSlug,
        );
      }

      final payload = TAMSyncPayload(
        events: events,
        grades: grades,
        discoveredICSURL: cleanICS,
        discoveredGradePageURL: cleanGradePage,
        schoolSlug: detectedSlug,
      );
      _completeExtraction(payload);

      if (grades.isEmpty && cleanGradePage != null) {
        final gradeUri = Uri.tryParse(cleanGradePage);
        if (gradeUri != null &&
            gradeUri.scheme.toLowerCase() == 'https' &&
            gradeUri.host == _currentUrl?.host &&
            gradeUri.path.startsWith('/$detectedSlug/') &&
            gradeUri.toString() != _currentUrl?.toString() &&
            _requestedGradePages.add(gradeUri.toString()) &&
            _controller.isAttached) {
          await _controller.loadUrl(gradeUri.toString());
        }
      }
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _isSyncing = false;
        _syncError = _cleanErrorMessage(e);
      });
    } finally {
      if (mounted && !_isDisposed) {
        setState(() {
          _isExtracting = false;
        });
      } else {
        _isExtracting = false;
      }
    }
  }

  void _completeExtraction(TAMSyncPayload payload) {
    final l10n = L10n(widget.store.preferences.language);
    final hasAnyData = payload.events.isNotEmpty ||
        payload.grades.isNotEmpty ||
        payload.discoveredICSURL != null;

    if (!hasAnyData) {
      setState(() {
        _isSyncing = false;
        _syncError = widget.store.preferences.language == AppLanguage.german
            ? 'Noch keine Daten gefunden. Öffne nach der Anmeldung den Stundenplan oder die Notenseite und tippe auf Jetzt synchronisieren.'
            : 'No data found yet. After signing in, open the timetable or grades page and tap Synchronize Now.';
      });
      return;
    }

    _hasAutoSynced = true;
    widget.store.applyTAMSyncResult(payload);
    setState(() {
      _isSyncing = false;
      _syncError = null;
      _lastSyncPayload = payload;
      _syncStatusMessage = l10n.tamImportedSummary(
        lessons: payload.events.length,
        grades: payload.grades.length,
      );
    });
  }

  String _cleanErrorMessage(Object error) {
    final raw = error.toString();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['message'] != null) {
        return decoded['message'].toString();
      }
    } catch (_) {}
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final isDe = widget.store.preferences.language == AppLanguage.german;
    final clearSessionLabel = isDe ? 'Sitzung leeren' : 'Clear Session';
    final schoolTypeBadge = _vocational
        ? '${isDe ? 'Berufsschule' : 'Vocational'} · ${_school.slug.toUpperCase()}'
        : 'BMS · ${_school.slug.toUpperCase()}';
    final instruction = _vocational
        ? l10n.tamVocationalLoginInstruction
        : l10n.tamBmsLoginInstruction;
    final activeStep = _lastSyncPayload != null
        ? 2
        : (_isSyncing || _isOnTAMHost)
            ? 1
            : 0;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        centerTitle: true,
        leadingWidth: 96,
        leading: TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(
            _lastSyncPayload != null ? l10n.done : l10n.cancel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        title: Text(
          '${l10n.tamIntranetTitle} · ${_school.slug.toUpperCase()}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            onPressed: _reload,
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
                    l10n.loginStepImport,
                    l10n.loginStepDone,
                  ],
                  activeStep: activeStep,
                  accentColor: c.brandPrimary,
                ),
                const SizedBox(height: BbcSpacing.xs),
                Row(
                  children: [
                    SourceBadge(
                      label: schoolTypeBadge,
                      color: c.brandPrimary,
                      outlined: true,
                    ),
                    const SizedBox(width: BbcSpacing.xs),
                    Expanded(
                      child: Text(
                        (_currentUrl?.host.isNotEmpty ?? false)
                            ? _currentUrl!.host
                            : 'intranet.tam.ch',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BbcTypography.caption.copyWith(
                          color: c.inkSecondary,
                        ),
                      ),
                    ),
                    if (_isLoading || _isSyncing) ...[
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
              ],
            ),
          ),
          if (_isLoading || _isSyncing)
            LinearProgressIndicator(
              minHeight: 2,
              color: c.brandPrimary,
              backgroundColor: c.surfaceSubtle,
            )
          else
            const HairlineDivider(),
          LocalAutoLoginBar(
            key: _autoLoginKey,
            store: widget.store,
            serviceKind: _vocational
                ? LoginServiceKind.tamVocational
                : LoginServiceKind.tamBms,
            webViewController: _controller,
          ),
          const HairlineDivider(),
          Container(
            width: double.infinity,
            color: c.surface,
            padding: const EdgeInsets.symmetric(
              horizontal: BbcSpacing.md,
              vertical: BbcSpacing.xs,
            ),
            child: _syncError != null
                ? StatusBanner(
                    severity: StatusSeverity.error,
                    message: _syncError!,
                  )
                : _isSyncing
                    ? StatusBanner(
                        severity: StatusSeverity.info,
                        message: l10n.tamSyncingMessage,
                      )
                    : _syncStatusMessage != null
                        ? StatusBanner(
                            severity: StatusSeverity.info,
                            icon: Icons.check_circle_rounded,
                            message: _syncStatusMessage!,
                            actionTitle: l10n.done,
                            onAction: () => Navigator.of(context).maybePop(),
                          )
                        : Text(
                            instruction,
                            style: BbcTypography.caption.copyWith(
                              color: c.inkSecondary,
                            ),
                          ),
          ),
          const HairlineDivider(),
          Expanded(
            child: IsolatedWebView(
              controller: _controller,
              profileName: _profileName,
              initialUrl: _portalUrl?.toString(),
              onPageStarted: (url) {
                if (!mounted) return;
                final parsed = Uri.tryParse(url);
                setState(() {
                  _isLoading = true;
                  if (parsed != null) _currentUrl = parsed;
                });
              },
              onPageFinished: _handlePageFinished,
              onWebResourceError: (error) {
                if (!mounted) return;
                if (error.errorCode == -999 || error.errorCode == 102) return;
                setState(() {
                  _isLoading = false;
                  _syncError = error.description;
                });
              },
            ),
          ),
          const HairlineDivider(),
          SafeArea(
            top: false,
            child: Container(
              color: c.canvas,
              padding: const EdgeInsets.symmetric(
                horizontal: BbcSpacing.md,
                vertical: BbcSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (_isSyncing || !_isOnTAMHost)
                              ? null
                              : () => _extractAndReport(
                                    includeRemoteFetches: true,
                                  ),
                          style: BbcButtonStyles.primary(context),
                          icon: const Icon(Icons.sync_rounded, size: 17),
                          label: Text(
                            l10n.syncNow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_lastSyncPayload != null) ...[
                        const SizedBox(width: BbcSpacing.sm),
                        Expanded(
                          child: BbcGradientButton(
                            label: l10n.done,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: BbcSpacing.xs),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: _isSyncing ? null : _clearSession,
                      style: BbcButtonStyles.compactNeutral(context),
                      child: Text(clearSessionLabel),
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

/// Shared dual-school (BMS + Berufsschule) TAM Intranet connection editor used by
/// both Onboarding and Settings.
class TAMConnectionsView extends StatelessWidget {
  const TAMConnectionsView({
    super.key,
    required this.store,
  });

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final error = store.tamSync.lastError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _TAMAccountSection(
              store: store,
              vocational: false,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: BbcSpacing.md),
              child: HairlineDivider(),
            ),
            _TAMAccountSection(
              store: store,
              vocational: true,
            ),
            if (error != null && error.isNotEmpty) ...[
              const SizedBox(height: BbcSpacing.sm),
              StatusBanner(
                severity: StatusSeverity.error,
                message: error,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _TAMAccountSection extends StatefulWidget {
  const _TAMAccountSection({
    required this.store,
    required this.vocational,
  });

  final AppStore store;
  final bool vocational;

  @override
  State<_TAMAccountSection> createState() => _TAMAccountSectionState();
}

class _TAMAccountSectionState extends State<_TAMAccountSection> {
  late final TextEditingController _icsController;

  String get _currentIcsUrl => widget.vocational
      ? widget.store.preferences.tam.vocationalICSURL
      : widget.store.preferences.tam.stundenplanICSURL;

  @override
  void initState() {
    super.initState();
    _icsController = TextEditingController(text: _currentIcsUrl);
  }

  @override
  void didUpdateWidget(covariant _TAMAccountSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final latest = _currentIcsUrl;
    if (_icsController.text != latest) {
      _icsController.text = latest;
    }
  }

  @override
  void dispose() {
    _icsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.bbcColors;
    final l10n = L10n(widget.store.preferences.language);
    final tam = widget.store.preferences.tam;
    final connected =
        widget.vocational ? tam.vocationalIsConnected : tam.isConnected;
    final selectedSlug =
        widget.vocational ? tam.vocationalSchoolSlug : tam.schoolSlug;

    final schools = List<TAMSchool>.from(TAMSchoolCatalog.allSchools);
    if (!schools.any((s) => s.slug == selectedSlug)) {
      schools.insert(0, TAMSchoolCatalog.schoolForSlug(selectedSlug));
    }

    final sectionLabel = widget.vocational
        ? (widget.store.preferences.language == AppLanguage.german
            ? 'Berufsschule'
            : 'Vocational School')
        : 'BMS';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                sectionLabel,
                style: BbcTypography.cardTitle.copyWith(color: c.inkPrimary),
              ),
            ),
            SourceBadge(
              label: connected ? l10n.connected : l10n.notConnected,
              color: connected ? c.positive : c.inkTertiary,
              outlined: true,
            ),
          ],
        ),
        const SizedBox(height: BbcSpacing.sm),
        DropdownButtonFormField<String>(
          initialValue: selectedSlug,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l10n.tamSchoolPickerLabel,
            labelStyle: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
          items: [
            for (final school in schools)
              DropdownMenuItem<String>(
                value: school.slug,
                child: Text(
                  '${school.name} (${school.slug.toUpperCase()})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BbcTypography.body.copyWith(color: c.inkPrimary),
                ),
              ),
          ],
          onChanged: (slug) {
            if (slug == null) return;
            widget.store.updatePreferences((prefs) {
              if (widget.vocational) {
                prefs.tam.vocationalSchoolSlug = slug;
                prefs.tam.vocationalIsConnected = false;
              } else {
                prefs.tam.schoolSlug = slug;
                prefs.tam.isConnected = false;
              }
            });
          },
        ),
        const SizedBox(height: BbcSpacing.sm),
        FilledButton(
          onPressed: () =>
              widget.store.openTAMLoginAndSync(vocational: widget.vocational),
          style: BbcButtonStyles.primary(context),
          child: Text(l10n.tamSignInAndSync),
        ),
        const SizedBox(height: BbcSpacing.sm),
        TextField(
          controller: _icsController,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          style: BbcTypography.body.copyWith(color: c.inkPrimary),
          decoration: InputDecoration(
            hintText: l10n.tamICSPlaceholder,
            hintStyle: BbcTypography.caption.copyWith(color: c.inkTertiary),
          ),
          onChanged: (value) {
            widget.store.updatePreferences((prefs) {
              if (widget.vocational) {
                prefs.tam.vocationalICSURL = value;
              } else {
                prefs.tam.stundenplanICSURL = value;
              }
            });
          },
        ),
        const SizedBox(height: BbcSpacing.xs),
        Wrap(
          spacing: BbcSpacing.xs,
          runSpacing: BbcSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton(
              onPressed: () =>
                  unawaited(widget.store.refreshTAMStundenplan()),
              style: BbcButtonStyles.compactNeutral(context),
              child: Text(l10n.saveAndSync),
            ),
            if (connected)
              OutlinedButton(
                onPressed: () => unawaited(
                  widget.store
                      .disconnectTAMAccount(vocational: widget.vocational),
                ),
                style: BbcButtonStyles.compactNeutral(context),
                child: Text(l10n.signOut),
              ),
          ],
        ),
      ],
    );
  }
}
