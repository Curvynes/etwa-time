import '../../core/flexible_parsing.dart';

/// Identifies the origin of every record or UI section so users can distinguish live integrations, caches, and web fallbacks.
enum DataSourceKind {
  extranet('extranet', 'Extranet'),
  moodle('moodle', 'Moodle'),
  icsTimetable('icsTimetable', 'iCal'),
  outlook('outlook', 'Outlook'),
  deviceCalendar('deviceCalendar', 'Calendar'),
  webView('webView', 'Web View'),
  tamIntranet('tamIntranet', 'TAM');

  const DataSourceKind(this.rawValue, this.displayLabel);

  final String rawValue;
  final String displayLabel;

  String toJson() => rawValue;

  static DataSourceKind fromJson(dynamic value) {
    if (value is String) {
      for (final kind in DataSourceKind.values) {
        if (kind.rawValue == value) return kind;
      }
    }
    return DataSourceKind.extranet;
  }
}

enum DataFreshnessKind {
  neverSynced,
  fresh,
  cached,
  stale;

  String toJson() => name;

  static DataFreshnessKind fromJson(dynamic value) {
    if (value is String) {
      for (final kind in DataFreshnessKind.values) {
        if (kind.name == value) return kind;
      }
    }
    return DataFreshnessKind.neverSynced;
  }
}

/// Explicit representation of whether displayed data came from a live sync or local offline cache.
class DataFreshness {
  const DataFreshness._(this.kind, this.date);

  const DataFreshness.neverSynced() : this._(DataFreshnessKind.neverSynced, null);

  const DataFreshness.fresh(DateTime date) : this._(DataFreshnessKind.fresh, date);

  const DataFreshness.cached(DateTime date)
      : this._(DataFreshnessKind.cached, date);

  const DataFreshness.stale(DateTime date) : this._(DataFreshnessKind.stale, date);

  final DataFreshnessKind kind;
  final DateTime? date;

  DateTime? get lastSyncedAt =>
      kind == DataFreshnessKind.neverSynced ? null : date;

  bool get isCached =>
      kind == DataFreshnessKind.cached || kind == DataFreshnessKind.stale;

  Map<String, dynamic> toJson() => {
        'kind': kind.toJson(),
        if (date != null) 'date': FlexibleDateParser.toIsoString(date),
      };

  factory DataFreshness.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DataFreshness.neverSynced();
    final kind = DataFreshnessKind.fromJson(json['kind']);
    final parsedDate = FlexibleDateParser.parse(json['date']);
    if (kind == DataFreshnessKind.neverSynced || parsedDate == null) {
      return const DataFreshness.neverSynced();
    }
    return DataFreshness._(kind, parsedDate);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DataFreshness &&
          runtimeType == other.runtimeType &&
          kind == other.kind &&
          date == other.date;

  @override
  int get hashCode => Object.hash(kind, date);
}

/// Tracks synchronization timestamps, cache state, and non-destructive error messages per data source.
class SyncStatus {
  const SyncStatus({
    this.freshness = const DataFreshness.neverSynced(),
    this.isSyncing = false,
    this.lastError,
  });

  final DataFreshness freshness;
  final bool isSyncing;
  final String? lastError;

  DateTime? get lastSyncedAt => freshness.lastSyncedAt;

  SyncStatus copyWith({
    DataFreshness? freshness,
    bool? isSyncing,
    String? lastError,
    bool clearLastError = false,
  }) {
    return SyncStatus(
      freshness: freshness ?? this.freshness,
      isSyncing: isSyncing ?? this.isSyncing,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  static DataFreshness evaluateFreshness({
    required DateTime? syncedAt,
    required bool isFromCache,
    DateTime? now,
    Duration staleInterval = const Duration(hours: 6),
  }) {
    if (syncedAt == null) return const DataFreshness.neverSynced();
    if (!isFromCache) return DataFreshness.fresh(syncedAt);
    final reference = (now ?? DateTime.now()).toUtc();
    if (reference.difference(syncedAt.toUtc()) > staleInterval) {
      return DataFreshness.stale(syncedAt);
    }
    return DataFreshness.cached(syncedAt);
  }

  Map<String, dynamic> toJson() => {
        'freshness': freshness.toJson(),
        'isSyncing': isSyncing,
        if (lastError != null) 'lastError': lastError,
      };

  factory SyncStatus.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SyncStatus();
    return SyncStatus(
      freshness: DataFreshness.fromJson(
        json['freshness'] as Map<String, dynamic>?,
      ),
      isSyncing: json['isSyncing'] as bool? ?? false,
      lastError: json['lastError'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncStatus &&
          runtimeType == other.runtimeType &&
          freshness == other.freshness &&
          isSyncing == other.isSyncing &&
          lastError == other.lastError;

  @override
  int get hashCode => Object.hash(freshness, isSyncing, lastError);
}

/// Versioned envelope written to on-device cache files so sync timestamps survive app restarts.
class CachedEnvelope<T> {
  CachedEnvelope({
    required this.payload,
    DateTime? syncedAt,
    this.schemaVersion = 1,
  }) : syncedAt = (syncedAt ?? DateTime.now()).toUtc();

  final int schemaVersion;
  final DateTime syncedAt;
  final T payload;

  Map<String, dynamic> toJson(Object? Function(T value) payloadToJson) => {
        'schemaVersion': schemaVersion,
        'syncedAt': FlexibleDateParser.toIsoString(syncedAt),
        'payload': payloadToJson(payload),
      };

  static CachedEnvelope<T>? fromJson<T>(
    Map<String, dynamic>? json,
    T Function(dynamic rawPayload) payloadFromJson,
  ) {
    if (json == null) return null;
    if (!json.containsKey('payload')) return null;
    final syncedAt = FlexibleDateParser.parse(json['syncedAt']);
    if (syncedAt == null) return null;
    final schemaVersion = (json['schemaVersion'] as num?)?.toInt() ?? 1;
    final payload = payloadFromJson(json['payload']);
    return CachedEnvelope<T>(
      payload: payload,
      syncedAt: syncedAt,
      schemaVersion: schemaVersion,
    );
  }
}
