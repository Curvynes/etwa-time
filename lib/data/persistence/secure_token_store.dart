import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for secure token/credential persistence so services remain unit-testable.
abstract interface class SecureTokenStoring {
  Future<void> writeString(String key, String value);
  Future<String?> readString(String key);
  Future<void> delete(String key);
}

extension SecureTokenStoringJson on SecureTokenStoring {
  Future<void> saveJson<T>(
    String key,
    T value,
    Map<String, dynamic> Function(T value) toJson,
  ) async {
    final encoded = jsonEncode(toJson(value));
    await writeString(key, encoded);
  }

  Future<T?> loadJson<T>(
    String key,
    T Function(Map<String, dynamic> json) fromJson,
  ) async {
    final raw = await readString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return fromJson(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

/// On-device encrypted storage backed by `flutter_secure_storage` (Keychain / Keystore).
/// Falls back to an in-memory map if platform channels are disabled or unavailable (e.g. headless tests).
class SecureTokenStore implements SecureTokenStoring {
  SecureTokenStore({
    FlutterSecureStorage? storage,
    this.enablePlatformChannels = true,
  }) : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;
  final bool enablePlatformChannels;
  final Map<String, String> _fallbackMemory = {};

  @override
  Future<void> writeString(String key, String value) async {
    _fallbackMemory[key] = value;
    if (!enablePlatformChannels) return;
    try {
      await _storage.write(key: key, value: value);
    } on MissingPluginException {
      // Headless test environment without registered plugin.
    } on PlatformException {
      // Ignore secure storage platform errors so memory copy remains intact.
    }
  }

  @override
  Future<String?> readString(String key) async {
    if (!enablePlatformChannels) {
      return _fallbackMemory[key];
    }
    try {
      final value = await _storage.read(key: key);
      if (value != null) {
        _fallbackMemory[key] = value;
      }
      return value ?? _fallbackMemory[key];
    } on MissingPluginException {
      return _fallbackMemory[key];
    } on PlatformException {
      return _fallbackMemory[key];
    }
  }

  @override
  Future<void> delete(String key) async {
    _fallbackMemory.remove(key);
    if (!enablePlatformChannels) return;
    try {
      await _storage.delete(key: key);
    } on MissingPluginException {
      // Headless test environment.
    } on PlatformException {
      // Ignore.
    }
  }
}

/// Pure in-memory implementation of [SecureTokenStoring] for unit and widget tests.
class InMemorySecureTokenStore implements SecureTokenStoring {
  final Map<String, String> _values = {};

  @override
  Future<void> writeString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<String?> readString(String key) async => _values[key];

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
