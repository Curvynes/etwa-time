import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Helpers for working deterministically in the `Europe/Zurich` timezone.
abstract final class ZurichTime {
  static bool _initialized = false;
  static tz.Location? _zurichLocation;

  /// Ensures `package:timezone` database is loaded. Safe to call repeatedly.
  static void ensureInitialized() {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    _zurichLocation = tz.getLocation('Europe/Zurich');
    _initialized = true;
  }

  static tz.Location get location {
    ensureInitialized();
    return _zurichLocation!;
  }

  static tz.Location? locationForName(String? tzid) {
    ensureInitialized();
    if (tzid == null || tzid.trim().isEmpty) return null;
    final trimmed = tzid.trim();
    final upper = trimmed.toUpperCase();
    if (upper == 'UTC' ||
        upper == 'GMT' ||
        upper == 'COORDINATED UNIVERSAL TIME') {
      return tz.UTC;
    }
    try {
      return tz.getLocation(trimmed);
    } catch (_) {
      return null;
    }
  }

  /// Converts any [DateTime] instant into a `Europe/Zurich` [tz.TZDateTime].
  static tz.TZDateTime toZurich(DateTime instant) {
    return tz.TZDateTime.from(instant.toUtc(), location);
  }

  /// Converts any [DateTime] instant into the requested IANA [tzid] (falling back to `Europe/Zurich`).
  static tz.TZDateTime inTimeZone(DateTime instant, [String? tzid]) {
    final loc = locationForName(tzid) ?? location;
    return tz.TZDateTime.from(instant.toUtc(), loc);
  }

  /// Current instant as a UTC [DateTime].
  static DateTime nowUtc() => DateTime.now().toUtc();

  /// Constructs a UTC [DateTime] corresponding to wall-clock components in `Europe/Zurich`
  /// (or [overrideLocation] when provided).
  static DateTime wallClockToUtc(
    int year,
    int month,
    int day, [
    int hour = 0,
    int minute = 0,
    int second = 0,
    int millisecond = 0,
    tz.Location? overrideLocation,
  ]) {
    ensureInitialized();
    final loc = overrideLocation ?? location;
    final local = tz.TZDateTime(
      loc,
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
    );
    return local.toUtc();
  }

  /// Start of calendar day (`00:00:00`) in `Europe/Zurich`, returned in UTC.
  static DateTime startOfDayUtc(DateTime instant) {
    final z = toZurich(instant);
    return tz.TZDateTime(location, z.year, z.month, z.day).toUtc();
  }

  /// Adds calendar days in `Europe/Zurich` preserving wall-clock time across DST.
  static DateTime addZurichDays(DateTime instant, int days) {
    final z = toZurich(instant);
    return tz.TZDateTime(
      location,
      z.year,
      z.month,
      z.day + days,
      z.hour,
      z.minute,
      z.second,
      z.millisecond,
    ).toUtc();
  }

  /// Adds calendar months in `Europe/Zurich`, clamping day to month length if needed.
  static DateTime addZurichMonths(DateTime instant, int months) {
    final z = toZurich(instant);
    final totalMonths = (z.year * 12 + (z.month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final maxDay = daysInMonth(targetYear, targetMonth);
    final targetDay = z.day <= maxDay ? z.day : maxDay;
    return tz.TZDateTime(
      location,
      targetYear,
      targetMonth,
      targetDay,
      z.hour,
      z.minute,
      z.second,
      z.millisecond,
    ).toUtc();
  }

  static int daysInMonth(int year, int month) {
    return DateTime.utc(year, month + 1, 0).day;
  }

  /// Gregorian weekday index (`1 = Sunday, 2 = Monday ... 7 = Saturday`) in `Europe/Zurich`.
  static int gregorianWeekday(DateTime instant) {
    final z = toZurich(instant);
    return (z.weekday % 7) + 1;
  }

  /// Whether two instants fall on the same calendar day in `Europe/Zurich`.
  static bool isSameZurichDay(DateTime a, DateTime b) {
    final za = toZurich(a);
    final zb = toZurich(b);
    return za.year == zb.year && za.month == zb.month && za.day == zb.day;
  }

  /// Formats `HH:mm` in `Europe/Zurich`.
  static String formatHHmm(DateTime instant) {
    final z = toZurich(instant);
    final h = z.hour.toString().padLeft(2, '0');
    final m = z.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
