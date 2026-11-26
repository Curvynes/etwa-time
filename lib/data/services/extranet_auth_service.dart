import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';
import '../persistence/secure_token_store.dart';
import 'native_system_bridge.dart';

/// Verified BBCAG Extranet runtime configuration (`https://extranet.bbcag.ch/assets/config/config.json`).
class ExtranetConfig {
  const ExtranetConfig({
    required this.authProvider,
    required this.apiBaseUrl,
    required this.clientId,
    required this.legacyFrontendUrl,
    required this.accountFrontendUrl,
    required this.host,
  });

  final String authProvider;
  final String apiBaseUrl;
  final String clientId;
  final String legacyFrontendUrl;
  final String accountFrontendUrl;
  final String host;

  static const ExtranetConfig defaultConfig = ExtranetConfig(
    authProvider: 'https://api.extranet.bbcag.ch',
    apiBaseUrl: 'https://api.extranet.bbcag.ch',
    clientId: '7R6bulmurfMbXsYQUdOKa1Hg9Z3I5QNq',
    legacyFrontendUrl: 'https://legacy.extranet.bbcag.ch',
    accountFrontendUrl: 'https://account.bbcag.ch',
    host: 'https://extranet.bbcag.ch',
  );

  Uri? get authorizeEndpoint => Uri.tryParse('$authProvider/oauth/auth');
  Uri? get tokenEndpoint => Uri.tryParse('$authProvider/oauth/token');
  Uri? get logoutEndpoint => Uri.tryParse('$authProvider/oauth/logout');

  factory ExtranetConfig.fromJson(Map<String, dynamic> json) {
    return ExtranetConfig(
      authProvider: json['authProvider'] as String? ?? '',
      apiBaseUrl: json['apiBaseUrl'] as String? ?? '',
      clientId: json['clientId'] as String? ?? '',
      legacyFrontendUrl: json['legacyFrontendUrl'] as String? ?? '',
      accountFrontendUrl: json['accountFrontendUrl'] as String? ?? '',
      host: json['host'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'authProvider': authProvider,
        'apiBaseUrl': apiBaseUrl,
        'clientId': clientId,
        'legacyFrontendUrl': legacyFrontendUrl,
        'accountFrontendUrl': accountFrontendUrl,
        'host': host,
      };
}

class ExtranetAuthorizationRequest {
  ExtranetAuthorizationRequest({
    String? id,
    required this.url,
    required this.pkce,
    required this.state,
    required this.redirectURI,
  }) : id = id ?? 'extranet-auth-${++_idCounter}';

  static int _idCounter = 0;

  final String id;
  final Uri url;
  final PKCEPair pkce;
  final String state;
  final String redirectURI;
}

enum ExtranetAuthErrorKind {
  invalidConfiguration,
  missingAuthorizationCode,
  stateMismatch,
  missingRefreshToken,
  authorizationRejected,
  tokenExchangeFailed,
}

class ExtranetAuthError implements Exception {
  const ExtranetAuthError._(this.kind, [this.message]);

  const ExtranetAuthError.invalidConfiguration()
      : this._(ExtranetAuthErrorKind.invalidConfiguration);

  const ExtranetAuthError.missingAuthorizationCode()
      : this._(ExtranetAuthErrorKind.missingAuthorizationCode);

  const ExtranetAuthError.stateMismatch()
      : this._(ExtranetAuthErrorKind.stateMismatch);

  const ExtranetAuthError.missingRefreshToken()
      : this._(ExtranetAuthErrorKind.missingRefreshToken);

  const ExtranetAuthError.authorizationRejected(String message)
      : this._(ExtranetAuthErrorKind.authorizationRejected, message);

  const ExtranetAuthError.tokenExchangeFailed(String message)
      : this._(ExtranetAuthErrorKind.tokenExchangeFailed, message);

  final ExtranetAuthErrorKind kind;
  final String? message;

  String get errorDescription {
    switch (kind) {
      case ExtranetAuthErrorKind.invalidConfiguration:
        return 'Extranet OAuth configuration is invalid.';
      case ExtranetAuthErrorKind.missingAuthorizationCode:
        return 'Extranet login did not return an authorization code.';
      case ExtranetAuthErrorKind.stateMismatch:
        return 'Extranet OAuth state verification failed. Please try signing in again.';
      case ExtranetAuthErrorKind.missingRefreshToken:
        return 'Your Extranet session expired and cannot be refreshed automatically. Please sign in again.';
      case ExtranetAuthErrorKind.authorizationRejected:
        return 'Extranet sign-in error: ${message ?? ''}';
      case ExtranetAuthErrorKind.tokenExchangeFailed:
        return 'Extranet token exchange failed: ${message ?? ''}';
    }
  }

  @override
  String toString() => errorDescription;
}

/// Manages BBCAG Extranet OAuth 2.0 Authorization Code + PKCE (S256) authentication and serialized token refresh.
class ExtranetAuthService {
  ExtranetAuthService({
    required HttpClient httpClient,
    required SecureTokenStoring tokenStore,
    NativeSystemBridge? systemBridge,
  })  : _httpClient = httpClient,
        _tokenStore = tokenStore,
        _systemBridge = systemBridge;

  static const String _storageKey = 'extranet.oauth.token';

  final HttpClient _httpClient;
  final SecureTokenStoring _tokenStore;
  final NativeSystemBridge? _systemBridge;

  ExtranetConfig _config = ExtranetConfig.defaultConfig;
  ExtranetToken? _cachedToken;
  bool _hasLoadedFromStore = false;
  Future<ExtranetToken>? _activeRefreshFuture;
  int _authEpoch = 0;

  ExtranetConfig get currentConfig => _config;

  Future<void> refreshRuntimeConfigIfPossible() async {
    final url = Uri.tryParse('https://extranet.bbcag.ch/assets/config/config.json');
    if (url == null) return;
    try {
      final bytes = await _httpClient.getData(url);
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return;
      final loaded = ExtranetConfig.fromJson(decoded);
      final authScheme = loaded.authorizeEndpoint?.scheme.toLowerCase();
      final tokenScheme = loaded.tokenEndpoint?.scheme.toLowerCase();
      final apiScheme = Uri.tryParse(loaded.apiBaseUrl)?.scheme.toLowerCase();
      if (authScheme == 'https' &&
          tokenScheme == 'https' &&
          apiScheme == 'https' &&
          loaded.clientId.trim().isNotEmpty &&
          loaded.host.trim().isNotEmpty) {
        _config = loaded;
      }
    } catch (_) {
      // Fall back silently to verified default config.
    }
  }

  Future<ExtranetToken?> currentToken() async {
    if (!_hasLoadedFromStore) {
      _hasLoadedFromStore = true;
      _cachedToken = await _tokenStore.loadJson(
        _storageKey,
        ExtranetToken.fromJson,
      );
    }
    return _cachedToken;
  }

  ExtranetToken? get cachedTokenSync => _cachedToken;

  ExtranetAuthorizationRequest buildAuthorizationRequest() {
    final endpoint = _config.authorizeEndpoint;
    if (endpoint == null) {
      throw const ExtranetAuthError.invalidConfiguration();
    }

    final pkce = PKCEPair.generate();
    final state = PKCEPair.randomState();
    final redirectURI = _config.host;

    final url = endpoint.replace(
      queryParameters: {
        'response_type': 'code',
        'client_id': _config.clientId,
        'redirect_uri': redirectURI,
        'scope': 'openid profile',
        'state': state,
        'code_challenge': pkce.codeChallenge,
        'code_challenge_method': pkce.method,
      },
    );

    return ExtranetAuthorizationRequest(
      url: url,
      pkce: pkce,
      state: state,
      redirectURI: redirectURI,
    );
  }

  Future<ExtranetToken> exchangeAuthorizationCode(
    String code, {
    String? receivedState,
    required ExtranetAuthorizationRequest request,
  }) async {
    if (receivedState != request.state) {
      throw const ExtranetAuthError.stateMismatch();
    }
    final tokenURL = _config.tokenEndpoint;
    if (tokenURL == null) {
      throw const ExtranetAuthError.invalidConfiguration();
    }

    final epoch = _authEpoch;
    final token = await _requestToken(
      url: tokenURL,
      parameters: [
        ('grant_type', 'authorization_code'),
        ('client_id', _config.clientId),
        ('code', code),
        ('redirect_uri', request.redirectURI),
        ('code_verifier', request.pkce.codeVerifier),
      ],
      previousRefreshToken: null,
    );
    if (epoch != _authEpoch) {
      throw const HttpError.cancelled();
    }
    await _persistToken(token);
    return token;
  }

  Future<String> validAccessToken() async {
    final token = await currentToken();
    if (token == null) {
      throw const HttpError.unauthorized();
    }
    if (!token.isExpiringSoon()) {
      return token.accessToken;
    }
    final refreshed = await refreshAccessToken();
    return refreshed.accessToken;
  }

  Future<ExtranetToken> refreshAccessTokenIfNeeded({
    required String failingToken,
  }) async {
    final existing = await currentToken();
    if (existing != null &&
        existing.accessToken != failingToken &&
        !existing.isExpiringSoon()) {
      return existing;
    }
    return refreshAccessToken();
  }

  Future<ExtranetToken> refreshAccessToken() {
    final active = _activeRefreshFuture;
    if (active != null) return active;

    final epoch = _authEpoch;
    late final Future<ExtranetToken> future;
    future = _performRefresh(epoch).whenComplete(() {
      if (identical(_activeRefreshFuture, future)) {
        _activeRefreshFuture = null;
      }
    });
    _activeRefreshFuture = future;
    return future;
  }

  Future<ExtranetToken> _performRefresh(int epoch) async {
    final existing = await currentToken();
    final refreshToken = existing?.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const ExtranetAuthError.missingRefreshToken();
    }
    final tokenURL = _config.tokenEndpoint;
    if (tokenURL == null) {
      throw const ExtranetAuthError.invalidConfiguration();
    }

    final updated = await _requestToken(
      url: tokenURL,
      parameters: [
        ('grant_type', 'refresh_token'),
        ('client_id', _config.clientId),
        ('refresh_token', refreshToken),
      ],
      previousRefreshToken: refreshToken,
    );

    if (epoch != _authEpoch || _cachedToken == null) {
      throw const HttpError.unauthorized();
    }
    await _persistToken(updated);
    return updated;
  }

  Future<void> logout() async {
    _authEpoch++;
    _activeRefreshFuture = null;
    _cachedToken = null;
    _hasLoadedFromStore = true;
    await _tokenStore.delete(_storageKey);
    await _systemBridge?.clearIsolatedWebViewProfile(
      profileName: 'extranet',
      domains: const ['bbcag.ch'],
    );
  }

  Future<ExtranetToken> _requestToken({
    required Uri url,
    required List<(String, String)> parameters,
    required String? previousRefreshToken,
  }) async {
    final Uint8List data;
    try {
      data = await _httpClient.postForm(url, parameters: parameters);
    } on HttpError catch (e) {
      if (e.kind == HttpErrorKind.unauthorized ||
          (e.kind == HttpErrorKind.httpStatus &&
              (e.statusCode == 400 || e.statusCode == 401))) {
        final snippet = e.detail;
        if (snippet != null && snippet.isNotEmpty) {
          try {
            final errJson = jsonDecode(snippet);
            if (errJson is Map<String, dynamic>) {
              final errCode = errJson['error'] as String?;
              final errDesc = errJson['error_description'] as String?;
              if (errCode == 'invalid_grant') {
                throw const HttpError.unauthorized();
              }
              throw ExtranetAuthError.tokenExchangeFailed(
                errDesc ?? errCode ?? 'HTTP ${e.statusCode ?? 400}',
              );
            }
          } on ExtranetAuthError {
            rethrow;
          } on HttpError {
            rethrow;
          } catch (_) {}
        }
        if (e.kind == HttpErrorKind.unauthorized || e.statusCode == 401) {
          throw const HttpError.unauthorized();
        }
        throw ExtranetAuthError.tokenExchangeFailed(
          snippet ?? 'HTTP ${e.statusCode ?? 400}',
        );
      }
      rethrow;
    }

    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is! Map<String, dynamic>) {
        throw const HttpError.decodingFailed('Expected OAuth token JSON object.');
      }
      final accessToken = decoded['access_token'] as String? ?? '';
      if (accessToken.isEmpty) {
        throw const HttpError.decodingFailed('Missing access_token in response.');
      }
      final jwtExp = ExtranetJWTClaims.parse(accessToken)?.expiresAt;
      final expiresIn = (decoded['expires_in'] as num?)?.toDouble() ?? 300.0;
      final expiresAt = jwtExp ??
          DateTime.now()
              .toUtc()
              .add(Duration(milliseconds: (expiresIn * 1000).round()));

      return ExtranetToken(
        accessToken: accessToken,
        refreshToken:
            (decoded['refresh_token'] as String?) ?? previousRefreshToken,
        idToken: decoded['id_token'] as String?,
        tokenType: decoded['token_type'] as String? ?? 'Bearer',
        scope: decoded['scope'] as String?,
        expiresAt: expiresAt,
      );
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  Future<void> _persistToken(ExtranetToken token) async {
    _cachedToken = token;
    _hasLoadedFromStore = true;
    await _tokenStore.saveJson(_storageKey, token, (t) => t.toJson());
  }
}
