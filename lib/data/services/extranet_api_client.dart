import 'dart:convert';
import 'dart:typed_data';

import '../networking/http_client.dart';
import 'extranet_auth_service.dart';

/// Authenticated REST client for `https://api.extranet.bbcag.ch` with automatic
/// Bearer injection and single-retry 401 token refresh.
class ExtranetAPIClient {
  ExtranetAPIClient({
    required HttpClient httpClient,
    required ExtranetAuthService authService,
  })  : _httpClient = httpClient,
        _authService = authService;

  final HttpClient _httpClient;
  final ExtranetAuthService _authService;

  Future<T> get<T>(
    String path,
    T Function(dynamic json) decoder, {
    Map<String, String> queryParameters = const {},
  }) async {
    final baseUrl =
        _authService.currentConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final parsedBase = Uri.tryParse('$baseUrl$normalizedPath');
    if (parsedBase == null) {
      throw const HttpError.invalidURL();
    }

    final url = queryParameters.isEmpty
        ? parsedBase
        : parsedBase.replace(queryParameters: queryParameters);

    final token = await _authService.validAccessToken();
    Uint8List data;
    try {
      data = await _httpClient.getData(
        url,
        headers: {'Authorization': 'Bearer $token'},
      );
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.unauthorized) {
        final refreshed = await _authService.refreshAccessTokenIfNeeded(
          failingToken: token,
        );
        data = await _httpClient.getData(
          url,
          headers: {'Authorization': 'Bearer ${refreshed.accessToken}'},
        );
      } else {
        rethrow;
      }
    }

    try {
      final decoded = jsonDecode(utf8.decode(data));
      return decoder(decoded);
    } catch (e) {
      if (e is HttpError) rethrow;
      throw HttpError.decodingFailed(e.toString());
    }
  }

  Future<T> post<T>(
    String path,
    Object body,
    T Function(dynamic json) decoder,
  ) async {
    final baseUrl =
        _authService.currentConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final url = Uri.tryParse('$baseUrl$normalizedPath');
    if (url == null) {
      throw const HttpError.invalidURL();
    }

    final token = await _authService.validAccessToken();
    Uint8List data;
    try {
      data = await _httpClient.postJson(
        url,
        body: body,
        headers: {'Authorization': 'Bearer $token'},
      );
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.unauthorized) {
        final refreshed = await _authService.refreshAccessTokenIfNeeded(
          failingToken: token,
        );
        data = await _httpClient.postJson(
          url,
          body: body,
          headers: {'Authorization': 'Bearer ${refreshed.accessToken}'},
        );
      } else {
        rethrow;
      }
    }

    try {
      final rawText = utf8.decode(data).trim();
      final decoded = rawText.isEmpty ? <String, dynamic>{} : jsonDecode(rawText);
      return decoder(decoded);
    } catch (e) {
      if (e is HttpError) rethrow;
      throw HttpError.decodingFailed(e.toString());
    }
  }
}
