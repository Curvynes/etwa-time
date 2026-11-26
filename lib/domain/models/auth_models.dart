import 'dart:convert';

import '../../core/flexible_parsing.dart';

enum PlatformConnectionKind {
  disconnected,
  connecting,
  connected,
  sessionExpired,
  error;

  static PlatformConnectionKind fromJson(dynamic value) {
    if (value is String) {
      for (final kind in PlatformConnectionKind.values) {
        if (kind.name == value) return kind;
      }
    }
    return PlatformConnectionKind.disconnected;
  }
}

/// Connection status for an independent BBCAG platform integration.
class PlatformConnectionState {
  const PlatformConnectionState._(
    this.kind, {
    this.connectedAccountLabel,
    this.errorMessage,
  });

  const PlatformConnectionState.disconnected()
      : this._(PlatformConnectionKind.disconnected);

  const PlatformConnectionState.connecting()
      : this._(PlatformConnectionKind.connecting);

  const PlatformConnectionState.connected(String accountLabel)
      : this._(PlatformConnectionKind.connected,
            connectedAccountLabel: accountLabel);

  const PlatformConnectionState.sessionExpired()
      : this._(PlatformConnectionKind.sessionExpired);

  const PlatformConnectionState.error(String message)
      : this._(PlatformConnectionKind.error, errorMessage: message);

  final PlatformConnectionKind kind;
  final String? connectedAccountLabel;
  final String? errorMessage;

  bool get isConnected => kind == PlatformConnectionKind.connected;

  String? get accountLabel =>
      kind == PlatformConnectionKind.connected ? connectedAccountLabel : null;

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        if (connectedAccountLabel != null)
          'accountLabel': connectedAccountLabel,
        if (errorMessage != null) 'errorMessage': errorMessage,
      };

  factory PlatformConnectionState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PlatformConnectionState.disconnected();
    final kind = PlatformConnectionKind.fromJson(json['kind']);
    switch (kind) {
      case PlatformConnectionKind.disconnected:
        return const PlatformConnectionState.disconnected();
      case PlatformConnectionKind.connecting:
        return const PlatformConnectionState.connecting();
      case PlatformConnectionKind.connected:
        return PlatformConnectionState.connected(
          json['accountLabel'] as String? ?? '',
        );
      case PlatformConnectionKind.sessionExpired:
        return const PlatformConnectionState.sessionExpired();
      case PlatformConnectionKind.error:
        return PlatformConnectionState.error(
          json['errorMessage'] as String? ?? '',
        );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlatformConnectionState &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          connectedAccountLabel == other.connectedAccountLabel &&
          errorMessage == other.errorMessage;

  @override
  int get hashCode =>
      Object.hash(kind, connectedAccountLabel, errorMessage);
}

/// Decoded JWT payload claims from the Extranet OAuth 2.0 access token.
class ExtranetJWTClaims {
  const ExtranetJWTClaims({
    this.subject,
    this.extranetPersonID,
    this.email,
    this.name,
    this.expiresAt,
  });

  final String? subject;
  final String? extranetPersonID;
  final String? email;
  final String? name;
  final DateTime? expiresAt;

  static ExtranetJWTClaims? parse(String jwt) {
    final segments = jwt.split('.');
    if (segments.length < 2) return null;

    var base64 = segments[1].replaceAll('-', '+').replaceAll('_', '/');
    final remainder = base64.length % 4;
    if (remainder > 0) {
      base64 += '=' * (4 - remainder);
    }

    try {
      final bytes = base64Decode(base64);
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;

      final subject = decoded['sub'] as String?;
      final rawPerson = decoded['extra_person'];
      final String? personID;
      if (rawPerson is String) {
        personID = rawPerson;
      } else if (rawPerson is int) {
        personID = rawPerson.toString();
      } else if (rawPerson is num) {
        personID = rawPerson.toInt().toString();
      } else {
        personID = null;
      }

      DateTime? expDate;
      final exp = decoded['exp'];
      if (exp is num) {
        expDate = DateTime.fromMillisecondsSinceEpoch(
          (exp.toDouble() * 1000).round(),
          isUtc: true,
        );
      }

      return ExtranetJWTClaims(
        subject: subject,
        extranetPersonID: personID,
        email: decoded['email'] as String?,
        name: (decoded['name'] as String?) ??
            (decoded['preferred_username'] as String?),
        expiresAt: expDate,
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
        if (subject != null) 'subject': subject,
        if (extranetPersonID != null) 'extranetPersonID': extranetPersonID,
        if (email != null) 'email': email,
        if (name != null) 'name': name,
        if (expiresAt != null)
          'expiresAt': FlexibleDateParser.toIsoString(expiresAt),
      };

  factory ExtranetJWTClaims.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ExtranetJWTClaims();
    return ExtranetJWTClaims(
      subject: json['subject'] as String?,
      extranetPersonID: json['extranetPersonID'] as String?,
      email: json['email'] as String?,
      name: json['name'] as String?,
      expiresAt: FlexibleDateParser.parse(json['expiresAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetJWTClaims &&
          runtimeType == other.runtimeType &&
          subject == other.subject &&
          extranetPersonID == other.extranetPersonID &&
          email == other.email &&
          name == other.name &&
          expiresAt == other.expiresAt;

  @override
  int get hashCode =>
      Object.hash(subject, extranetPersonID, email, name, expiresAt);
}

/// OAuth 2.0 token bundle persisted in secure storage for BBCAG Extranet.
class ExtranetToken {
  const ExtranetToken({
    required this.accessToken,
    this.refreshToken,
    this.idToken,
    this.tokenType = 'Bearer',
    this.scope,
    required this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final String? idToken;
  final String tokenType;
  final String? scope;
  final DateTime expiresAt;

  ExtranetJWTClaims? get claims => ExtranetJWTClaims.parse(accessToken);

  String? get personID => claims?.extranetPersonID;

  bool isExpiringSoon({
    Duration leeway = const Duration(seconds: 60),
    DateTime? now,
  }) {
    final reference = (now ?? DateTime.now()).toUtc();
    return !reference.add(leeway).isBefore(expiresAt.toUtc());
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        if (refreshToken != null) 'refreshToken': refreshToken,
        if (idToken != null) 'idToken': idToken,
        'tokenType': tokenType,
        if (scope != null) 'scope': scope,
        'expiresAt': FlexibleDateParser.toIsoString(expiresAt),
      };

  factory ExtranetToken.fromJson(Map<String, dynamic> json) {
    return ExtranetToken(
      accessToken: json['accessToken'] as String? ?? '',
      refreshToken: json['refreshToken'] as String?,
      idToken: json['idToken'] as String?,
      tokenType: json['tokenType'] as String? ?? 'Bearer',
      scope: json['scope'] as String?,
      expiresAt: FlexibleDateParser.parse(json['expiresAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExtranetToken &&
          runtimeType == other.runtimeType &&
          accessToken == other.accessToken &&
          refreshToken == other.refreshToken &&
          idToken == other.idToken &&
          tokenType == other.tokenType &&
          scope == other.scope &&
          expiresAt == other.expiresAt;

  @override
  int get hashCode => Object.hash(
      accessToken, refreshToken, idToken, tokenType, scope, expiresAt);
}

/// Moodle Web Services session persisted in secure storage.
class MoodleSession {
  const MoodleSession({
    required this.token,
    this.privateToken,
    this.userID,
    this.username,
    this.fullName,
    this.siteName,
  });

  final String token;
  final String? privateToken;
  final int? userID;
  final String? username;
  final String? fullName;
  final String? siteName;

  String get displayLabel {
    if (fullName != null && fullName!.isNotEmpty) return fullName!;
    if (username != null && username!.isNotEmpty) return username!;
    return 'Moodle Account';
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        if (privateToken != null) 'privateToken': privateToken,
        if (userID != null) 'userID': userID,
        if (username != null) 'username': username,
        if (fullName != null) 'fullName': fullName,
        if (siteName != null) 'siteName': siteName,
      };

  factory MoodleSession.fromJson(Map<String, dynamic> json) {
    return MoodleSession(
      token: json['token'] as String? ?? '',
      privateToken: json['privateToken'] as String?,
      userID: (json['userID'] as num?)?.toInt(),
      username: json['username'] as String?,
      fullName: json['fullName'] as String?,
      siteName: json['siteName'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MoodleSession &&
          runtimeType == other.runtimeType &&
          token == other.token &&
          privateToken == other.privateToken &&
          userID == other.userID &&
          username == other.username &&
          fullName == other.fullName &&
          siteName == other.siteName;

  @override
  int get hashCode =>
      Object.hash(token, privateToken, userID, username, fullName, siteName);
}
