import 'package:atlas_mobile/app/reminder/data/reminder_notifications.dart';
import 'package:atlas_mobile/app/reminder/domain/reminder.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

/// The plugin's start: fails the first time when [failFirst]; answers
/// `false` otherwise, as iOS does when no permission is asked for at start.
class _Plugin extends Fake implements FlutterLocalNotificationsPlugin {
  _Plugin({this.failFirst = false});

  bool failFirst;
  int starts = 0;
  int cancels = 0;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback? onDidReceiveBackgroundNotificationResponse,
  }) async {
    starts++;
    if (failFirst) {
      failFirst = false;
      throw PlatformException(code: 'error');
    }
    return false;
  }

  @override
  Future<void> cancelAll() async {
    cancels++;
    pending.clear();
  }

  /// What is scheduled: id → payload.
  final pending = <int, String?>{};

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async => pending[id] = payload;

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async => [
    for (final MapEntry(:key, :value) in pending.entries) PendingNotificationRequest(key, null, 'text', value),
  ];
}

void main() {
  test('the plugin starts once; "false" from its start is not a failure (iOS)', () async {
    final plugin = _Plugin();
    final n = PluginReminderNotifications(plugin);
    await n.cancelAll();
    await n.cancelAll();
    expect(plugin.starts, 1);
    expect(plugin.cancels, 2);
  });

  test('a start that failed is tried again on the next call', () async {
    final plugin = _Plugin(failFirst: true);
    final n = PluginReminderNotifications(plugin);
    await expectLater(n.cancelAll(), throwsA(isA<PlatformException>()));
    expect(plugin.cancels, 0);
    await n.cancelAll();
    expect(plugin.starts, 2);
    expect(plugin.cancels, 1);
  });

  test("each reminder carries its time, and the schedule's time is read back from them", () async {
    final plugin = _Plugin();
    final n = PluginReminderNotifications(plugin);
    expect(await n.scheduledTime(), isNull, reason: 'none scheduled');
    final nine = ReminderTime.fromMinutes(9 * 60)!;
    await n.replace(planReminders(now: DateTime(2099, 1, 1, 6), time: nine, days: const {}));
    expect(plugin.pending, hasLength(14));
    expect(plugin.pending.values.toSet(), {'09:00'});
    expect(await n.scheduledTime(), nine);

    plugin.pending[99] = '08:00';
    expect(await n.scheduledTime(), isNull, reason: 'not all for one time');
    plugin.pending
      ..clear()
      ..[1] = null;
    expect(await n.scheduledTime(), isNull, reason: 'no time on it');
  });
}
