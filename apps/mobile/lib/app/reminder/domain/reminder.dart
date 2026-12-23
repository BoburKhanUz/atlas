import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/l10n/l10n.dart';
import '../../../features/outfits/domain/calendar.dart';

// The morning reminder (docs/plan/G3.md, Solution 5 and 6; ADR 0014): what
// the user chose, and the notifications that follow from it and the
// calendar. Plain rules, no plugin and no clock of their own.

/// A reminder time: every 30 minutes from 05:00 to 12:00, phone time.
@immutable
final class ReminderTime {
  const ReminderTime._(this.minutes);

  /// Minutes after midnight.
  final int minutes;

  static const standard = ReminderTime._(8 * 60);

  static final List<ReminderTime> choices = [for (var m = 5 * 60; m <= 12 * 60; m += 30) ReminderTime._(m)];

  /// The time [minutes] stands for, or null when it is not one of [choices].
  static ReminderTime? fromMinutes(int minutes) {
    for (final t in choices) {
      if (t.minutes == minutes) return t;
    }
    return null;
  }

  /// The time of day of [moment] (phone time), or null when it is not one of
  /// [choices].
  static ReminderTime? at(DateTime moment) => fromMinutes(moment.hour * 60 + moment.minute);

  /// The time [label] ("08:00") stands for, or null.
  static ReminderTime? fromLabel(String? label) {
    for (final t in choices) {
      if (t.label == label) return t;
    }
    return null;
  }

  int get hour => minutes ~/ 60;
  int get minute => minutes % 60;

  /// "08:00".
  String get label => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) => other is ReminderTime && other.minutes == minutes;

  @override
  int get hashCode => minutes.hashCode;

  @override
  String toString() => label;
}

/// What the user chose on this phone, per account.
@immutable
final class ReminderSettings {
  const ReminderSettings({required this.enabled, required this.time, required this.cardDone});

  /// Off, at 08:00, the Home card not yet answered.
  static const initial = ReminderSettings(enabled: false, time: ReminderTime.standard, cardDone: false);

  /// The user wants the reminder (it is scheduled only with the phone's
  /// permission too).
  final bool enabled;
  final ReminderTime time;

  /// The Home card was answered ("Yoqish" or "Keyinroq") and never shows again.
  final bool cardDone;

  ReminderSettings copyWith({bool? enabled, ReminderTime? time, bool? cardDone}) =>
      ReminderSettings(enabled: enabled ?? this.enabled, time: time ?? this.time, cardDone: cardDone ?? this.cardDone);

  String encode() => jsonEncode({'v': 1, 'enabled': enabled, 'minutes': time.minutes, 'cardDone': cardDone});

  /// What [encode] wrote; anything unreadable is [initial], and a time off
  /// the list is 08:00.
  static ReminderSettings decode(String? raw) {
    if (raw == null || raw.isEmpty) return initial;
    try {
      final json = jsonDecode(raw);
      if (json is! Map || json['v'] != 1) return initial;
      final enabled = json['enabled'];
      final minutes = json['minutes'];
      final cardDone = json['cardDone'];
      if (enabled is! bool || minutes is! int || cardDone is! bool) return initial;
      return ReminderSettings(
        enabled: enabled,
        time: ReminderTime.fromMinutes(minutes) ?? ReminderTime.standard,
        cardDone: cardDone,
      );
    } on FormatException {
      return initial;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings && other.enabled == enabled && other.time == time && other.cardDone == cardDone;

  @override
  int get hashCode => Object.hash(enabled, time, cardDone);
}

/// The notification's text: the planned outfit's name, that one is planned
/// when it has no name, or an invitation to pick one.
String reminderText({required bool planned, String? name}) {
  if (!planned) return AppStrings.current.reminderInvite;
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? AppStrings.current.reminderPlanned : AppStrings.current.reminderPlannedNamed(trimmed);
}

/// One scheduled notification.
@immutable
final class PlannedReminder {
  const PlannedReminder({required this.id, required this.at, required this.text});

  /// 1 to [reminderDays], in date order.
  final int id;

  /// Phone time.
  final DateTime at;
  final String text;

  @override
  bool operator ==(Object other) => other is PlannedReminder && other.id == id && other.at == at && other.text == text;

  @override
  int get hashCode => Object.hash(id, at, text);

  @override
  String toString() => 'PlannedReminder($id, $at, $text)';
}

/// How many mornings are scheduled ahead (G3 Decisions): the reminders stop
/// when the app is not opened for this many days.
const reminderDays = 14;

/// The first morning: today while its time is still ahead, else tomorrow.
DateTime _firstDay(DateTime now, ReminderTime time) {
  final today = DateTime(now.year, now.month, now.day);
  final todayAt = DateTime(now.year, now.month, now.day, time.hour, time.minute);
  return now.isBefore(todayAt) ? today : DateTime(now.year, now.month, now.day + 1);
}

/// The calendar days the plan covers, first and last.
(CalendarDate, CalendarDate) reminderRange({required DateTime now, required ReminderTime time}) {
  final first = _firstDay(now, time);
  final from = CalendarDate(first.year, first.month, first.day);
  return (from, from.addDays(reminderDays - 1));
}

/// The next [reminderDays] mornings at [time]. [days] holds the planned
/// days of that range, each with its outfit's name (null when it has none).
List<PlannedReminder> planReminders({
  required DateTime now,
  required ReminderTime time,
  required Map<CalendarDate, String?> days,
}) {
  final first = _firstDay(now, time);
  return [
    for (var i = 0; i < reminderDays; i++)
      () {
        final at = DateTime(first.year, first.month, first.day + i, time.hour, time.minute);
        final date = CalendarDate(at.year, at.month, at.day);
        return PlannedReminder(
          id: i + 1,
          at: at,
          text: reminderText(planned: days.containsKey(date), name: days[date]),
        );
      }(),
  ];
}
