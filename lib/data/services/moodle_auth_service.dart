import 'dart:convert';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';
import '../persistence/secure_token_store.dart';
import 'native_system_bridge.dart';

enum MoodleAuthErrorKind {
  invalidLaunchURL,
  invalidCallbackURL,
  signatureMismatch,
  missingToken,
  userCancelled,
  invalidCredentials,
}

class MoodleAuthError implements Exception {
  const MoodleAuthError._(this.kind, [this.message]);

  const MoodleAuthError.invalidLaunchURL()
      : this._(MoodleAuthErrorKind.invalidLaunchURL);

  const MoodleAuthError.invalidCallbackURL()
      : this._(MoodleAuthErrorKind.invalidCallbackURL);

  const MoodleAuthError.signatureMismatch()
      : this._(MoodleAuthErrorKind.signatureMismatch);

  const MoodleAuthError.missingToken()
      : this._(MoodleAuthErrorKind.missingToken);

  const MoodleAuthError.userCancelled()
      : this._(MoodleAuthErrorKind.userCancelled);

  const MoodleAuthError.invalidCredentials(String message)
      : this._(MoodleAuthErrorKind.invalidCredentials, message);

  final MoodleAuthErrorKind kind;
  final String? message;

  String get errorDescription {
    switch (kind) {
      case MoodleAuthErrorKind.invalidLaunchURL:
        return 'Could not construct Moodle SSO launch URL.';
      case MoodleAuthErrorKind.invalidCallbackURL:
        return 'Moodle returned an unexpected authentication callback.';
      case MoodleAuthErrorKind.signatureMismatch:
        return 'Moodle SSO signature verification failed.';
      case MoodleAuthErrorKind.missingToken:
        return 'Moodle did not return a Web Services token.';
      case MoodleAuthErrorKind.userCancelled:
        return 'Moodle sign-in was cancelled.';
      case MoodleAuthErrorKind.invalidCredentials:
        return message ?? 'Invalid Moodle credentials.';
    }
  }

  @override
  String toString() => errorDescription;
}

class MoodleLaunchRequest {
  const MoodleLaunchRequest({
    required this.url,
    required this.passport,
  });

  final Uri url;
  final String passport;
}

/// Manages BBCAG Moodle authentication via Moodle Mobile SSO (Office 365 OIDC)
/// and local Moodle token exchange (`/login/token.php`).
class MoodleAuthService {
  MoodleAuthService({
    required HttpClient httpClient,
    required SecureTokenStoring tokenStore,
    NativeSystemBridge? systemBridge,
  })  : _httpClient = httpClient,
        _tokenStore = tokenStore,
        _systemBridge = systemBridge;

  static const String baseURL = 'https://moodle.bbcag.ch';
  static const String urlScheme = 'bbcstudent';
  static const String _storageKey = 'moodle.ws.session';

  final HttpClient _httpClient;
  final SecureTokenStoring _tokenStore;
  final NativeSystemBridge? _systemBridge;

  MoodleSession? _cachedSession;
  bool _hasLoadedFromStore = false;

  Future<MoodleSession?> currentSession() async {
    if (!_hasLoadedFromStore) {
      _hasLoadedFromStore = true;
      _cachedSession = await _tokenStore.loadJson(
        _storageKey,
        MoodleSession.fromJson,
      );
    }
    return _cachedSession;
  }

  MoodleSession? get cachedSessionSync => _cachedSession;

  Future<void> saveSession(MoodleSession session) async {
    _cachedSession = session;
    _hasLoadedFromStore = true;
    await _tokenStore.saveJson(_storageKey, session, (s) => s.toJson());
  }

  Future<void> logout() async {
    _cachedSession = null;
    _hasLoadedFromStore = true;
    await _tokenStore.delete(_storageKey);
    await _systemBridge?.clearIsolatedWebViewProfile(
      profileName: 'moodle',
      domains: const ['moodle.bbcag.ch'],
    );
  }

  /// Constructs Moodle's Mobile SSO launch URL and passport for the interactive WebView flow.
  MoodleLaunchRequest buildLaunchUrl({String? passport}) {
    final resolvedPassport = passport ?? PKCEPair.randomPassport();
    final launchUri = Uri.tryParse('$baseURL/admin/tool/mobile/launch.php');
    if (launchUri == null) {
      throw const MoodleAuthError.invalidLaunchURL();
    }
    final url = launchUri.replace(
      queryParameters: {
        'service': 'moodle_mobile_app',
        'passport': resolvedPassport,
        'urlscheme': urlScheme,
      },
    );
    return MoodleLaunchRequest(url: url, passport: resolvedPassport);
  }

  /// Completes Moodle SSO login from the intercepted `bbcstudent://token=...` callback URL
  /// (prefer passing the raw [String] URL so `Uri.parse` does not lowercase the authority/Base64 payload).
  Future<MoodleSession> completeSSOCallback(
    Object callbackUrl, {
    required String expectedPassport,
    String siteURL = baseURL,
  }) async {
    final parsed = parseSSOCallback(
      callbackUrl,
      expectedPassport: expectedPassport,
      siteURL: siteURL,
    );
    final session = MoodleSession(
      token: parsed.token,
      privateToken: parsed.privateToken,
      siteName: 'Bbc Moodle',
    );
    await saveSession(session);
    return session;
  }

  Future<MoodleSession> completeSSOCallbackUrl(
    String rawCallbackUrl, {
    required String expectedPassport,
    String siteURL = baseURL,
  }) {
    return completeSSOCallback(
      rawCallbackUrl,
      expectedPassport: expectedPassport,
      siteURL: siteURL,
    );
  }

  /// Fallback local credential login (`showloginform = 1`).
  /// Passwords are never saved; only the returned `wstoken` is kept in secure storage.
  Future<MoodleSession> signInWithCredentials({
    required String username,
    required String password,
  }) async {
    final url = Uri.tryParse('$baseURL/login/token.php');
    if (url == null) {
      throw const MoodleAuthError.invalidLaunchURL();
    }

    final cleanUsername = username.trim();
    final data = await _httpClient.postForm(
      url,
      parameters: [
        ('username', cleanUsername),
        ('password', password),
        ('service', 'moodle_mobile_app'),
      ],
    );

    final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(data));
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
    if (decoded is! Map<String, dynamic>) {
      throw const HttpError.decodingFailed('Expected Moodle token JSON object.');
    }

    final error = decoded['error'] as String?;
    if (error != null && error.isNotEmpty) {
      throw MoodleAuthError.invalidCredentials(error);
    }

    final token = decoded['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const MoodleAuthError.missingToken();
    }

    final privateToken = decoded['privatetoken'] as String?;
    final session = MoodleSession(
      token: token,
      privateToken:
          (privateToken != null && privateToken.isNotEmpty) ? privateToken : null,
      username: cleanUsername,
      siteName: 'Bbc Moodle',
    );
    await saveSession(session);
    return session;
  }

  /// Pure, unit-testable parser for Moodle's
  /// `urlscheme://token=<base64(md5(site+passport):::wstoken:::privatetoken)>` callback.
  /// Accepts either a raw [String] URL (preferred, preserving Base64 casing) or a [Uri].
  static ({String token, String? privateToken}) parseSSOCallback(
    Object url, {
    required String expectedPassport,
    String siteURL = baseURL,
  }) {
    final raw = url is String ? url : url.toString();
    return parseSSOCallbackUrl(
      raw,
      expectedPassport: expectedPassport,
      siteURL: siteURL,
    );
  }

  /// Parses a raw Moodle SSO callback string without `Uri.parse` lowercasing the `token=` authority.
  static ({String token, String? privateToken}) parseSSOCallbackUrl(
    String rawUrl, {
    required String expectedPassport,
    String siteURL = baseURL,
  }) {
    String? rawEncoded;
    final absolute = rawUrl.trim();

    final tokenIndex = absolute.indexOf('token=');
    if (tokenIndex >= 0) {
      var tail = absolute.substring(tokenIndex + 'token='.length);
      tail = tail.split('&').first.split('#').first;
      rawEncoded = Uri.decodeComponent(tail);
    } else {
      final parsedUri = Uri.tryParse(absolute);
      if (parsedUri != null &&
          parsedUri.host == 'token' &&
          parsedUri.path.isNotEmpty) {
        final trimmedPath = parsedUri.path.replaceAll(RegExp(r'^/+|/+$'), '');
        if (trimmedPath.isNotEmpty) {
          rawEncoded = Uri.decodeComponent(trimmedPath);
        }
      }
    }

    if (rawEncoded == null || rawEncoded.isEmpty) {
      throw const MoodleAuthError.invalidCallbackURL();
    }

    var base64Str = rawEncoded.replaceAll('-', '+').replaceAll('_', '/');
    final remainder = base64Str.length % 4;
    if (remainder > 0) {
      base64Str += '=' * (4 - remainder);
    }

    final String decodedString;
    try {
      final decodedBytes = base64Decode(base64Str);
      decodedString = utf8.decode(decodedBytes);
    } catch (_) {
      throw const MoodleAuthError.invalidCallbackURL();
    }

    final parts = decodedString.split(':::');
    if (parts.length < 2) {
      throw const MoodleAuthError.invalidCallbackURL();
    }

    final receivedSignature = parts[0].toLowerCase();
    final normalizedSite = siteURL.replaceAll(RegExp(r'^/+|/+$'), '');
    final expectedA = PKCEPair.md5Hex('$normalizedSite$expectedPassport');
    final expectedB = PKCEPair.md5Hex('$normalizedSite/$expectedPassport');

    if (receivedSignature != expectedA && receivedSignature != expectedB) {
      throw const MoodleAuthError.signatureMismatch();
    }

    final token = parts[1];
    if (token.isEmpty) {
      throw const MoodleAuthError.missingToken();
    }

    final privateToken =
        parts.length >= 3 && parts[2].isNotEmpty ? parts[2] : null;
    return (token: token, privateToken: privateToken);
  }
}
