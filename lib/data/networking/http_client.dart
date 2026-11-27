import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

enum HttpErrorKind {
  invalidURL,
  networkUnavailable,
  timedOut,
  unauthorized,
  forbidden,
  rateLimited,
  httpStatus,
  decodingFailed,
  cancelled,
}

/// Typed networking error matching Swift `HTTPError` semantics.
class HttpError implements Exception {
  const HttpError._(
    this.kind, {
    this.statusCode,
    this.detail,
  });

  const HttpError.invalidURL() : this._(HttpErrorKind.invalidURL);

  const HttpError.networkUnavailable()
      : this._(HttpErrorKind.networkUnavailable);

  const HttpError.timedOut() : this._(HttpErrorKind.timedOut);

  const HttpError.unauthorized() : this._(HttpErrorKind.unauthorized);

  const HttpError.forbidden() : this._(HttpErrorKind.forbidden);

  const HttpError.rateLimited({int? retryAfterSeconds})
      : this._(
          HttpErrorKind.rateLimited,
          statusCode: 429,
          detail: retryAfterSeconds != null ? '$retryAfterSeconds' : null,
        );

  const HttpError.httpStatus(int code, [String? detail])
      : this._(HttpErrorKind.httpStatus, statusCode: code, detail: detail);

  const HttpError.decodingFailed(String detail)
      : this._(HttpErrorKind.decodingFailed, detail: detail);

  const HttpError.cancelled() : this._(HttpErrorKind.cancelled);

  final HttpErrorKind kind;
  final int? statusCode;
  final String? detail;

  String get errorDescription {
    switch (kind) {
      case HttpErrorKind.invalidURL:
        return 'The requested URL is invalid.';
      case HttpErrorKind.networkUnavailable:
        return 'No internet connection. Showing locally cached data where available.';
      case HttpErrorKind.timedOut:
        return 'The server took too long to respond.';
      case HttpErrorKind.unauthorized:
        return 'Your session has expired. Please sign in again.';
      case HttpErrorKind.forbidden:
        return 'You do not have permission to access this resource.';
      case HttpErrorKind.rateLimited:
        final secs = int.tryParse(detail ?? '');
        if (secs != null && secs > 0) {
          return 'Rate limit reached. Retrying automatically in ${secs}s.';
        }
        return 'Rate limit reached. Waiting before retrying.';
      case HttpErrorKind.httpStatus:
        final code = statusCode ?? 0;
        final text = detail?.trim();
        if (text != null && text.isNotEmpty) {
          return 'Server error ($code): $text';
        }
        return 'Server returned HTTP status $code.';
      case HttpErrorKind.decodingFailed:
        return 'Unexpected response format: ${detail ?? ''}';
      case HttpErrorKind.cancelled:
        return 'Request was cancelled.';
    }
  }

  @override
  String toString() => errorDescription;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HttpError &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          statusCode == other.statusCode &&
          detail == other.detail;

  @override
  int get hashCode => Object.hash(kind, statusCode, detail);
}

/// Shared HTTP networking primitive with consistent status, host rate-limit backoff,
/// concurrent GET coalescing, and transport error mapping.
class HttpClient {
  HttpClient({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 20),
    this.downloadTimeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration requestTimeout;
  final Duration downloadTimeout;
  final Map<String, Future<Uint8List>> _inFlightGets = {};
  final Map<String, DateTime> _hostBackoffUntil = {};
  final Map<String, int> _hostRateLimitHits = {};
  int _downloadSeq = 0;

  Future<Uint8List> getData(
    Uri url, {
    Map<String, String> headers = const {},
    String defaultAccept = 'application/json',
  }) {
    final mergedHeaders = <String, String>{
      'Accept': defaultAccept,
      ...headers,
    };
    final key =
        '${url.toString()}|$defaultAccept|${mergedHeaders['Authorization'] ?? ''}|${mergedHeaders['Cookie'] ?? ''}';
    final existing = _inFlightGets[key];
    if (existing != null) {
      return existing;
    }

    late final Future<Uint8List> future;
    future = _send(
      url,
      () => _client.get(url, headers: mergedHeaders).timeout(requestTimeout),
    ).then((response) => response.bodyBytes).whenComplete(() {
      if (identical(_inFlightGets[key], future)) {
        _inFlightGets.remove(key);
      }
    });
    _inFlightGets[key] = future;
    return future;
  }

  Future<Uint8List> postForm(
    Uri url, {
    required List<(String, String)> parameters,
    Map<String, String> headers = const {},
  }) async {
    final mergedHeaders = <String, String>{
      'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
      'Accept': 'application/json',
      ...headers,
    };

    final body = parameters
        .map((entry) => '${_formEncode(entry.$1)}=${_formEncode(entry.$2)}')
        .join('&');

    final response = await _send(
      url,
      () => _client
          .post(url, headers: mergedHeaders, body: body)
          .timeout(requestTimeout),
    );
    return response.bodyBytes;
  }

  Future<Uint8List> postJson(
    Uri url, {
    required Object body,
    Map<String, String> headers = const {},
  }) async {
    final mergedHeaders = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      ...headers,
    };

    final encoded = jsonEncode(body);
    final response = await _send(
      url,
      () => _client
          .post(url, headers: mergedHeaders, body: encoded)
          .timeout(requestTimeout),
    );
    return response.bodyBytes;
  }

  Future<File> downloadFile(
    Uri url, {
    required File destinationFile,
    Map<String, String> headers = const {},
  }) async {
    final response = await _send(
      url,
      () => _client.get(url, headers: headers).timeout(downloadTimeout),
    );

    await destinationFile.parent.create(recursive: true);
    final tempFile = File(
      '${destinationFile.path}.$pid.${identityHashCode(this)}.${DateTime.now().microsecondsSinceEpoch}.${_downloadSeq++}.tmp',
    );
    try {
      await tempFile.writeAsBytes(response.bodyBytes, flush: true);
      try {
        return await tempFile.rename(destinationFile.path);
      } on FileSystemException {
        try {
          await destinationFile.delete();
        } on FileSystemException {
          // Ignore ENOENT / concurrent deletion.
        }
        try {
          return await tempFile.rename(destinationFile.path);
        } on FileSystemException {
          return await destinationFile.writeAsBytes(response.bodyBytes, flush: true);
        }
      }
    } finally {
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
    }
  }

  Future<http.Response> _send(
    Uri url,
    Future<http.Response> Function() execute,
  ) async {
    final host = url.host.toLowerCase();
    if (host.isEmpty) {
      throw const HttpError.invalidURL();
    }
    final now = DateTime.now().toUtc();
    final backoffUntil = _hostBackoffUntil[host];
    if (backoffUntil != null && now.isBefore(backoffUntil)) {
      final remaining = backoffUntil.difference(now).inSeconds.clamp(1, 3600);
      throw HttpError.rateLimited(retryAfterSeconds: remaining);
    }

    try {
      final response = await execute();
      final status = response.statusCode;
      if (status >= 200 && status < 300) {
        _hostBackoffUntil.remove(host);
        _hostRateLimitHits.remove(host);
        return response;
      }
      if (status == 401) {
        throw const HttpError.unauthorized();
      }
      if (status == 403) {
        throw const HttpError.forbidden();
      }
      if (status == 429 ||
          (status == 503 && response.headers.containsKey('retry-after'))) {
        final retrySeconds = _recordRateLimit(host, response.headers['retry-after']);
        throw HttpError.rateLimited(retryAfterSeconds: retrySeconds);
      }
      final snippet = response.body.length > 280
          ? response.body.substring(0, 280).trim()
          : response.body.trim();
      throw HttpError.httpStatus(status, snippet);
    } on HttpError {
      rethrow;
    } on TimeoutException {
      throw const HttpError.timedOut();
    } on SocketException {
      throw const HttpError.networkUnavailable();
    } on http.ClientException catch (e) {
      final msg = e.message.toLowerCase();
      if (msg.contains('timed out')) {
        throw const HttpError.timedOut();
      }
      if (msg.contains('failed host lookup') ||
          msg.contains('connection refused') ||
          msg.contains('network is unreachable') ||
          msg.contains('socketexception')) {
        throw const HttpError.networkUnavailable();
      }
      throw HttpError.httpStatus(0, e.message);
    } catch (e) {
      throw HttpError.httpStatus(0, e.toString());
    }
  }

  int _recordRateLimit(String host, String? retryAfterHeader) {
    final hits = _hostRateLimitHits[host] ?? 0;
    _hostRateLimitHits[host] = hits + 1;

    final parsedHeader = int.tryParse((retryAfterHeader ?? '').trim());
    final int seconds;
    if (parsedHeader != null && parsedHeader > 0) {
      seconds = parsedHeader.clamp(15, 900);
    } else {
      final exp = 60 * (1 << (hits > 4 ? 4 : hits));
      seconds = exp.clamp(60, 900);
    }
    _hostBackoffUntil[host] =
        DateTime.now().toUtc().add(Duration(seconds: seconds));
    return seconds;
  }

  static String _formEncode(String value) {
    return Uri.encodeQueryComponent(value).replaceAll('+', '%20');
  }

  void close() {
    _client.close();
  }
}
