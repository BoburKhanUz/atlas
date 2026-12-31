import 'package:atlas_mobile/app/home/presentation/home_screen.dart';
import 'package:atlas_mobile/core/format/app_date.dart';
import 'package:atlas_mobile/features/outfits/providers.dart' show calendarClockProvider;
import 'package:flutter/widgets.dart' show AppLifecycleState, Key, Text;
import 'package:flutter_test/flutter_test.dart';

import 'home_harness.dart';

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  test('the date in Uzbek, every weekday (checked against a calendar)', () {
    // 2026-11-30 is a Monday; 2026-12-01 a Tuesday.
    expect(weekdayDate(DateTime(2026, 11, 30)), 'Dushanba, 30-noyabr');
    expect(weekdayDate(DateTime(2026, 12, 1)), 'Seshanba, 1-dekabr');
    expect(weekdayDate(DateTime(2026, 12, 2)), 'Chorshanba, 2-dekabr');
    expect(weekdayDate(DateTime(2026, 12, 3)), 'Payshanba, 3-dekabr');
    expect(weekdayDate(DateTime(2026, 12, 4)), 'Juma, 4-dekabr');
    expect(weekdayDate(DateTime(2026, 12, 5)), 'Shanba, 5-dekabr');
    expect(weekdayDate(DateTime(2026, 12, 6)), 'Yakshanba, 6-dekabr');
    expect(weekdayDate(DateTime(2027, 1, 1)), 'Juma, 1-yanvar');
  });

  test('the greeting by the hour', () {
    expect(greetingFor(4), 'Xayrli tun');
    expect(greetingFor(5), 'Xayrli tong');
    expect(greetingFor(11), 'Xayrli tong');
    expect(greetingFor(12), 'Xayrli kun');
    expect(greetingFor(17), 'Xayrli kun');
    expect(greetingFor(18), 'Xayrli kech');
    expect(greetingFor(22), 'Xayrli kech');
    expect(greetingFor(23), 'Xayrli tun');
  });

  testWidgets('Home shows the phone\'s date, and turns to the new day at midnight while it stays open', (tester) async {
    var now = DateTime(2026, 11, 30, 23, 59, 30);
    await pumpHome(tester, clock: () => now, overrides: [calendarClockProvider.overrideWithValue(() => now)]);
    expect(_text(tester, 'home.date'), 'Dushanba, 30-noyabr');
    expect(_text(tester, 'home.greeting'), startsWith('Xayrli tun'));
    now = DateTime(2026, 12, 1, 0, 0, 1);
    await tester.pump(const Duration(seconds: 31)); // past the full hour
    expect(_text(tester, 'home.date'), 'Seshanba, 1-dekabr');
    await reveal(tester, find.byKey(const Key('home.week.2')));
    expect(tester.getSemantics(find.byKey(const Key('home.week.1'))), isNot(isSemantics(isSelected: true)));
    expect(tester.getSemantics(find.byKey(const Key('home.week.2'))), isSemantics(isSelected: true));
  });

  testWidgets('back from the background on another day, Home shows that day', (tester) async {
    var now = DateTime(2026, 12, 1, 9, 15);
    await pumpHome(tester, clock: () => now);
    expect(_text(tester, 'home.date'), 'Seshanba, 1-dekabr');
    expect(_text(tester, 'home.greeting'), startsWith('Xayrli tong'));
    now = DateTime(2026, 12, 2, 19, 40);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(_text(tester, 'home.date'), 'Chorshanba, 2-dekabr');
    expect(_text(tester, 'home.greeting'), startsWith('Xayrli kech'));
  });
}
