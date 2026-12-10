import 'package:flutter/foundation.dart';

import 'outfit.dart';

/// A calendar date: a year, a month and a day, without a time or a zone.
@immutable
class CalendarDate implements Comparable<CalendarDate> {
  CalendarDate(int year, int month, int day) : _utc = DateTime.utc(year, month, day);
  const CalendarDate._(this._utc);

  /// Today in Tashkent (UTC+5, no daylight saving): the server judges the
  /// calendar's windows by it, whatever the phone's time zone.
  factory CalendarDate.tashkentToday(DateTime now) {
    final t = now.toUtc().add(const Duration(hours: 5));
    return CalendarDate(t.year, t.month, t.day);
  }

  /// Midnight UTC of the date (normalised: 31 April is 1 May).
  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// 1 = Monday … 7 = Sunday.
  int get weekday => _utc.weekday;

  CalendarDate addDays(int days) => CalendarDate._(DateTime.utc(year, month, day + days));

  /// The first day of the month [months] after this date's month.
  CalendarDate addMonths(int months) => CalendarDate._(DateTime.utc(year, month + months));

  /// The first day of this date's month.
  CalendarDate get firstOfMonth => CalendarDate._(DateTime.utc(year, month));

  /// The last day of this date's month.
  CalendarDate get lastOfMonth => CalendarDate._(DateTime.utc(year, month + 1, 0));

  /// Whole days from [other] to this date (negative when this one is earlier).
  int daysSince(CalendarDate other) => _utc.difference(other._utc).inDays;

  bool isBefore(CalendarDate other) => _utc.isBefore(other._utc);
  bool isAfter(CalendarDate other) => _utc.isAfter(other._utc);

  @override
  int compareTo(CalendarDate other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is CalendarDate && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  /// YYYY-MM-DD, as the contract writes a date.
  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

/// The windows the server enforces (docs/plan/G3.md, "Which days are allowed").
abstract final class CalendarWindow {
  /// A plan may be put on today and up to this many days ahead.
  static const planAhead = 60;

  /// "Kiydim" may be set on today and up to this many days back.
  static const wornBack = 30;

  /// Whether an outfit may be planned (not yet worn) on [date].
  static bool canPlan(CalendarDate date, CalendarDate today) {
    final d = date.daysSince(today);
    return d >= 0 && d <= planAhead;
  }

  /// Whether [date] may be marked worn.
  static bool canMarkWorn(CalendarDate date, CalendarDate today) {
    final d = date.daysSince(today);
    return d <= 0 && d >= -wornBack;
  }

  /// Whether anything on [date] may be changed.
  static bool canChange(CalendarDate date, CalendarDate today) => canPlan(date, today) || canMarkWorn(date, today);

  /// The last month the calendar moves to: the one holding the last day a
  /// plan may be put on (later months could only be empty and read-only).
  static CalendarDate lastMonth(CalendarDate today) => today.addDays(planAhead).firstOfMonth;
}

/// One day of the calendar that has an outfit.
@immutable
class CalendarEntry {
  const CalendarEntry({required this.date, required this.worn, required this.outfit});
  final CalendarDate date;

  /// The outfit was worn that day (false: planned).
  final bool worn;
  final OutfitSummary outfit;

  @override
  bool operator ==(Object other) =>
      other is CalendarEntry && other.date == date && other.worn == worn && other.outfit == outfit;

  @override
  int get hashCode => Object.hash(date, worn, outfit);

  @override
  String toString() => 'CalendarEntry($date, ${worn ? 'worn' : 'planned'}, ${outfit.id})';
}

/// The cells of [month]'s grid, Monday first: null before the first day and
/// after the last, so that every row has seven cells.
List<CalendarDate?> monthGrid(CalendarDate month) {
  final first = month.firstOfMonth;
  final last = month.lastOfMonth;
  final cells = <CalendarDate?>[
    for (var i = 1; i < first.weekday; i++) null,
    for (var d = first; !d.isAfter(last); d = d.addDays(1)) d,
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return List.unmodifiable(cells);
}
