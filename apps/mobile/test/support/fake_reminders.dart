import 'dart:async';

import 'package:atlas_mobile/app/reminder/data/reminder_notifications.dart';
import 'package:atlas_mobile/app/reminder/domain/reminder.dart';

/// The phone's notifications in tests: what is scheduled, the permission and
/// what the permission prompt answers.
class FakeReminderNotifications implements ReminderNotifications {
  FakeReminderNotifications({this.permitted = false, this.promptAnswer = true});

  /// The phone allows notifications.
  bool permitted;

  /// What the user answers when asked; null: the phone shows no prompt
  /// (refused before) and the answer is the current permission.
  bool? promptAnswer;

  /// What is scheduled now.
  List<PlannedReminder> scheduled = [];

  /// When set, the permission prompt stays open until it completes with the
  /// answer.
  Completer<bool>? openPrompt;

  /// When set, scheduling stops after this many reminders until it completes
  /// (the plugin schedules them one by one).
  Completer<void>? schedulingPause;
  int pauseAfter = 0;

  /// When set, reading the permission throws.
  Object? permissionError;

  /// How many removals fail (a platform error) before they work again.
  int cancelFailures = 0;

  int asked = 0;
  int replaced = 0;
  int cancelled = 0;
  int settingsOpened = 0;

  @override
  Future<bool> allowed() async {
    if (permissionError case final e?) throw e;
    return permitted;
  }

  @override
  Future<bool> askPermission() async {
    asked++;
    if (openPrompt case final prompt?) {
      permitted = await prompt.future;
      return permitted;
    }
    if (promptAnswer case final answer?) permitted = answer;
    return permitted;
  }

  @override
  Future<void> replace(List<PlannedReminder> reminders) async {
    replaced++;
    scheduled = [];
    for (final (i, r) in reminders.indexed) {
      if (schedulingPause case final pause? when i == pauseAfter) await pause.future;
      scheduled = [...scheduled, r];
    }
  }

  @override
  Future<void> cancelAll() async {
    if (cancelFailures > 0) {
      cancelFailures--;
      throw StateError('platform');
    }
    cancelled++;
    scheduled = [];
  }

  @override
  Future<ReminderTime?> scheduledTime() async {
    final times = {for (final r in scheduled) ReminderTime.at(r.at)};
    return times.length == 1 ? times.single : null;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}
