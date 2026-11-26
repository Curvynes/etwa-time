import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

enum HttpErrorKind {
  invalidURL,
  networkUnavailable,
  timedOut,
  unauthorized,
  forbidden,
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

/// Shared HTTP networking primitive with consistent status and transport error mapping.
class HttpClient {
  HttpClient({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 20),
    this.downloadTimeout = const Duration(seconds: 60),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration requestTimeout;
  final Duration downloadTimeout;

  Future<Uint8List> getData(
    Uri url, {
    Map<String, String> headers = const {},
    String defaultAccept = 'application/json',
  }) async {
    final mergedHeaders = <String, String>{
      'Accept': defaultAccept,
      ...headers,
    };
    final response = await _send(
      () => _client.get(url, headers: mergedHeaders).timeout(requestTimeout),
    );
    return response.bodyBytes;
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
      () => _client
          .post(url, headers: mergedHeaders, body: body)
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
      () => _client.get(url, headers: headers).timeout(downloadTimeout),
    );

    await destinationFile.parent.create(recursive: true);
    final tempFile = File('${destinationFile.path}.tmp');
    await tempFile.writeAsBytes(response.bodyBytes, flush: true);
    if (await destinationFile.exists()) {
      await destinationFile.delete();
    }
    return tempFile.rename(destinationFile.path);
  }

  Future<http.Response> _send(Future<http.Response> Function() execute) async {
    try {
      final response = await execute();
      final status = response.statusCode;
      if (status >= 200 && status < 300) {
        return response;
      }
      if (status == 401) {
        throw const HttpError.unauthorized();
      }
      if (status == 403) {
        throw const HttpError.forbidden();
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

  static String _formEncode(String value) {
    return Uri.encodeQueryComponent(value).replaceAll('+', '%20');
  }

  void close() {
    _client.close();
  }
}
