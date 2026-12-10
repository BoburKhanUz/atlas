import 'package:atlas_mobile/app/reminder/data/reminder_notifications.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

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
  Future<void> cancelAll() async => cancels++;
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
}
