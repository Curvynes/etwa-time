import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/core.dart';
import '../../domain/domain.dart';

/// Schedules local notifications via `flutter_local_notifications` for sync alerts,
/// month-end working hours reminders, and personal deadlines.
class NotificationManager {
  NotificationManager({
    FlutterLocalNotificationsPlugin? plugin,
    this.enablePlatformChannels = true,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String alertsChannelId = 'bbc_alerts';
  static const String alertsChannelName = 'Alerts & Updates';
  static const String alertsChannelDescription =
      'New grades, cancelled school lessons, SBB disruptions, and Extranet approvals.';

  static const String remindersChannelId = 'bbc_reminders';
  static const String remindersChannelName = 'Reminders & Deadlines';
  static const String remindersChannelDescription =
      'Monthly time submission and personal deadline reminders.';

  static const String _eventPrefix = 'bbc.event.';
  static const String _reminderPrefix = 'bbc.reminder.';
  static const String _monthlyPrefix = 'bbc.monthly.';

  final FlutterLocalNotificationsPlugin _plugin;
  final bool enablePlatformChannels;

  bool _initialized = false;
  int _latestSyncGeneration = 0;
  Future<void> _syncQueue = Future<void>.value();

  Future<void> ensureInitialized() async {
    if (_initialized || !enablePlatformChannels) return;
    ZurichTime.ensureInitialized();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    try {
      await _plugin.initialize(settings);
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            alertsChannelId,
            alertsChannelName,
            description: alertsChannelDescription,
            importance: Importance.high,
          ),
        );
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            remindersChannelId,
            remindersChannelName,
            description: remindersChannelDescription,
            importance: Importance.defaultImportance,
          ),
        );
      }
      _initialized = true;
    } on MissingPluginException {
      // Headless test environment.
    } on PlatformException {
      // Ignore platform init failures cleanly.
    } on UnimplementedError {
      // Desktop/test stub.
    }
  }

  Future<bool> requestAuthorization() async {
    if (!enablePlatformChannels) return false;
    await ensureInitialized();

    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final granted =
            await androidPlugin?.requestNotificationsPermission();
        return granted ?? false;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
    return false;
  }

  Future<bool> checkAuthorizationStatus() async {
    if (!enablePlatformChannels) return false;
    await ensureInitialized();

    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final enabled = await androidPlugin?.areNotificationsEnabled();
        return enabled ?? false;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final perms = await iosPlugin?.checkPermissions();
        return perms?.isEnabled ?? false;
      }
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    }
    return false;
  }

  Future<void> scheduleImmediateNotifications(
    List<LocalNotificationPayload> payloads,
  ) async {
    if (payloads.isEmpty || !enablePlatformChannels) return;
    if (!await checkAuthorizationStatus()) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        alertsChannelId,
        alertsChannelName,
        channelDescription: alertsChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
      ),
    );

    final seenIDs = <String>{};
    for (final payload in payloads) {
      if (!seenIDs.add(payload.id)) continue;
      final stringId = '$_eventPrefix${payload.id}';
      try {
        await _plugin.show(
          _stableNotificationIntId(stringId),
          payload.title,
          payload.body,
          details,
          payload: stringId,
        );
      } catch (_) {}
    }
  }

  Future<void> syncScheduledNotifications(
    DisplayPreferences preferences, {
    DateTime? now,
  }) {
    final generation = ++_latestSyncGeneration;
    _syncQueue = _syncQueue.then(
      (_) => _performSyncScheduledNotifications(
        preferences: preferences,
        now: now ?? DateTime.now().toUtc(),
        generation: generation,
      ),
    );
    return _syncQueue;
  }

  Future<void> _performSyncScheduledNotifications({
    required DisplayPreferences preferences,
    required DateTime now,
    required int generation,
  }) async {
    if (!enablePlatformChannels || generation != _latestSyncGeneration) return;
    await ensureInitialized();
    if (generation != _latestSyncGeneration) return;

    try {
      final pending = await _plugin.pendingNotificationRequests();
      if (generation != _latestSyncGeneration) return;

      for (final req in pending) {
        final payload = req.payload ?? '';
        if (payload.startsWith(_reminderPrefix) ||
            payload.startsWith(_monthlyPrefix)) {
          await _plugin.cancel(req.id);
        }
      }
    } catch (_) {
      return;
    }

    if (!preferences.notifications.isEnabled) return;
    if (!await checkAuthorizationStatus()) return;
    if (generation != _latestSyncGeneration) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        remindersChannelId,
        remindersChannelName,
        channelDescription: remindersChannelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentSound: true,
      ),
    );

    final specs = SyncChangeDetector.buildScheduledSpecs(
      preferences: preferences,
      now: now,
    );

    for (final spec in specs) {
      if (generation != _latestSyncGeneration) return;
      final loc =
          ZurichTime.locationForName(spec.triggerDateComponents.timeZoneId) ??
              ZurichTime.location;
      final tzDate = tz.TZDateTime(
        loc,
        spec.triggerDateComponents.year,
        spec.triggerDateComponents.month,
        spec.triggerDateComponents.day,
        spec.triggerDateComponents.hour,
        spec.triggerDateComponents.minute,
      );
      if (!tzDate.isAfter(tz.TZDateTime.now(loc))) continue;

      try {
        await _plugin.zonedSchedule(
          _stableNotificationIntId(spec.id),
          spec.title,
          spec.body,
          tzDate,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: spec.id,
        );
      } catch (_) {}
    }
  }

  static int _stableNotificationIntId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}
