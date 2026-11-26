import 'package:flutter/services.dart';

/// Platform channel bridge for Android/iOS system integrations and isolated WebView profile cleanup.
class NativeSystemBridge {
  NativeSystemBridge({
    this.enablePlatformChannels = true,
    MethodChannel? systemChannel,
    MethodChannel? webViewAdminChannel,
  })  : _systemChannel =
            systemChannel ?? const MethodChannel('ch.bbcag.student/system'),
        _webViewAdminChannel = webViewAdminChannel ??
            const MethodChannel('ch.bbcag.student/isolated_webview_admin');

  final bool enablePlatformChannels;
  final MethodChannel _systemChannel;
  final MethodChannel _webViewAdminChannel;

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
