import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/bbc_theme.dart';

/// Details for an intercepted URL navigation inside [IsolatedWebView].
@immutable
class IsolatedInterceptedUrl {
  const IsolatedInterceptedUrl({
    required this.url,
    required this.scheme,
    required this.isMainFrame,
  });

  final String url;
  final String scheme;
  final bool isMainFrame;
}

/// Details for a standard navigation request inside [IsolatedWebView].
@immutable
class IsolatedNavigationRequest {
  const IsolatedNavigationRequest({
    required this.url,
    required this.isMainFrame,
  });

  final String url;
  final bool isMainFrame;
}

/// Main-frame web resource loading error from [IsolatedWebView].
@immutable
class IsolatedWebResourceError {
  const IsolatedWebResourceError({
    this.url,
    required this.errorCode,
    required this.description,
  });

  final String? url;
  final int errorCode;
  final String description;
}

/// Imperative controller for an attached [IsolatedWebView] platform view.
class IsolatedWebViewController extends ChangeNotifier {
  static const String viewType = 'ch.bbcag.student/isolated_webview';
  static const String adminChannelName = 'ch.bbcag.student/isolated_webview_admin';
  static const MethodChannel _adminChannel = MethodChannel(adminChannelName);

  MethodChannel? _channel;
  int? _viewId;
  String? _profileName;

  bool get isAttached => _channel != null;
  int? get viewId => _viewId;

  void _attach(int viewId, MethodChannel channel, String? profileName) {
    _viewId = viewId;
    _channel = channel;
    _profileName = profileName;
    notifyListeners();
  }

  void _detach(MethodChannel channel) {
    if (_channel == channel) {
      _channel = null;
      _viewId = null;
      notifyListeners();
    }
  }

  MethodChannel _requireChannel() {
    final ch = _channel;
    if (ch == null) {
      throw StateError('IsolatedWebViewController is not attached to a platform view.');
    }
    return ch;
  }

  /// Loads [url] with optional HTTP [headers].
  Future<bool> loadUrl(String url, {Map<String, String>? headers}) async {
    final result = await _requireChannel().invokeMethod<bool>('loadUrl', <String, dynamic>{
      'url': url,
      if (headers != null && headers.isNotEmpty) 'headers': headers,
    });
    return result ?? false;
  }

  /// Evaluates synchronous JavaScript and returns its JSON-encoded string result.
  Future<String?> evaluateJavascript(String script) async {
    return _requireChannel().invokeMethod<String>('evaluateJavascript', <String, dynamic>{
      'script': script,
    });
  }

  /// Evaluates an async JavaScript [functionBody] with optional [arguments] and resolves its value.
  Future<dynamic> callAsyncJavaScript(
    String functionBody, {
    Map<String, dynamic>? arguments,
  }) async {
    return _requireChannel().invokeMethod<dynamic>('callAsyncJavaScript', <String, dynamic>{
      'functionBody': functionBody,
      if (arguments != null) 'arguments': arguments,
    });
  }

  /// Reloads the current page.
  Future<bool> reload() async {
    final result = await _requireChannel().invokeMethod<bool>('reload');
    return result ?? false;
  }

  /// Navigates back if possible.
  Future<bool> goBack() async {
    final result = await _requireChannel().invokeMethod<bool>('goBack');
    return result ?? false;
  }

  /// Returns whether the WebView can navigate back.
  Future<bool> canGoBack() async {
    final result = await _requireChannel().invokeMethod<bool>('canGoBack');
    return result ?? false;
  }

  /// Navigates forward if possible.
  Future<bool> goForward() async {
    final result = await _requireChannel().invokeMethod<bool>('goForward');
    return result ?? false;
  }

  /// Returns whether the WebView can navigate forward.
  Future<bool> canGoForward() async {
    final result = await _requireChannel().invokeMethod<bool>('canGoForward');
    return result ?? false;
  }

  /// Returns the current URL loaded in the WebView.
  Future<String?> getCurrentUrl() async {
    return _requireChannel().invokeMethod<String>('getCurrentUrl');
  }

  /// Clears isolated cookie & storage data for [profileName] (or this view's profile).
  Future<bool> clearProfileData({
    String? profileName,
    List<String>? domains,
  }) {
    return clearProfile(
      profileName: profileName ?? _profileName,
      domains: domains,
    );
  }

  /// Clears isolated cookie & storage data via the native admin channel.
  static Future<bool> clearProfile({
    String? profileName,
    List<String>? domains,
  }) async {
    final result = await _adminChannel.invokeMethod<bool>(
      'clearProfileData',
      <String, dynamic>{
        if (profileName != null) 'profileName': profileName,
        if (domains != null) 'domains': domains,
      },
    );
    return result ?? false;
  }

  /// Reads cookies for [url] from the isolated WebView profile [profileName]
  /// (or the default WebView cookie store if [profileName] is null/empty).
  static Future<String?> getCookies({
    String? profileName,
    required String url,
  }) async {
    try {
      return await _adminChannel.invokeMethod<String>(
        'getCookies',
        <String, dynamic>{
          if (profileName != null && profileName.isNotEmpty)
            'profileName': profileName,
          'url': url,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Reusable isolated native WebView widget wrapping Android WebView multi-profile
/// (`AndroidView`) and iOS non-persistent `WKWebView` (`UiKitView`) via `ch.bbcag.student/isolated_webview`.
class IsolatedWebView extends StatefulWidget {
  const IsolatedWebView({
    super.key,
    this.profileName,
    this.initialUrl,
    this.interceptSchemes = const [],
    this.interceptHost,
    this.interceptPathPrefix,
    this.userAgent,
    this.controller,
    this.onControllerCreated,
    this.onPageStarted,
    this.onPageFinished,
    this.onInterceptedUrl,
    this.onNavigationRequest,
    this.onWebResourceError,
    this.gestureRecognizers,
    this.fallbackMessage =
        'Embedded authentication WebView is only available on Android and iOS devices.',
  });

  final String? profileName;
  final String? initialUrl;
  final List<String> interceptSchemes;
  final String? interceptHost;
  final String? interceptPathPrefix;
  final String? userAgent;

  final IsolatedWebViewController? controller;
  final ValueChanged<IsolatedWebViewController>? onControllerCreated;

  final ValueChanged<String>? onPageStarted;
  final ValueChanged<String>? onPageFinished;
  final ValueChanged<IsolatedInterceptedUrl>? onInterceptedUrl;
  final ValueChanged<IsolatedNavigationRequest>? onNavigationRequest;
  final ValueChanged<IsolatedWebResourceError>? onWebResourceError;

  final Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers;
  final String fallbackMessage;

  @override
  State<IsolatedWebView> createState() => _IsolatedWebViewState();
}

class _IsolatedWebViewState extends State<IsolatedWebView> {
  IsolatedWebViewController? _internalController;
  MethodChannel? _channel;

  IsolatedWebViewController get _effectiveController =>
      widget.controller ?? (_internalController ??= IsolatedWebViewController());

  Map<String, dynamic> get _creationParams {
    return <String, dynamic>{
      if (widget.profileName != null && widget.profileName!.isNotEmpty)
        'profileName': widget.profileName,
      if (widget.initialUrl != null && widget.initialUrl!.isNotEmpty)
        'initialUrl': widget.initialUrl,
      if (widget.interceptSchemes.isNotEmpty)
        'interceptSchemes': widget.interceptSchemes,
      if (widget.interceptHost != null && widget.interceptHost!.isNotEmpty)
        'interceptHost': widget.interceptHost,
      if (widget.interceptPathPrefix != null && widget.interceptPathPrefix!.isNotEmpty)
        'interceptPathPrefix': widget.interceptPathPrefix,
      if (widget.userAgent != null && widget.userAgent!.isNotEmpty)
        'userAgent': widget.userAgent,
    };
  }

  void _onPlatformViewCreated(int viewId) {
    final oldChannel = _channel;
    if (oldChannel != null) {
      oldChannel.setMethodCallHandler(null);
      _effectiveController._detach(oldChannel);
    }

    final channel = MethodChannel('${IsolatedWebViewController.viewType}_$viewId');
    _channel = channel;
    channel.setMethodCallHandler(_handleMethodCall);

    final controller = _effectiveController;
    controller._attach(viewId, channel, widget.profileName);
    widget.onControllerCreated?.call(controller);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    final rawArgs = call.arguments;
    final args = rawArgs is Map ? Map<Object?, Object?>.from(rawArgs) : const <Object?, Object?>{};

    switch (call.method) {
      case 'onPageStarted':
        final url = args['url']?.toString();
        if (url != null) {
          widget.onPageStarted?.call(url);
        }
        return null;
      case 'onPageFinished':
        final url = args['url']?.toString();
        if (url != null) {
          widget.onPageFinished?.call(url);
        }
        return null;
      case 'onInterceptedUrl':
        final url = args['url']?.toString() ?? '';
        final scheme = args['scheme']?.toString() ?? '';
        final isMainFrame = args['isMainFrame'] as bool? ?? true;
        widget.onInterceptedUrl?.call(
          IsolatedInterceptedUrl(
            url: url,
            scheme: scheme,
            isMainFrame: isMainFrame,
          ),
        );
        return null;
      case 'onNavigationRequest':
        final url = args['url']?.toString() ?? '';
        final isMainFrame = args['isMainFrame'] as bool? ?? true;
        widget.onNavigationRequest?.call(
          IsolatedNavigationRequest(
            url: url,
            isMainFrame: isMainFrame,
          ),
        );
        return null;
      case 'onWebResourceError':
        final url = args['url']?.toString();
        final rawCode = args['errorCode'];
        final errorCode = rawCode is int ? rawCode : int.tryParse('$rawCode') ?? -1;
        final description = args['description']?.toString() ?? 'Unknown error';
        widget.onWebResourceError?.call(
          IsolatedWebResourceError(
            url: url,
            errorCode: errorCode,
            description: description,
          ),
        );
        return null;
      default:
        return null;
    }
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      channel.setMethodCallHandler(null);
      _effectiveController._detach(channel);
      _channel = null;
    }
    _internalController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidView(
        viewType: IsolatedWebViewController.viewType,
        creationParams: _creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onPlatformViewCreated,
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        gestureRecognizers: widget.gestureRecognizers,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return UiKitView(
        viewType: IsolatedWebViewController.viewType,
        creationParams: _creationParams,
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onPlatformViewCreated,
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        gestureRecognizers: widget.gestureRecognizers,
      );
    }

    final c = context.bbcColors;
    return Container(
      color: c.surface,
      padding: const EdgeInsets.all(BbcSpacing.lg),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.web_asset_off_rounded, size: 28, color: c.inkTertiary),
          const SizedBox(height: BbcSpacing.xs),
          Text(
            widget.fallbackMessage,
            textAlign: TextAlign.center,
            style: BbcTypography.caption.copyWith(color: c.inkSecondary),
          ),
        ],
      ),
    );
  }
}
