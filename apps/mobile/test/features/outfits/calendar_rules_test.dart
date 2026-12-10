import 'package:atlas_mobile/features/outfits/domain/calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CalendarDate', () {
    test('today is the Tashkent date: 19:00 UTC is already the next day', () {
      expect(CalendarDate.tashkentToday(DateTime.utc(2026, 12, 10, 18, 59)), CalendarDate(2026, 12, 10));
      expect(CalendarDate.tashkentToday(DateTime.utc(2026, 12, 10, 19)), CalendarDate(2026, 12, 11));
      // A phone in another zone gets the same answer.
      expect(CalendarDate.tashkentToday(DateTime.utc(2026, 12, 31, 19, 30).toLocal()), CalendarDate(2027, 1, 1));
    });

    test('written as the contract writes a date', () {
      expect(CalendarDate(2026, 3, 7).toString(), '2026-03-07');
      expect(CalendarDate(2026, 12, 31).addDays(1).toString(), '2027-01-01');
    });

    test('days and months across a year end and a leap day', () {
      expect(CalendarDate(2028, 2, 28).addDays(1), CalendarDate(2028, 2, 29));
      expect(CalendarDate(2027, 2, 28).addDays(1), CalendarDate(2027, 3, 1));
      expect(CalendarDate(2026, 12, 15).addMonths(1), CalendarDate(2027, 1, 1));
      expect(CalendarDate(2027, 1, 31).addMonths(-1), CalendarDate(2026, 12, 1));
      expect(CalendarDate(2028, 2, 10).lastOfMonth, CalendarDate(2028, 2, 29));
      expect(CalendarDate(2027, 1, 1).daysSince(CalendarDate(2026, 12, 1)), 31);
      expect(CalendarDate(2026, 12, 1).daysSince(CalendarDate(2027, 1, 1)), -31);
    });
  });

  group('windows (the server enforces the same)', () {
    final today = CalendarDate(2026, 12, 10);

    test('a plan: today to 60 days ahead', () {
      expect(CalendarWindow.canPlan(today, today), isTrue);
      expect(CalendarWindow.canPlan(today.addDays(60), today), isTrue);
      expect(CalendarWindow.canPlan(today.addDays(61), today), isFalse);
      expect(CalendarWindow.canPlan(today.addDays(-1), today), isFalse);
    });

    test('"Kiydim": today and 30 days back', () {
      expect(CalendarWindow.canMarkWorn(today, today), isTrue);
      expect(CalendarWindow.canMarkWorn(today.addDays(-30), today), isTrue);
      expect(CalendarWindow.canMarkWorn(today.addDays(-31), today), isFalse);
      expect(CalendarWindow.canMarkWorn(today.addDays(1), today), isFalse);
    });

    test('outside both a day is read-only', () {
      expect(CalendarWindow.canChange(today.addDays(-31), today), isFalse);
      expect(CalendarWindow.canChange(today.addDays(61), today), isFalse);
      expect(CalendarWindow.canChange(today.addDays(-30), today), isTrue);
      expect(CalendarWindow.canChange(today.addDays(60), today), isTrue);
    });

    test('the calendar moves forward to the month of the last plannable day', () {
      expect(CalendarWindow.lastMonth(today), CalendarDate(2027, 2, 1)); // 10 Dec + 60 = 8 Feb
      expect(CalendarWindow.lastMonth(CalendarDate(2026, 11, 1)), CalendarDate(2026, 12, 1)); // 31 Dec
    });
  });

  group('month grid', () {
    test('Monday first: December 2026 starts on a Tuesday', () {
      final cells = monthGrid(CalendarDate(2026, 12, 10));
      expect(cells.first, isNull);
      expect(cells[1], CalendarDate(2026, 12, 1));
      expect(cells.whereType<CalendarDate>().length, 31);
      expect(cells.length, 35);
      expect(cells.last, isNull); // 31 Dec is a Thursday
    });

    test('a month that starts on a Monday and fills four rows exactly', () {
      final cells = monthGrid(CalendarDate(2027, 2, 1)); // 1 Feb 2027 is a Monday
      expect(cells.first, CalendarDate(2027, 2, 1));
      expect(cells.length, 28);
      expect(cells.every((c) => c != null), isTrue);
    });

    test('a month that needs six rows', () {
      final cells = monthGrid(CalendarDate(2026, 8, 1)); // a Saturday, 31 days
      expect(cells.length, 42);
      expect(cells.indexOf(CalendarDate(2026, 8, 1)), 5);
    });
  });
}
