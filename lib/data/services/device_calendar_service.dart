import 'package:flutter/services.dart';

import '../../core/core.dart';
import '../../domain/domain.dart';

enum DeviceCalendarAuthStatus {
  granted,
  denied,
  notDetermined;

  static DeviceCalendarAuthStatus fromChannelString(String? raw) {
    switch (raw) {
      case 'granted':
        return DeviceCalendarAuthStatus.granted;
      case 'denied':
        return DeviceCalendarAuthStatus.denied;
      default:
        return DeviceCalendarAuthStatus.notDetermined;
    }
  }
}

/// Reads native Android/iOS device calendars via `MethodChannel('ch.bbcag.student/calendar')`.
class DeviceCalendarService {
  DeviceCalendarService({
    this.enablePlatformChannels = true,
    MethodChannel? channel,
  }) : _channel = channel ?? const MethodChannel('ch.bbcag.student/calendar');

  final bool enablePlatformChannels;
  final MethodChannel _channel;

  Future<DeviceCalendarAuthStatus> getAuthorizationStatus() async {
    if (!enablePlatformChannels) {
      return DeviceCalendarAuthStatus.notDetermined;
    }
    try {
      final status =
          await _channel.invokeMethod<String>('getAuthorizationStatus');
      return DeviceCalendarAuthStatus.fromChannelString(status);
    } on MissingPluginException {
      return DeviceCalendarAuthStatus.notDetermined;
    } on PlatformException {
      return DeviceCalendarAuthStatus.notDetermined;
    }
  }

  Future<bool> requestAccess() async {
    if (!enablePlatformChannels) return false;
    try {
      final granted = await _channel.invokeMethod<bool>('requestAccess');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<DeviceCalendarSummary>> availableCalendars() async {
    if (!enablePlatformChannels) return const [];
    final status = await getAuthorizationStatus();
    if (status != DeviceCalendarAuthStatus.granted) return const [];

    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getCalendars');
      if (raw == null) return const [];
      final calendars = raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => DeviceCalendarSummary.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .where((c) => c.id.isNotEmpty)
          .toList();

      calendars.sort((lhs, rhs) {
        if (lhs.isOutlookSource != rhs.isOutlookSource) {
          return lhs.isOutlookSource ? -1 : 1;
        }
        final srcCmp = lhs.sourceTitle
            .toLowerCase()
            .compareTo(rhs.sourceTitle.toLowerCase());
        if (srcCmp != 0) return srcCmp;
        return lhs.title.toLowerCase().compareTo(rhs.title.toLowerCase());
      });
      return calendars;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<List<DeviceCalendarEvent>> fetchEvents({
    required Set<String> calendarIDs,
    DateTime? windowStart,
    DateTime? windowEnd,
  }) async {
    if (!enablePlatformChannels || calendarIDs.isEmpty) return const [];
    final status = await getAuthorizationStatus();
    if (status != DeviceCalendarAuthStatus.granted) return const [];

    final now = DateTime.now().toUtc();
    final start = (windowStart ?? ZurichTime.addZurichDays(now, -14)).toUtc();
    final rawEnd = (windowEnd ?? ZurichTime.addZurichDays(now, 90)).toUtc();
    final end = rawEnd.isBefore(start) ? start : rawEnd;

    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getEvents',
        <String, dynamic>{
          'calendarIds': calendarIDs.toList(),
          'startMs': start.millisecondsSinceEpoch,
          'endMs': end.millisecondsSinceEpoch,
        },
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => DeviceCalendarEvent.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}
