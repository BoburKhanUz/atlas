import 'dart:async';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/weather_visuals.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home/home_harness.dart';
import '../../features/outfits/outfit_fixtures.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The full weather card (M5.21.1): on Home and Outfits while the weather is
/// unknown, and in the sheet Home's weather tile and the Outfits strip open;
/// the city list. In the approved style: a frosted card, the 3D icon, "+8°",
/// the violet and white pills; both sheets above the tab bar.
void main() {
  setUpAll(loadAppFonts);

  Finder card() => find.byKey(const Key('weather.card'));

  /// Whether a tap at the middle of [f] reaches [f] (nothing drawn over it).
  bool reachable(WidgetTester tester, Finder f) {
    final own = {
      tester.renderObject(f),
      for (final e in find.descendant(of: f, matching: find.byWidgetPredicate((_) => true)).evaluate())
        if (e.renderObject != null) e.renderObject,
    };
    final hits = tester.hitTestOnBinding(tester.getCenter(f));
    final first = hits.path.firstWhere((h) => h.target is RenderBox).target;
    return own.contains(first);
  }

  testWidgets('unknown weather on Home: a frosted card with the violet and white pills', (tester) async {
    await pumpHome(tester);
    expect(find.ancestor(of: find.byKey(const Key('weather.message')), matching: find.byType(LooklyCard)), findsOne);
    expect(find.descendant(of: card(), matching: find.byType(TextButton)), findsNothing);
    expect(find.descendant(of: card(), matching: find.byType(FilledButton)), findsNothing);
    final locate = tester.widget<LooklyPillButton>(find.byKey(const Key('weather.locate')));
    final city = tester.widget<LooklyPillButton>(find.byKey(const Key('weather.city')));
    expect((locate.filled, city.filled), (true, false), reason: 'one main action, the rest white');
  });

  testWidgets('a known weather in the sheet: the 3D icon and "+8°", above the tab bar', (tester) async {
    await pumpHome(tester, deviceLocation: true);
    await tap(tester, find.byKey(const Key('weather.button')));
    expect(find.descendant(of: card(), matching: find.byKey(const Key('weather.card.icon.cloudy'))), findsOne);
    expect(find.descendant(of: card(), matching: find.text('+8°')), findsOne);
    expect(find.descendant(of: card(), matching: find.textContaining('Sezilishi +7°')), findsOne);
    expect(find.byType(LooklyCard).hitTestable(), findsNothing, reason: 'the sheet covers the page');
    expect(find.byType(LooklyTabBar).hitTestable(), findsNothing, reason: 'and the tab bar');
    expect(reachable(tester, find.byKey(const Key('weather.city'))), isTrue);
  });

  testWidgets('the city list: above the tab bar to its last city; the chosen city marked', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(tester, city: 'samarkand');
    await tap(tester, find.byKey(const Key('weather.button')));
    await tap(tester, find.byKey(const Key('weather.city')));
    expect(find.text('Shaharni tanlang'), findsOne);
    expect(find.byType(LooklyTabBar).hitTestable(), findsNothing, reason: 'the list covers the tab bar');
    expect(tester.getSemantics(find.byKey(const Key('city.samarkand'))), isSemantics(isSelected: true, isButton: true));
    expect(tester.getSemantics(find.byKey(const Key('city.tashkent'))), isSemantics(isSelected: false, isButton: true));
    final last = find.byKey(const Key('city.urgench'));
    await tester.scrollUntilVisible(last, 100, scrollable: find.byType(Scrollable).last);
    await tester.pump();
    expect(reachable(tester, last), isTrue);
    expect(tester.getSize(last).height, greaterThanOrEqualTo(48));
    await tester.tap(last);
    await settle(tester);
    expect(find.textContaining('Urganch'), findsWidgets);
    semantics.dispose();
  });

  /// The weather the backend answers, with its own condition label.
  Map<String, Object?> weatherOf(num t, String condition, String label) =>
      weatherJson(temperature: t, condition: condition)
        ..update('weather', (w) => {...(w! as Map), 'conditionLabel': label});

  LooklyPillButton pill(WidgetTester tester, String key) => tester.widget<LooklyPillButton>(find.byKey(Key(key)));

  /// The keys of the card's pills, top to bottom.
  List<String> pillOrder(WidgetTester tester) {
    final pills = find.descendant(of: card(), matching: find.byType(LooklyPillButton)).evaluate().toList()
      ..sort(
        (a, b) => (a.renderObject! as RenderBox)
            .localToGlobal(Offset.zero)
            .dy
            .compareTo((b.renderObject! as RenderBox).localToGlobal(Offset.zero).dy),
      );
    return [for (final e in pills) ((e.widget.key! as ValueKey<String>).value)];
  }

  group('the main action follows what the message asks', () {
    for (final (name, setUp, first) in <(String, void Function(SessionHarness), String)>[
      // "Shaharni tanlang — ob-havo shunga qarab olinadi."
      ('permission refused', (h) => h.locator.onRequest = LocationAccess.denied, 'weather.city'),
      // "Joylashuv aniqlanmadi. Shaharni tanlang."
      ('no fix', (h) => h.locator.result = const NotLocated(LocationIssue.unavailable), 'weather.city'),
      // "Joylashuv aniqlanmadi (vaqt tugadi). Qayta urinib ko‘ring yoki shaharni tanlang."
      ('timed out', (h) => h.locator.result = const NotLocated(LocationIssue.timeout), 'weather.useDevice'),
      // "Joylashuv ruxsati o‘chirilgan. Sozlamalardan yoqing yoki shaharni tanlang."
      ('refused for good', (h) => h.locator.onRequest = LocationAccess.deniedForever, 'weather.settings'),
    ]) {
      testWidgets('$name: $first first and violet, the rest white', (tester) async {
        await pumpHome(tester, before: setUp);
        await tap(tester, find.byKey(const Key('weather.locate')));
        final order = pillOrder(tester);
        expect(order.first, first, reason: '$order');
        for (final key in order) {
          expect(pill(tester, key).filled, key == first, reason: key);
        }
      });
    }
  });

  testWidgets('the pills\' icons: the place for a city, the crosshair for the phone\'s location', (tester) async {
    await pumpHome(tester);
    expect(pill(tester, 'weather.locate').glyph, LucideGlyph.locateFixed);
    expect(pill(tester, 'weather.city').glyph, LucideGlyph.mapPin);
    await tap(tester, find.byKey(const Key('weather.city')));
    await tester.tap(find.byKey(const Key('city.samarkand')));
    await settle(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await settle(tester);
    await tap(tester, find.byKey(const Key('weather.button')));
    expect(pill(tester, 'weather.city').glyph, LucideGlyph.mapPin);
    expect(pill(tester, 'weather.myLocation').glyph, LucideGlyph.locateFixed);
  });

  testWidgets('a city chosen after the card has gone (the weather came meanwhile) still counts', (tester) async {
    final (h, c) = await pumpHome(tester);
    await tap(tester, find.byKey(const Key('weather.city')));
    expect(find.text('Shaharni tanlang'), findsOne);
    h.locator.current = LocationAccess.granted;
    unawaited(c.read(weatherControllerProvider.notifier).useDeviceLocation());
    await settle(tester);
    expect(card(), findsNothing, reason: 'the button has it now');
    await tester.tap(find.byKey(const Key('city.samarkand')));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(c.read(weatherControllerProvider).city?.id, 'samarkand');
  });

  testWidgets('the header button: the icon and the degrees on every main screen, read in words with the place', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final (_, c) = await pumpHome(tester, deviceLocation: true);
    final button = find.byKey(const Key('weather.button'));
    for (final path in [AtlasRoutes.home, AtlasRoutes.outfits]) {
      c.read(routerProvider).go(path);
      await settle(tester);
      expect(
        find.descendant(of: button, matching: find.text('8°')),
        findsOne,
        reason: path,
      );
      expect(find.byKey(const Key('weather.button.icon.cloudy')), findsOne, reason: path);
      final label = tester.getSemantics(button).label;
      expect(label, contains('8 daraja'), reason: path);
      expect(label, contains('bulutli'), reason: path);
      expect(label, isNot(contains('°')), reason: path);
      expect(tester.getSize(button).height, 48, reason: path);
    }
    semantics.dispose();
  });

  testWidgets('no weather yet: the button is a pin that opens the sheet with the city', (tester) async {
    await pumpHome(tester);
    final button = find.byKey(const Key('weather.button'));
    expect(
      tester.widget<LucideIcon>(find.descendant(of: button, matching: find.byType(LucideIcon))).glyph,
      LucideGlyph.mapPin,
    );
    await tap(tester, button);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.byKey(const Key('weather.city'))), findsOne);
  });

  testWidgets('screen readers hear degrees and per cent, not "+8°"', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHome(
      tester,
      before: (h) => h.backend.script(homeWeather, [JsonReply(200, weatherOf(-3.6, 'snow', 'Qor'))]),
      city: 'samarkand',
    );
    await tap(tester, find.byKey(const Key('weather.button')));
    expect(find.descendant(of: card(), matching: find.text('-4°')), findsOne);
    expect(
      tester.getSemantics(find.descendant(of: card(), matching: find.byKey(const Key('weather.temp')))),
      matchesSemantics(label: 'minus 4 daraja'),
    );
    expect(
      tester.getSemantics(find.byKey(const Key('weather.details'))),
      matchesSemantics(label: 'Sezilishi minus 5 daraja, yog‘in 20 foiz'),
    );
    semantics.dispose();
  });

  for (final (w, h, top, bottom, scale) in [(390.0, 844.0, 47.0, 34.0, 1.0), (320.0, 568.0, 20.0, 0.0, 1.6)]) {
    void setView(WidgetTester tester) {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    void expectWhole(WidgetTester tester, Finder within) {
      expect(tester.takeException(), isNull);
      for (final e in find.descendant(of: within, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final text = p.text.toPlainText();
        expect(p.didExceedMaxLines, isFalse, reason: text);
        expect(p.size.width, greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5), reason: text);
      }
    }

    for (final (t, condition, label) in [
      (24, 'thunderstorm', 'Momaqaldiroq'),
      (-12, 'snow', 'Qor'),
      (18, 'partly_cloudy', 'Qisman bulutli'),
    ]) {
      testWidgets('$w×$h at text $scale: "${signedTemperature(t)} $label" whole in the sheet', (tester) async {
        setView(tester);
        await pumpHome(
          tester,
          city: 'samarkand',
          before: (h) => h.backend.script(homeWeather, [JsonReply(200, weatherOf(t, condition, label))]),
        );
        await tap(tester, find.byKey(const Key('weather.button')));
        expectWhole(tester, card());
        final temp = find.descendant(of: card(), matching: find.byKey(const Key('weather.temp')));
        final cond = find.byKey(const Key('weather.condition'));
        if (scale == 1.0) {
          expect(
            tester.getTopLeft(cond).dx,
            greaterThan(tester.getTopRight(temp).dx),
            reason: 'beside the number when it fits',
          );
        }
      });
    }

    testWidgets('$w×$h at text $scale: the denied card whole, its pills ≥ 48 pt', (tester) async {
      setView(tester);
      await pumpHome(tester, before: (h) => h.locator.onRequest = LocationAccess.denied);
      await tap(tester, find.byKey(const Key('weather.locate')));
      await reveal(tester, card());
      expectWhole(tester, card());
      for (final key in ['weather.useDevice', 'weather.city']) {
        await reveal(tester, find.byKey(Key(key)));
        expect(tester.getSize(find.byKey(Key(key))).height, greaterThanOrEqualTo(48), reason: key);
      }
    });

    testWidgets('$w×$h at text $scale: the sheet and the city list whole, above the tab bar', (tester) async {
      setView(tester);
      await pumpHome(tester, city: 'samarkand');
      await tap(tester, find.byKey(const Key('weather.button')));
      expectWhole(tester, card());
      expect(find.byType(LooklyTabBar).hitTestable(), findsNothing);
      for (final key in ['weather.city', 'weather.myLocation']) {
        final f = find.byKey(Key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        expect(reachable(tester, f), isTrue, reason: key);
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: key);
      }
      await tap(tester, find.byKey(const Key('weather.city')));
      expectWhole(tester, find.byType(BottomSheet).last);
      expect(find.byType(LooklyTabBar).hitTestable(), findsNothing);
      final last = find.byKey(const Key('city.urgench'));
      await tester.scrollUntilVisible(last, 100, scrollable: find.byType(Scrollable).last);
      await tester.pump();
      expect(reachable(tester, last), isTrue);
    });
  }
}
