import 'dart:convert';

import '../networking/http_client.dart';
import 'moodle_auth_service.dart';

/// Low-level Moodle Web Services REST client (`/webservice/rest/server.php`).
/// Explicitly inspects Moodle's HTTP-200 JSON error envelopes before decoding target DTOs.
class MoodleAPIClient {
  MoodleAPIClient({
    required HttpClient httpClient,
    required MoodleAuthService authService,
  })  : _httpClient = httpClient,
        _authService = authService;

  final HttpClient _httpClient;
  final MoodleAuthService _authService;

  static final Uri? _restEndpoint =
      Uri.tryParse('${MoodleAuthService.baseURL}/webservice/rest/server.php');

  Future<T> call<T>(
    String function,
    T Function(dynamic json) decoder, {
    List<(String, String)> arguments = const [],
  }) async {
    final endpoint = _restEndpoint;
    if (endpoint == null) {
      throw const HttpError.invalidURL();
    }

    final session = await _authService.currentSession();
    if (session == null || session.token.isEmpty) {
      throw const HttpError.unauthorized();
    }

    final params = <(String, String)>[
      ('wstoken', session.token),
      ('wsfunction', function),
      ('moodlewsrestformat', 'json'),
      ...arguments,
    ];

    final data = await _httpClient.postForm(endpoint, parameters: params);
    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(data));
    } catch (e) {
      throw HttpError.decodingFailed('Moodle $function: $e');
    }

    _validateNoMoodleException(decoded);

    try {
      return decoder(decoded);
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed('Moodle $function: $e');
    }
  }

  Future<Uri?> authenticatedFileURL(String rawURLString) async {
    final session = await _authService.currentSession();
    if (session == null || session.token.isEmpty) return null;
    final uri = Uri.tryParse(rawURLString);
    if (uri == null) return null;

    final updatedParams = Map<String, String>.from(uri.queryParameters);
    updatedParams['token'] = session.token;
    return uri.replace(queryParameters: updatedParams);
  }

  void _validateNoMoodleException(dynamic decoded) {
    if (decoded is! Map<String, dynamic>) return;
    final exception = decoded['exception'] as String?;
    final errorCode = decoded['errorcode'] as String?;
    if (exception == null && errorCode == null) return;

    final code = (errorCode ?? '').toLowerCase();
    final message =
        (decoded['message'] as String?) ?? exception ?? 'Moodle Web Service error.';

    switch (code) {
      case 'invalidtoken':
      case 'expiredtoken':
      case 'invalidlogin':
      case 'usernotconfirmed':
        throw const HttpError.unauthorized();
      case 'accessexception':
      case 'nopermission':
        throw const HttpError.forbidden();
      default:
        throw HttpError.httpStatus(400, message);
    }
  }
}
