import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/domain.dart';

/// Shared on-device cache and preference storage keys across foreground app state and background refresh.
abstract final class AppCacheKey {
  static const String extranetSnapshot = 'extranet_snapshot_v1';
  static const String moodleSnapshot = 'moodle_snapshot_v1';
  static const String icsEvents = 'ics_events_v1';
  static const String tamEvents = 'tam_stundenplan_events_v1';
  static const String tamImportedGrades = 'tam_imported_grades_v1';
  static const String outlookFeedEvents = 'outlook_feed_events_v1';
  static const String sbbConnections = 'sbb_connections_v1';
  static const String homeWeather = 'home_weather_v1';
  static const String workplaceWeather = 'workplace_weather_v1';
  static const String preferencesDefaultsKey =
      'ch.bbcag.student.displayPreferences.v1';
}

/// On-device JSON file cache storing versioned [CachedEnvelope] snapshots under Application Support.
class LocalCacheStore {
  LocalCacheStore({
    Directory? directory,
    this.enablePlatformChannels = true,
  }) : _explicitDirectory = directory;

  final Directory? _explicitDirectory;
  final bool enablePlatformChannels;
  Directory? _resolvedDirectory;
  final Map<String, Future<void>> _writeQueues = {};
  int _writeSeq = 0;

  Future<Directory> _getDirectory() async {
    if (_explicitDirectory != null) return _explicitDirectory;
    if (_resolvedDirectory != null) return _resolvedDirectory!;

    Directory base;
    if (enablePlatformChannels) {
      try {
        base = await getApplicationSupportDirectory();
      } on MissingPluginException {
        base = Directory.systemTemp;
      } on PlatformException {
        base = Directory.systemTemp;
      }
    } else {
      base = Directory.systemTemp;
    }
    final dir = Directory('${base.path}${Platform.pathSeparator}BbcStudentCache');
    _resolvedDirectory = dir;
    return dir;
  }

  Future<File> _fileForKey(String key) async {
    final dir = await _getDirectory();
    final sanitized = key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final safeKey =
        (sanitized.isEmpty || sanitized == '.' || sanitized == '..')
            ? 'cache'
            : sanitized;
    return File('${dir.path}${Platform.pathSeparator}$safeKey.json');
  }

  Future<void> save<T>(
    String key,
    T value,
    Object? Function(T value) payloadToJson, {
    DateTime? syncedAt,
  }) {
    final previous = _writeQueues[key] ?? Future<void>.value();
    final next = previous
        .catchError((_) {})
        .then((_) => _saveUnlocked(key, value, payloadToJson, syncedAt: syncedAt));
    _writeQueues[key] = next;
    return next.whenComplete(() {
      if (identical(_writeQueues[key], next)) {
        _writeQueues.remove(key);
      }
    });
  }

  Future<void> _saveUnlocked<T>(
    String key,
    T value,
    Object? Function(T value) payloadToJson, {
    DateTime? syncedAt,
  }) async {
    final file = await _fileForKey(key);
    await file.parent.create(recursive: true);
    final envelope = CachedEnvelope<T>(
      payload: value,
      syncedAt: syncedAt ?? DateTime.now().toUtc(),
    );
    final jsonString = jsonEncode(envelope.toJson(payloadToJson));
    final tmpFile = File(
      '${file.path}.$pid.${identityHashCode(this)}.${DateTime.now().microsecondsSinceEpoch}.${_writeSeq++}.tmp',
    );
    try {
      await tmpFile.writeAsString(jsonString, flush: true);
      try {
        await tmpFile.rename(file.path);
      } on FileSystemException {
        try {
          await file.delete();
        } on FileSystemException {
          // Ignore ENOENT / concurrent deletion by another isolate.
        }
        try {
          await tmpFile.rename(file.path);
        } on FileSystemException {
          await file.writeAsString(jsonString, flush: true);
        }
      }
    } finally {
      try {
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
    }
  }

  Future<CachedEnvelope<T>?> load<T>(
    String key,
    T Function(dynamic rawPayload) payloadFromJson,
  ) async {
    try {
      final file = await _fileForKey(key);
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      final decoded = jsonDecode(content);
      if (decoded is! Map<String, dynamic>) return null;
      return CachedEnvelope.fromJson<T>(decoded, payloadFromJson);
    } catch (_) {
      return null;
    }
  }

  /// Loads cached [ExtranetDashboardSnapshot] with `fromExtranetApi: true` so legacy caches
  /// lacking `weightEncodingVersion` convert sixtieth-tick weights accurately.
  Future<CachedEnvelope<ExtranetDashboardSnapshot>?> loadExtranetSnapshot({
    String key = AppCacheKey.extranetSnapshot,
  }) {
    return load<ExtranetDashboardSnapshot>(
      key,
      (raw) => ExtranetDashboardSnapshot.fromJson(
        raw as Map<String, dynamic>?,
        fromExtranetApi: true,
      ),
    );
  }

  Future<void> saveExtranetSnapshot(
    ExtranetDashboardSnapshot snapshot, {
    String key = AppCacheKey.extranetSnapshot,
    DateTime? syncedAt,
  }) {
    return save<ExtranetDashboardSnapshot>(
      key,
      snapshot,
      (s) => s.toJson(),
      syncedAt: syncedAt,
    );
  }

  Future<void> remove(String key) {
    final previous = _writeQueues[key] ?? Future<void>.value();
    final next = previous
        .catchError((_) {})
        .then((_) async {
          try {
            final file = await _fileForKey(key);
            if (await file.exists()) {
              await file.delete();
            }
          } catch (_) {
            // Best-effort cache removal.
          }
        });
    _writeQueues[key] = next;
    return next.whenComplete(() {
      if (identical(_writeQueues[key], next)) {
        _writeQueues.remove(key);
      }
    });
  }

  Future<void> clearAll() async {
    try {
      final dir = await _getDirectory();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<int> totalByteCount() async {
    try {
      final dir = await _getDirectory();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list()) {
        if (entity is File) {
          try {
            total += await entity.length();
          } catch (_) {}
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
