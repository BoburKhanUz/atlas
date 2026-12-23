import 'package:atlas_mobile/core/format/app_date.dart';
import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => AppStrings.use(const Locale('uz')));
  tearDown(() => AppStrings.use(const Locale('uz')));

  test('"since" a month: "2026-yil noyabridan", for every month', () {
    // Worked out by hand: every month's name ends in a consonant, so the
    // possessive "-i" and the ablative "-dan" follow it.
    const expected = [
      'yanvaridan',
      'fevralidan',
      'martidan',
      'aprelidan',
      'mayidan',
      'iyunidan',
      'iyulidan',
      'avgustidan',
      'sentabridan',
      'oktabridan',
      'noyabridan',
      'dekabridan',
    ];
    for (var m = 1; m <= 12; m++) {
      expect(sinceMonth(DateTime(2026, m, 15)), '2026-yil ${expected[m - 1]}');
    }
  });

  test('a full date: "1998-yil 15-mart"; month names', () {
    expect(fullDate(DateTime(1998, 3, 15)), '1998-yil 15-mart');
    expect(fullDate(DateTime(2001, 12, 1)), '2001-yil 1-dekabr');
    expect(monthName(1), 'yanvar');
    expect(monthName(9), 'sentabr');
  });

  test('a time in Tashkent: "6-dekabr, 14:30", whatever time zone the value is in', () {
    expect(tashkentDayTime(DateTime.utc(2026, 12, 6, 9, 30)), '6-dekabr, 14:30');
    // 21:05 UTC is already the next day in Tashkent; a new year too.
    expect(tashkentDayTime(DateTime.utc(2026, 12, 31, 21, 5)), '1-yanvar, 02:05');
    expect(tashkentDayTime(DateTime.parse('2026-12-06T10:00:00+05:00')), '6-dekabr, 10:00');
  });

  test('English and Russian: the month after the day, a weekday, a birthday, a calendar title', () {
    AppStrings.use(const Locale('en'));
    expect(dayMonth(DateTime(2026, 12, 2)), '2 December');
    expect(weekdayDate(DateTime(2026, 11, 30)), 'Monday, 30 November');
    expect(fullDate(DateTime(1998, 3, 15)), '15 March 1998');
    expect(monthTitle(2026, 12), 'December 2026');
    expect(sinceMonth(DateTime(2026, 11, 3)), 'November 2026');
    expect(dayMonthOrYear(DateTime(2025, 12, 2), DateTime(2026, 1, 5)), '2 December, 2025');
    expect(tashkentDayTime(DateTime.utc(2026, 12, 6, 9, 30)), '6 December, 14:30');

    AppStrings.use(const Locale('ru'));
    expect(dayMonth(DateTime(2026, 12, 2)), '2 декабря');
    expect(dayMonth(DateTime(2026, 3, 8)), '8 марта');
    expect(weekdayDate(DateTime(2026, 11, 30)), 'Понедельник, 30 ноября');
    expect(fullDate(DateTime(1998, 3, 15)), '15 марта 1998 г.');
    expect(monthTitle(2026, 12), 'Декабрь 2026');
    expect(sinceMonth(DateTime(2026, 5, 3)), 'мая 2026 г.');
    expect(dayMonthOrYear(DateTime(2025, 12, 2), DateTime(2026, 1, 5)), '2 декабря 2025 г.');
  });
}
