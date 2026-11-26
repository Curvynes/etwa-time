import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// PKCE (RFC 7636) code verifier/challenge pair and cryptographic helpers for OAuth 2.0 and Moodle SSO.
class PKCEPair {
  const PKCEPair({
    required this.codeVerifier,
    required this.codeChallenge,
    this.method = 'S256',
  });

  final String codeVerifier;
  final String codeChallenge;
  final String method;

  static final Random _secureRandom = Random.secure();

  static PKCEPair generate() {
    final verifierBytes = _randomBytes(32);
    final verifier = base64URLEncode(verifierBytes);
    final challenge = sha256Base64URL(verifier);
    return PKCEPair(codeVerifier: verifier, codeChallenge: challenge);
  }

  static String sha256Base64URL(String input) {
    final digest = sha256.convert(utf8.encode(input));
    return base64URLEncode(digest.bytes);
  }

  static String randomState({int byteCount = 24}) {
    if (byteCount <= 0) {
      return _fallbackRandomHex(16);
    }
    return base64URLEncode(_randomBytes(byteCount));
  }

  static String randomPassport() {
    final value = 100000000 + _secureRandom.nextInt(900000000);
    return value.toString();
  }

  /// Computes lowercase hexadecimal MD5 digest required by Moodle's official `tool_mobile/launch.php` signature check.
  static String md5Hex(String input) {
    final digest = md5.convert(utf8.encode(input));
    return digest.toString();
  }

  static String base64URLEncode(List<int> bytes) {
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static List<int> _randomBytes(int count) {
    if (count <= 0) return const [];
    return List<int>.generate(count, (_) => _secureRandom.nextInt(256));
  }

  static String _fallbackRandomHex(int bytes) {
    final buffer = StringBuffer();
    for (var i = 0; i < bytes; i++) {
      buffer.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PKCEPair &&
          runtimeType == other.runtimeType &&
          codeVerifier == other.codeVerifier &&
          codeChallenge == other.codeChallenge &&
          method == other.method;

  @override
  int get hashCode => Object.hash(codeVerifier, codeChallenge, method);
}
