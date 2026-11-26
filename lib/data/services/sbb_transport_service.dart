import 'dart:convert';

import 'package:timezone/timezone.dart' as tz;

import '../../core/core.dart';
import '../../domain/domain.dart';
import '../networking/http_client.dart';

/// Client for the public Swiss public transport API (`https://transport.opendata.ch/v1/`).
class SBBTransportService {
  SBBTransportService({required HttpClient httpClient})
      : _httpClient = httpClient;

  final HttpClient _httpClient;

  Future<List<SBBStation>> searchStations(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final url = Uri.parse('https://transport.opendata.ch/v1/locations').replace(
      queryParameters: {
        'query': trimmed,
        'type': 'station',
      },
    );

    final data = await _httpClient.getData(url);
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is! Map<String, dynamic>) {
        throw const HttpError.decodingFailed('Expected SBB locations JSON object.');
      }
      return SBBLocationsResponse.fromJson(decoded).stations;
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  Future<List<SBBConnection>> fetchConnections({
    required String from,
    required String to,
    String? time,
    bool isArrivalTime = true,
    int limit = 5,
    DateTime? now,
  }) async {
    final fromTrimmed = from.trim();
    final toTrimmed = to.trim();
    if (fromTrimmed.isEmpty || toTrimmed.isEmpty) return const [];

    final referenceNow = (now ?? DateTime.now()).toUtc();
    final cleanTime = time?.trim();
    final targetDate = targetZurichDateString(
      targetHHmm: cleanTime,
      now: referenceNow,
    );

    final clampedLimit = limit.clamp(1, 6);
    final queryParameters = <String, String>{
      'from': fromTrimmed,
      'to': toTrimmed,
      'date': targetDate,
      'limit': clampedLimit.toString(),
    };

    if (cleanTime != null && cleanTime.isNotEmpty) {
      queryParameters['time'] = cleanTime;
      queryParameters['isArrivalTime'] = isArrivalTime ? '1' : '0';
    }

    final url = Uri.parse('https://transport.opendata.ch/v1/connections')
        .replace(queryParameters: queryParameters);

    final data = await _httpClient.getData(url);
    try {
      final decoded = jsonDecode(utf8.decode(data));
      if (decoded is! Map<String, dynamic>) {
        throw const HttpError.decodingFailed('Expected SBB connections JSON object.');
      }
      final connections = SBBConnectionsResponse.fromJson(decoded).connections;
      if (cleanTime != null && cleanTime.isNotEmpty) {
        if (isArrivalTime) {
          return filterArrivingBy(connections, targetHHmm: cleanTime);
        }
        return filterDepartingFrom(connections, targetHHmm: cleanTime);
      }
      return connections;
    } on HttpError {
      rethrow;
    } catch (e) {
      throw HttpError.decodingFailed(e.toString());
    }
  }

  /// Computes the Zurich target `YYYY-MM-DD` date string for SBB queries.
  /// Rolls forward to the next day when a configured target time has already passed today
  /// by more than [graceMinutes] (default 15).
  static String targetZurichDateString({
    String? targetHHmm,
    DateTime? now,
    String timeZoneId = 'Europe/Zurich',
    int graceMinutes = 15,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;
    final local = tz.TZDateTime.from(referenceNow, loc);

    var targetDay = tz.TZDateTime(loc, local.year, local.month, local.day);
    if (targetHHmm != null) {
      final targetMins = _minutesSinceMidnight(targetHHmm);
      if (targetMins != null) {
        final nowMins = local.hour * 60 + local.minute;
        if (nowMins - targetMins > graceMinutes) {
          targetDay =
              tz.TZDateTime(loc, local.year, local.month, local.day + 1);
        }
      }
    }

    final y = targetDay.year.toString().padLeft(4, '0');
    final m = targetDay.month.toString().padLeft(2, '0');
    final d = targetDay.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Filters connections arriving on or before [targetHHmm] in [timeZoneId],
  /// ranked so the latest on-time arrival closest to [targetHHmm] appears first.
  static List<SBBConnection> filterArrivingBy(
    List<SBBConnection> connections, {
    required String targetHHmm,
    String timeZoneId = 'Europe/Zurich',
  }) {
    return _filterConnections(
      connections,
      targetHHmm: targetHHmm,
      timeZoneId: timeZoneId,
      dateForConnection: (c) => c.to.arrivalDate,
      predicate: (arrMins, targetMins) => arrMins <= targetMins,
      compareMins: (lhsMins, rhsMins) => rhsMins.compareTo(lhsMins),
    );
  }

  /// Filters connections departing on or after [targetHHmm] in [timeZoneId],
  /// ranked so the earliest departure appears first.
  static List<SBBConnection> filterDepartingFrom(
    List<SBBConnection> connections, {
    required String targetHHmm,
    String timeZoneId = 'Europe/Zurich',
  }) {
    return _filterConnections(
      connections,
      targetHHmm: targetHHmm,
      timeZoneId: timeZoneId,
      dateForConnection: (c) => c.from.departureDate,
      predicate: (depMins, targetMins) => depMins >= targetMins,
      compareMins: (lhsMins, rhsMins) => lhsMins.compareTo(rhsMins),
    );
  }

  static List<SBBConnection> _filterConnections(
    List<SBBConnection> connections, {
    required String targetHHmm,
    required String timeZoneId,
    required DateTime? Function(SBBConnection) dateForConnection,
    required bool Function(int mins, int targetMins) predicate,
    required int Function(int lhsMins, int rhsMins) compareMins,
  }) {
    final targetMins = _minutesSinceMidnight(targetHHmm);
    if (targetMins == null) return connections;

    final loc =
        ZurichTime.locationForName(timeZoneId) ?? ZurichTime.location;

    final eligible = <({int index, int mins, SBBConnection connection})>[];
    for (var i = 0; i < connections.length; i++) {
      final conn = connections[i];
      final date = dateForConnection(conn);
      if (date == null) continue;
      final local = tz.TZDateTime.from(date.toUtc(), loc);
      final mins = local.hour * 60 + local.minute;
      if (!predicate(mins, targetMins)) continue;
      eligible.add((index: i, mins: mins, connection: conn));
    }

    eligible.sort((lhs, rhs) {
      final cmp = compareMins(lhs.mins, rhs.mins);
      if (cmp != 0) return cmp;
      return lhs.index.compareTo(rhs.index);
    });

    return eligible.map((e) => e.connection).toList();
  }

  static int? _minutesSinceMidnight(String value) {
    final trimmed = value.trim();
    final parts = trimmed.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour >= 24 ||
        minute < 0 ||
        minute >= 60) {
      return null;
    }
    return hour * 60 + minute;
  }
}
