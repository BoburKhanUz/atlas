/// Dates in Uzbek as the app shows them (Latin script, month in lower case).
library;

const _weekdays = ['Dushanba', 'Seshanba', 'Chorshanba', 'Payshanba', 'Juma', 'Shanba', 'Yakshanba'];
const _months = [
  'yanvar',
  'fevral',
  'mart',
  'aprel',
  'may',
  'iyun',
  'iyul',
  'avgust',
  'sentabr',
  'oktabr',
  'noyabr',
  'dekabr',
];

/// "2-dekabr" (the phone's local date of [d]).
String uzbekDayMonth(DateTime d) => '${d.day}-${_months[d.month - 1]}';

/// The month's name in lower case: 1 → "yanvar".
String uzbekMonthName(int month) => _months[month - 1];

/// "1998-yil 15-mart" (a calendar date such as a birthday).
String uzbekFullDate(DateTime d) => '${d.year}-yil ${uzbekDayMonth(d)}';

/// "Dushanba, 19-oktabr".
String uzbekDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${uzbekDayMonth(d)}';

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
  return '${uzbekDayMonth(l)}, ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// "2026-yil noyabridan" (since that month; every month's name ends in a
/// consonant, so "-idan" follows it).
String uzbekSinceMonth(DateTime d) => '${d.year}-yil ${_months[d.month - 1]}idan';
