import 'zurich_time.dart';

/// Decodes JSON identifiers that an API may return as either String or int.
abstract final class FlexibleId {
  static String? parse(dynamic value) {
    if (value == null) return null;
    if (value is String) return value;
    if (value is int) return value.toString();
    if (value is num) return value.toInt().toString();
    return null;
  }
}

/// Parses ISO 8601 timestamps (with or without fractional seconds/timezone) and `yyyy-MM-dd` date strings.
/// Always returns UTC [DateTime] when successful.
abstract final class FlexibleDateParser {
  static final RegExp _tzOffsetOrZ = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');
  static final RegExp _dateTimePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,6}))?)?$',
  );

  static DateTime? parse(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toUtc();
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
    }
    if (raw is double) {
      return DateTime.fromMillisecondsSinceEpoch((raw * 1000).round(), isUtc: true);
    }
    if (raw is! String) return null;

    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // If an explicit timezone offset or trailing Z is present, DateTime.parse parses exact UTC instant.
    if (_tzOffsetOrZ.hasMatch(trimmed)) {
      final parsed = DateTime.tryParse(trimmed);
      if (parsed != null) return parsed.toUtc();
    }

    // Naive date or date-time strings are interpreted in Europe/Zurich (matching Swift FlexibleDateParser).
    final match = _dateTimePattern.firstMatch(trimmed);
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      final hour = match.group(4) != null ? int.parse(match.group(4)!) : 0;
      final minute = match.group(5) != null ? int.parse(match.group(5)!) : 0;
      final second = match.group(6) != null ? int.parse(match.group(6)!) : 0;
      var millis = 0;
      final frac = match.group(7);
      if (frac != null && frac.isNotEmpty) {
        final padded = frac.padRight(3, '0').substring(0, 3);
        millis = int.parse(padded);
      }
      return ZurichTime.wallClockToUtc(
        year,
        month,
        day,
        hour,
        minute,
        second,
        millis,
      );
    }

    final fallback = DateTime.tryParse(trimmed);
    return fallback?.toUtc();
  }

  /// Helper for `fromJson` decoding of ISO strings or epoch numbers.
  static DateTime? parseFromJson(dynamic value) => parse(value);

  /// Serializes a [DateTime] to UTC ISO 8601 string.
  static String? toIsoString(DateTime? date) => date?.toUtc().toIso8601String();
}
