/// Dates as the app shows them, in the app's language (lib/l10n): Uzbek
/// "2-dekabr" (Latin script, month in lower case), English "2 December",
/// Russian "2 декабря".
library;

import '../l10n/l10n.dart';

AppLocalizations get _l => AppStrings.current;

/// The month's name on its own, as in Uzbek in lower case: 1 → "yanvar",
/// "January", "январь".
String monthName(int month) => switch (month) {
  1 => _l.monthName1,
  2 => _l.monthName2,
  3 => _l.monthName3,
  4 => _l.monthName4,
  5 => _l.monthName5,
  6 => _l.monthName6,
  7 => _l.monthName7,
  8 => _l.monthName8,
  9 => _l.monthName9,
  10 => _l.monthName10,
  11 => _l.monthName11,
  _ => _l.monthName12,
};

/// The month's name after a day number: "yanvar", "January", "января".
String _monthOf(int month) => switch (month) {
  1 => _l.monthOf1,
  2 => _l.monthOf2,
  3 => _l.monthOf3,
  4 => _l.monthOf4,
  5 => _l.monthOf5,
  6 => _l.monthOf6,
  7 => _l.monthOf7,
  8 => _l.monthOf8,
  9 => _l.monthOf9,
  10 => _l.monthOf10,
  11 => _l.monthOf11,
  _ => _l.monthOf12,
};

String _weekday(int weekday) => switch (weekday) {
  DateTime.monday => _l.weekday1,
  DateTime.tuesday => _l.weekday2,
  DateTime.wednesday => _l.weekday3,
  DateTime.thursday => _l.weekday4,
  DateTime.friday => _l.weekday5,
  DateTime.saturday => _l.weekday6,
  _ => _l.weekday7,
};

/// "2-dekabr" (the phone's local date of [d]).
String dayMonth(DateTime d) => _l.dateDayMonth('${d.day}', _monthOf(d.month));

/// "2-dekabr", or "2-dekabr, 2025" when [d] is in another year than [now].
String dayMonthOrYear(DateTime d, DateTime now) =>
    d.year == now.year ? dayMonth(d) : _l.dateDayMonthYear(dayMonth(d), '${d.year}');

/// "1998-yil 15-mart" (a calendar date such as a birthday).
String fullDate(DateTime d) => _l.dateFull('${d.year}', '${d.day}', _monthOf(d.month));

/// "Dushanba, 19-oktabr".
String weekdayDate(DateTime d) => _l.dateWeekday(_weekday(d.weekday), dayMonth(d));

/// "Dekabr 2026": a calendar's month.
String monthTitle(int year, int month) {
  final name = monthName(month);
  return _l.dateMonthYear('${name[0].toUpperCase()}${name.substring(1)}', '$year');
}

/// "2026-yil noyabridan", "November 2026": since that month.
String sinceMonth(DateTime d) => _l.dateSinceMonth('${d.year}', _monthOf(d.month));

/// "09:05" on the phone's clock.
String clockTime(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// "6-dekabr, 14:30": the date and time of [t] in Tashkent (UTC+5, no
/// daylight saving), whatever the phone's own time zone; for times the
/// owner sets (the expected end of a maintenance).
String tashkentDayTime(DateTime t) {
  final l = t.toUtc().add(const Duration(hours: 5));
  final time = '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  return _l.dateDayTime(dayMonth(l), time);
}
