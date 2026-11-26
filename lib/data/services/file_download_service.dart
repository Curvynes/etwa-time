import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../networking/http_client.dart';

/// Downloads course PDFs and resources into the app cache directory for native viewer hand-off.
class FileDownloadService {
  FileDownloadService({
    required HttpClient httpClient,
    Directory? cacheDirectory,
    this.enablePlatformChannels = true,
  })  : _httpClient = httpClient,
        _explicitCacheDirectory = cacheDirectory;

  final HttpClient _httpClient;
  final Directory? _explicitCacheDirectory;
  final bool enablePlatformChannels;

  Future<Directory> _resolveCacheDir() async {
    if (_explicitCacheDirectory != null) return _explicitCacheDirectory;
    Directory base;
    if (enablePlatformChannels) {
      try {
        base = await getTemporaryDirectory();
      } on MissingPluginException {
        base = Directory.systemTemp;
      } on PlatformException {
        base = Directory.systemTemp;
      }
    } else {
      base = Directory.systemTemp;
    }
    return Directory('${base.path}${Platform.pathSeparator}MoodleFiles');
  }

  Future<File> downloadToCache(
    Uri url, {
    required String suggestedFilename,
    Map<String, String> headers = const {},
  }) async {
    final sanitizedRaw =
        suggestedFilename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final sanitizedName = (sanitizedRaw.isEmpty ||
            sanitizedRaw == '.' ||
            sanitizedRaw == '..')
        ? 'resource'
        : sanitizedRaw;
    final dir = await _resolveCacheDir();
    final destination = File('${dir.path}${Platform.pathSeparator}$sanitizedName');
    return _httpClient.downloadFile(
      url,
      destinationFile: destination,
      headers: headers,
    );
  }
}
