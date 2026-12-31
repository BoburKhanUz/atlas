import 'package:atlas_mobile/app/reminder/reminder_controller.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/core/widgets/lookly_settings_row.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/outfits/outfit_fixtures.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../home/home_harness.dart';

/// 10 December 2026, 07:00 on the phone.
final dawn = DateTime(2026, 12, 10, 7);

const enabledSnack = 'Ertalabki eslatma yoqildi: har kuni 08:00 da.';
const refusedSnack =
    'Bildirishnomalarga ruxsat berilmadi. Ruxsatni Profil bo‘limidagi "Sozlamalarni ochish" orqali berishingiz mumkin.';

/// Home with the reminder's card not yet answered, on a calendar with
/// nothing planned.
Future<(SessionHarness, ProviderContainer)> openHome(
  WidgetTester tester, {
  bool card = true,
  void Function(SessionHarness h)? before,
}) => pumpHome(
  tester,
  reminderCard: card,
  before: (h) {
    h.backend.handlers[P.calendar] = (_) => JsonReply(200, calendarJson([]));
    before?.call(h);
  },
  overrides: [reminderClockProvider.overrideWithValue(() => dawn)],
);

Future<void> openProfile(WidgetTester tester, ProviderContainer c) async {
  c.read(routerProvider).go(AtlasRoutes.profile);
  await settle(tester);
  await reveal(tester, find.byKey(const Key('reminder.setting')));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
  await tester.pump(const Duration(milliseconds: 400)); // a sheet's transition
  await settle(tester);
}

/// What the profile's row says: the time, or "O‘chiq".
String? shownTime(WidgetTester tester) => tester.widget<LooklySettingsRow>(find.byKey(const Key('reminder.row'))).value;

/// Opens the times from the row and takes [choice] ("07:30", "off").
Future<void> choose(WidgetTester tester, String choice) async {
  await tapKey(tester, 'reminder.row');
  final sheet = find.byKey(const Key('reminder.timeSheet'));
  expect(sheet, findsOneWidget);
  final row = find.byKey(Key('reminder.time.$choice'));
  await tester.scrollUntilVisible(
    row,
    100,
    scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
  );
  await tapKey(tester, 'reminder.time.$choice');
  expect(sheet, findsNothing);
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('Home card: "Yoqish" with permission given turns the reminder on and goes', (tester) async {
    final (h, _) = await openHome(tester, before: (h) => h.reminders.promptAnswer = true);
    final card = find.byKey(const Key('reminder.card'));
    await reveal(tester, card);
    expect(find.text('Har kuni ertalab 08:00 da eslatamizmi?'), findsOneWidget);
    expect(h.reminders.asked, 0, reason: 'nothing is asked before the tap');

    await tap(tester, find.byKey(const Key('reminder.card.enable')));
    expect(h.reminders.asked, 1);
    expect(find.text(enabledSnack), findsOneWidget);
    expect(card, findsNothing);
    expect(h.reminders.scheduled, hasLength(14));
    expect(h.reminders.scheduled.first.at, DateTime(2026, 12, 10, 8));
    expect(h.reminders.scheduled.first.text, 'Xayrli tong! Bugun nima kiyamiz? Lookly obraz tanlab beradi.');
  });

  testWidgets('Home card: "Yoqish" refused says where to look; Profile then says why at once', (tester) async {
    final (h, c) = await openHome(tester, before: (h) => h.reminders.promptAnswer = false);
    await tap(tester, find.byKey(const Key('reminder.card.enable')));
    expect(h.reminders.asked, 1);
    expect(find.text(refusedSnack), findsOneWidget);
    expect(find.byKey(const Key('reminder.card')), findsNothing);
    expect(h.reminders.scheduled, isEmpty);

    await tester.pump(const Duration(seconds: 5)); // the snackbar goes
    await settle(tester);
    await openProfile(tester, c);
    expect(shownTime(tester), '08:00');
    expect(find.byKey(const Key('reminder.blocked')), findsOneWidget);
    expect(h.reminders.asked, 1, reason: 'not asked again');
  });

  testWidgets('Home card: "Keyinroq" hides it for good without asking', (tester) async {
    final (h, _) = await openHome(tester);
    await tap(tester, find.byKey(const Key('reminder.card.later')));
    expect(find.byKey(const Key('reminder.card')), findsNothing);
    expect(h.reminders.asked, 0);
    expect(h.reminders.scheduled, isEmpty);
    expect(h.kv.values[LocalUserData.reminderKey('u1')], contains('"cardDone":true'));
  });

  testWidgets('Home card: once answered, not shown', (tester) async {
    await openHome(tester, card: false);
    expect(find.byKey(const Key('reminder.card')), findsNothing);
  });

  testWidgets('Profile: on at a time from the sheet, another time, then off', (tester) async {
    final (h, c) = await openHome(tester, card: false, before: (h) => h.reminders.promptAnswer = true);
    await openProfile(tester, c);
    expect(shownTime(tester), 'O‘chiq');

    await choose(tester, '08:00');
    expect(h.reminders.asked, 1);
    expect(shownTime(tester), '08:00');
    expect(h.reminders.scheduled, hasLength(14));

    await choose(tester, '07:30');
    expect(shownTime(tester), '07:30');
    expect(h.reminders.scheduled.first.at, DateTime(2026, 12, 10, 7, 30));
    expect(h.reminders.scheduled, hasLength(14));

    await choose(tester, 'off');
    expect(shownTime(tester), 'O‘chiq');
    expect(h.reminders.scheduled, isEmpty);
  });

  testWidgets('Profile: refused, the notice says why and opens the phone’s settings', (tester) async {
    final (h, c) = await openHome(tester, card: false, before: (h) => h.reminders.promptAnswer = false);
    await openProfile(tester, c);
    await choose(tester, '08:00');
    expect(find.byKey(const Key('reminder.blocked')), findsOneWidget);
    expect(find.textContaining('bildirishnomalari o‘chirilgan'), findsOneWidget);
    expect(h.reminders.scheduled, isEmpty);

    await tapKey(tester, 'reminder.openSettings');
    expect(h.reminders.settingsOpened, 1);
  });

  for (final (w, hgt, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$hgt at text $scale: the card, the setting, its notice and the sheet whole, taps ≥ 48 pt', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, hgt * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      void whole(Finder area, List<String> targets) {
        for (final k in targets) {
          final f = find.byKey(Key(k));
          final r = tester.getRect(f);
          expect(r.height, greaterThanOrEqualTo(48), reason: k);
          expect(r.left, greaterThanOrEqualTo(0), reason: k);
          expect(r.right, lessThanOrEqualTo(w), reason: k);
        }
        for (final e in find.descendant(of: area, matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
          expect(
            p.size.width,
            greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
            reason: '"${p.text.toPlainText()}": no word split',
          );
        }
      }

      final (_, c) = await openHome(tester, before: (h) => h.reminders.promptAnswer = false);
      final card = find.byKey(const Key('reminder.card'));
      await reveal(tester, find.byKey(const Key('reminder.card.enable')));
      whole(card, ['reminder.card.later', 'reminder.card.enable']);
      expect(tester.takeException(), isNull);

      // Refused from the card: Profile shows the switch on and the notice.
      await tap(tester, find.byKey(const Key('reminder.card.enable')));
      await tester.pump(const Duration(seconds: 5)); // the snackbar goes
      await settle(tester);
      await openProfile(tester, c);
      final setting = find.byKey(const Key('reminder.setting'));
      await tester.ensureVisible(find.byKey(const Key('reminder.openSettings')));
      await tester.pump();
      whole(setting, ['reminder.row', 'reminder.openSettings']);
      expect(tester.takeException(), isNull);

      // The time sheet: every time reachable, inside the screen.
      await tapKey(tester, 'reminder.row');
      final sheet = find.byKey(const Key('reminder.timeSheet'));
      expect(tester.getRect(sheet).bottom, lessThanOrEqualTo(hgt));
      for (final t in ['05:00', '08:00', '12:00']) {
        final row = find.byKey(Key('reminder.time.$t'));
        await tester.scrollUntilVisible(
          row,
          100,
          scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
        );
        await tester.pump();
        final r = tester.getRect(row);
        expect(r.height, greaterThanOrEqualTo(48), reason: t);
        expect(r.bottom, lessThanOrEqualTo(hgt), reason: t);
      }
      whole(sheet, const []);
      expect(tester.takeException(), isNull);
    });
  }
}
