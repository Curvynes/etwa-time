import 'package:flutter/services.dart';

/// Platform channel bridge for Android/iOS system integrations and isolated WebView profile cleanup.
class NativeSystemBridge {
  NativeSystemBridge({
    this.enablePlatformChannels = true,
    MethodChannel? systemChannel,
    MethodChannel? webViewAdminChannel,
    MethodChannel? deepLinkChannel,
  })  : _systemChannel =
            systemChannel ?? const MethodChannel('ch.bbcag.student/system'),
        _webViewAdminChannel = webViewAdminChannel ??
            const MethodChannel('ch.bbcag.student/isolated_webview_admin'),
        _deepLinkChannel =
            deepLinkChannel ?? const MethodChannel('ch.bbcag.student/deep_links');

  final bool enablePlatformChannels;
  final MethodChannel _systemChannel;
  final MethodChannel _webViewAdminChannel;
  final MethodChannel _deepLinkChannel;

  Future<String?> getInitialDeepLink() async {
    if (!enablePlatformChannels) return null;
    try {
      return await _deepLinkChannel.invokeMethod<String>('getInitialLink');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void listenDeepLinks(void Function(String url) onLink) {
    if (!enablePlatformChannels) return;
    try {
      _deepLinkChannel.setMethodCallHandler((call) async {
        if (call.method == 'onLink') {
          final raw = call.arguments;
          if (raw is String && raw.isNotEmpty) {
            onLink(raw);
          }
        }
      });
    } on MissingPluginException {
      // Headless test environment.
    } on PlatformException {
      // Ignore platform channel errors.
    }
  }

  Future<bool> isLowPowerMode() async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel.invokeMethod<bool>('isLowPowerMode');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> scheduleBackgroundRefresh({
    required int earliestDelayMinutes,
    int? periodicIntervalMinutes,
    int? callbackHandle,
  }) async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel.invokeMethod<bool>(
        'scheduleBackgroundRefresh',
        <String, dynamic>{
          'earliestDelayMinutes': earliestDelayMinutes < 1 ? 1 : earliestDelayMinutes,
          if (periodicIntervalMinutes != null)
            'periodicIntervalMinutes': periodicIntervalMinutes,
          if (callbackHandle != null) 'callbackHandle': callbackHandle,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> cancelBackgroundRefresh() async {
    if (!enablePlatformChannels) return false;
    try {
      final result =
          await _systemChannel.invokeMethod<bool>('cancelBackgroundRefresh');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openFile({
    required String path,
    String? mimeType,
  }) async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel.invokeMethod<bool>(
        'openFile',
        <String, dynamic>{
          'path': path,
          if (mimeType != null && mimeType.isNotEmpty) 'mimeType': mimeType,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> saveJsonExport({
    required String fileName,
    required String content,
  }) async {
    if (!enablePlatformChannels) return null;
    try {
      return await _systemChannel.invokeMethod<String>(
        'saveJsonExport',
        <String, dynamic>{
          'fileName': fileName,
          'content': content,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> canInstallPackages() async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel.invokeMethod<bool>('canInstallPackages');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> openInstallUnknownAppsSettings() async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel
          .invokeMethod<bool>('openInstallUnknownAppsSettings');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String> installApk(String path) async {
    if (!enablePlatformChannels) return 'failed';
    try {
      final result = await _systemChannel.invokeMethod<String>(
        'installApk',
        <String, dynamic>{'path': path},
      );
      return result ?? 'failed';
    } on MissingPluginException {
      return 'failed';
    } on PlatformException {
      return 'failed';
    }
  }

  Future<bool> updateHomeWidgets(String snapshotJson) async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _systemChannel.invokeMethod<bool>(
        'updateHomeWidgets',
        <String, dynamic>{'snapshotJson': snapshotJson},
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> clearIsolatedWebViewProfile({
    String? profileName,
    List<String>? domains,
  }) async {
    if (!enablePlatformChannels) return false;
    try {
      final result = await _webViewAdminChannel.invokeMethod<bool>(
        'clearProfileData',
        <String, dynamic>{
          if (profileName != null && profileName.isNotEmpty)
            'profileName': profileName,
          if (domains != null && domains.isNotEmpty) 'domains': domains,
        },
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> getIsolatedWebViewCookies({
    String? profileName,
    required String url,
  }) async {
    if (!enablePlatformChannels) return null;
    try {
      return await _webViewAdminChannel.invokeMethod<String>(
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
