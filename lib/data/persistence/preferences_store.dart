import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/core.dart';
import '../../domain/domain.dart';
import 'local_cache_store.dart';

/// Abstraction for persistent key-value preferences and background-check timestamps.
abstract interface class PreferencesStoring {
  Future<DisplayPreferences> loadDisplayPreferences();
  Future<void> saveDisplayPreferences(DisplayPreferences preferences);
  Future<void> removeDisplayPreferences();
  Future<DateTime?> readDateTime(String key);
  Future<void> writeDateTime(String key, DateTime value);
}

/// `SharedPreferences`-backed preferences store with safe fallback for headless tests.
class PreferencesStore implements PreferencesStoring {
  PreferencesStore({
    SharedPreferences? sharedPreferences,
    this.enablePlatformChannels = true,
  }) : _prefs = sharedPreferences;

  SharedPreferences? _prefs;
  final bool enablePlatformChannels;
  final Map<String, String> _fallbackMemory = {};

  Future<SharedPreferences?> _getPrefs() async {
    if (!enablePlatformChannels) return null;
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<DisplayPreferences> loadDisplayPreferences() async {
    final prefs = await _getPrefs();
    final raw = prefs?.getString(AppCacheKey.preferencesDefaultsKey) ??
        _fallbackMemory[AppCacheKey.preferencesDefaultsKey];
    if (raw == null || raw.isEmpty) {
      return DisplayPreferences();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return DisplayPreferences.fromJson(decoded);
      }
    } catch (_) {}
    return DisplayPreferences();
  }

  @override
  Future<void> saveDisplayPreferences(DisplayPreferences preferences) async {
    final encoded = jsonEncode(preferences.toJson());
    _fallbackMemory[AppCacheKey.preferencesDefaultsKey] = encoded;
    final prefs = await _getPrefs();
    await prefs?.setString(AppCacheKey.preferencesDefaultsKey, encoded);
  }

  @override
  Future<void> removeDisplayPreferences() async {
    _fallbackMemory.remove(AppCacheKey.preferencesDefaultsKey);
    final prefs = await _getPrefs();
    await prefs?.remove(AppCacheKey.preferencesDefaultsKey);
  }

  @override
  Future<DateTime?> readDateTime(String key) async {
    final prefs = await _getPrefs();
    final raw = prefs?.getString(key) ?? _fallbackMemory[key];
    return FlexibleDateParser.parse(raw);
  }

  @override
  Future<void> writeDateTime(String key, DateTime value) async {
    final iso = value.toUtc().toIso8601String();
    _fallbackMemory[key] = iso;
    final prefs = await _getPrefs();
    await prefs?.setString(key, iso);
  }
}

/// Pure in-memory preferences store for unit and widget tests.
class InMemoryPreferencesStore implements PreferencesStoring {
  InMemoryPreferencesStore([DisplayPreferences? initial])
      : _displayPreferences = initial ?? DisplayPreferences();

  DisplayPreferences _displayPreferences;
  final Map<String, DateTime> _dates = {};

  @override
  Future<DisplayPreferences> loadDisplayPreferences() async =>
      _displayPreferences.copyWith();

  @override
  Future<void> saveDisplayPreferences(DisplayPreferences preferences) async {
    _displayPreferences = preferences.copyWith();
  }

  @override
  Future<void> removeDisplayPreferences() async {
    _displayPreferences = DisplayPreferences();
  }

  @override
  Future<DateTime?> readDateTime(String key) async => _dates[key];

  @override
  Future<void> writeDateTime(String key, DateTime value) async {
    _dates[key] = value.toUtc();
  }
}
