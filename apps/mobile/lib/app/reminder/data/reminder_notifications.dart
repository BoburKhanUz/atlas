import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/l10n/l10n.dart';
import '../domain/reminder.dart';

/// The phone's notifications, as the morning reminder uses them (ADR 0014).
/// Tests replace it with a fake.
abstract interface class ReminderNotifications {
  /// Whether the phone lets the app show notifications now (no prompt).
  Future<bool> allowed();

  /// Asks the phone for permission where it still can (a system prompt);
  /// returns whether notifications are allowed afterwards.
  Future<bool> askPermission();

  /// Removes every scheduled reminder and schedules [reminders] instead.
  Future<void> replace(List<PlannedReminder> reminders);

  /// Removes every scheduled reminder.
  Future<void> cancelAll();

  /// The time the scheduled reminders are for; null when none is scheduled
  /// or they are not all for one time.
  Future<ReminderTime?> scheduledTime();

  /// The app's page in the phone's settings, where notifications are allowed.
  Future<void> openSettings();
}

/// [ReminderNotifications] on flutter_local_notifications.
///
/// * Times are sent as UTC instants: the phone's own clock decides 08:00
///   when the plan is made, so no time zone database or zone plugin is
///   needed; a change of time zone takes effect at the next schedule.
/// * Android: inexact delivery (no exact-alarm permission, which Google Play
///   restricts), one channel "Ertalabki eslatma".
/// * iOS: no permission prompt at start; only [askPermission] prompts.
class PluginReminderNotifications implements ReminderNotifications {
  PluginReminderNotifications([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _ready;

  static const _channelId = 'morning_reminder';
  static String get _channelName => AppStrings.current.reminderMorning;

  /// Starts the plugin once; a start that failed is tried again next time.
  Future<void> _init() async {
    final ready = _ready ??= _start();
    try {
      await ready;
    } on Object {
      if (identical(_ready, ready)) _ready = null;
      rethrow;
    }
  }

  // The result is not a success flag: on iOS it is whether permission was
  // asked for and given, and here none is asked for at start.
  Future<void> _start() => _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> allowed() async {
    await _init();
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => await _android?.areNotificationsEnabled() ?? false,
      TargetPlatform.iOS => (await _ios?.checkPermissions())?.isEnabled ?? false,
      _ => false,
    };
  }

  @override
  Future<bool> askPermission() async {
    await _init();
    final granted = switch (defaultTargetPlatform) {
      TargetPlatform.android => await _android?.requestNotificationsPermission(),
      TargetPlatform.iOS => await _ios?.requestPermissions(alert: true, sound: true),
      _ => false,
    };
    return granted == true || await allowed();
  }

  @override
  Future<void> replace(List<PlannedReminder> reminders) async {
    await _init();
    await _plugin.cancelAll();
    final now = DateTime.now();
    for (final r in reminders) {
      if (!r.at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: r.id,
        body: r.text,
        // What [scheduledTime] reads back.
        payload: ReminderTime.at(r.at)?.label,
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: AppStrings.current.reminderChannelDescription,
            icon: 'ic_notification',
            styleInformation: BigTextStyleInformation(r.text),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _init();
    await _plugin.cancelAll();
  }

  @override
  Future<ReminderTime?> scheduledTime() async {
    await _init();
    final labels = {for (final p in await _plugin.pendingNotificationRequests()) p.payload};
    return labels.length == 1 ? ReminderTime.fromLabel(labels.single) : null;
  }

  @override
  Future<void> openSettings() => Geolocator.openAppSettings();
}
