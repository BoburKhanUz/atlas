import 'package:atlas_mobile/app/reminder/domain/reminder.dart';
import 'package:atlas_mobile/features/outfits/domain/calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the reminder times', () {
    test('every 30 minutes from 05:00 to 12:00, written as on a clock', () {
      expect(ReminderTime.choices.map((t) => t.label).toList(), [
        '05:00', '05:30', '06:00', '06:30', '07:00', '07:30', '08:00', '08:30', //
        '09:00', '09:30', '10:00', '10:30', '11:00', '11:30', '12:00',
      ]);
      expect(ReminderTime.standard.label, '08:00');
    });

    test('a stored value off the list is not a time', () {
      expect(ReminderTime.fromMinutes(480)?.label, '08:00');
      expect(ReminderTime.fromMinutes(495), isNull);
      expect(ReminderTime.fromMinutes(270), isNull);
      expect(ReminderTime.fromMinutes(750), isNull);
    });
  });

  group('the stored settings', () {
    test('start off, at 08:00, with the Home card still to show', () {
      const s = ReminderSettings.initial;
      expect(s.enabled, isFalse);
      expect(s.time.label, '08:00');
      expect(s.cardDone, isFalse);
    });

    test('read back what was written', () {
      final s = ReminderSettings(enabled: true, time: ReminderTime.fromMinutes(390)!, cardDone: true);
      final back = ReminderSettings.decode(s.encode());
      expect(back.enabled, isTrue);
      expect(back.time.label, '06:30');
      expect(back.cardDone, isTrue);
    });

    test('anything unreadable is the initial settings', () {
      for (final raw in [null, '', 'x', '{"v":2}', '{"v":1,"enabled":"yes"}', '[1]']) {
        final s = ReminderSettings.decode(raw);
        expect([s.enabled, s.time.label, s.cardDone], [false, '08:00', false], reason: '$raw');
      }
    });

    test('a time off the list falls back to 08:00 and keeps the rest', () {
      final s = ReminderSettings.decode('{"v":1,"enabled":true,"minutes":481,"cardDone":true}');
      expect([s.enabled, s.time.label, s.cardDone], [true, '08:00', true]);
    });
  });

  group('the text', () {
    test('names a planned outfit, says one is planned when it has no name, invites otherwise', () {
      expect(reminderText(planned: true, name: 'Ofis kuni'), 'Bugungi obrazingiz: Ofis kuni');
      expect(reminderText(planned: true, name: '  Ofis kuni '), 'Bugungi obrazingiz: Ofis kuni');
      expect(reminderText(planned: true, name: null), 'Bugun uchun obraz tanlab qo‘ygansiz');
      expect(reminderText(planned: true, name: '   '), 'Bugun uchun obraz tanlab qo‘ygansiz');
      expect(reminderText(planned: false), 'Xayrli tong! Bugun nima kiyamiz? Lookly obraz tanlab beradi.');
    });
  });

  group('the plan', () {
    final at8 = ReminderTime.standard;

    test('14 mornings from today when the time is still ahead, each with its day’s text', () {
      final plan = planReminders(
        now: DateTime(2026, 12, 10, 7, 59),
        time: at8,
        days: {CalendarDate(2026, 12, 10): 'Ofis kuni', CalendarDate(2026, 12, 12): null},
      );
      expect(plan, hasLength(14));
      expect(plan.first.at, DateTime(2026, 12, 10, 8));
      expect(plan.last.at, DateTime(2026, 12, 23, 8));
      expect(plan.map((r) => r.id).toSet(), hasLength(14));
      expect(plan[0].text, 'Bugungi obrazingiz: Ofis kuni');
      expect(plan[1].text, 'Xayrli tong! Bugun nima kiyamiz? Lookly obraz tanlab beradi.');
      expect(plan[2].text, 'Bugun uchun obraz tanlab qo‘ygansiz');
    });

    test('from tomorrow once today’s time has come', () {
      for (final now in [DateTime(2026, 12, 10, 8), DateTime(2026, 12, 10, 23, 59)]) {
        final plan = planReminders(now: now, time: at8, days: const {});
        expect(plan.first.at, DateTime(2026, 12, 11, 8), reason: '$now');
        expect(plan.last.at, DateTime(2026, 12, 24, 8), reason: '$now');
      }
    });

    test('at the chosen time, across the end of a month and a year', () {
      final plan = planReminders(now: DateTime(2026, 12, 25, 12), time: ReminderTime.fromMinutes(330)!, days: const {});
      expect(plan.first.at, DateTime(2026, 12, 26, 5, 30));
      expect(plan[6].at, DateTime(2027, 1, 1, 5, 30));
      expect(plan.last.at, DateTime(2027, 1, 8, 5, 30));
    });

    test('asks the calendar for exactly the days it covers', () {
      final (from, to) = reminderRange(now: DateTime(2026, 12, 10, 9), time: at8);
      expect('$from', '2026-12-11');
      expect('$to', '2026-12-24');
      final (from2, to2) = reminderRange(now: DateTime(2026, 12, 10, 6), time: at8);
      expect('$from2', '2026-12-10');
      expect('$to2', '2026-12-23');
    });
  });
}
