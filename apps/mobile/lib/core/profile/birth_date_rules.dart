/// Today in Tashkent (UTC+5, no daylight saving): the server refuses a birth
/// date after it, whatever the phone's time zone.
DateTime tashkentToday(DateTime now) {
  final t = now.toUtc().add(const Duration(hours: 5));
  return DateTime(t.year, t.month, t.day);
}

/// The earliest birth date the server accepts.
final DateTime earliestBirthDate = DateTime(1900);

/// Lookly is for people of 13 or older (owner decision, 2026-12-03).
///
/// Whether someone born on [birth] is 13 on [today] (calendar dates), as the
/// server judges it: the age goes up on the month and day of birth, so
/// someone born on 29 February is 13 on 1 March in a year without one.
bool oldEnough(DateTime birth, DateTime today) {
  final latest = (today.year - 13, today.month, today.day);
  if (birth.year != latest.$1) return birth.year < latest.$1;
  if (birth.month != latest.$2) return birth.month < latest.$2;
  return birth.day <= latest.$3;
}
