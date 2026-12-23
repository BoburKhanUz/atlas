import 'package:atlas_mobile/core/format/uzbek_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
      expect(uzbekSinceMonth(DateTime(2026, m, 15)), '2026-yil ${expected[m - 1]}');
    }
  });

  test('a full date: "1998-yil 15-mart"; month names', () {
    expect(uzbekFullDate(DateTime(1998, 3, 15)), '1998-yil 15-mart');
    expect(uzbekFullDate(DateTime(2001, 12, 1)), '2001-yil 1-dekabr');
    expect(uzbekMonthName(1), 'yanvar');
    expect(uzbekMonthName(9), 'sentabr');
  });

  test('a time in Tashkent: "6-dekabr, 14:30", whatever time zone the value is in', () {
    expect(tashkentDayTime(DateTime.utc(2026, 12, 6, 9, 30)), '6-dekabr, 14:30');
    // 21:05 UTC is already the next day in Tashkent; a new year too.
    expect(tashkentDayTime(DateTime.utc(2026, 12, 31, 21, 5)), '1-yanvar, 02:05');
    expect(tashkentDayTime(DateTime.parse('2026-12-06T10:00:00+05:00')), '6-dekabr, 10:00');
  });
}
