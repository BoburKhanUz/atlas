import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/palette.dart';
import 'package:atlas_mobile/core/design/theme_preference.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_session.dart';

/// The app's look follows the phone unless the profile says otherwise, and
/// text follows the phone's size up to 2.0 (M4).
void main() {
  Future<(ProviderContainer, SessionHarness)> start(WidgetTester tester, {String? stored}) async {
    tester.view.physicalSize = const Size(360, 800) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final h = SessionHarness(stored: pair(1));
    if (stored != null) h.kv.values[ThemePreferenceController.storageKey] = stored;
    final container = ProviderContainer(overrides: appOverrides(h));
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await _settle(tester);
    return (container, h);
  }

  AtlasPalette paletteOnScreen(WidgetTester tester) => AtlasPalette.of(tester.element(find.byType(LooklyTabBar)));

  testWidgets('a phone set to dark gets the dark look', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester);
    expect(paletteOnScreen(tester), AtlasPalette.dark);
    expect(Theme.of(tester.element(find.byType(LooklyTabBar))).brightness, Brightness.dark);
  });

  testWidgets('a phone set to light gets the light look', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester);
    expect(paletteOnScreen(tester), AtlasPalette.light);
  });

  testWidgets('a look stored on the phone wins over the phone\'s appearance', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await start(tester, stored: 'dark');
    expect(paletteOnScreen(tester), AtlasPalette.dark);
  });

  testWidgets('choosing "Qorong‘i" in the profile turns the app dark and is kept on the phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final (container, h) = await start(tester);
    container.read(routerProvider).go(AtlasRoutes.profile);
    await _settle(tester);

    final row = find.byKey(const Key('profile.theme'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    expect(find.descendant(of: row, matching: find.text('Tizim')), findsOneWidget);
    await tester.tap(row);
    await _settle(tester);
    expect(find.byKey(const Key('profile.themeSheet')), findsOneWidget);
    for (final label in ['Tizim', 'Yorug‘', 'Qorong‘i']) {
      expect(find.descendant(of: find.byKey(const Key('profile.themeSheet')), matching: find.text(label)), findsOne);
    }

    await tester.tap(find.byKey(const Key('profile.theme.dark')));
    await _settle(tester);
    expect(find.byKey(const Key('profile.themeSheet')), findsNothing);
    expect(paletteOnScreen(tester), AtlasPalette.dark);
    expect(find.descendant(of: row, matching: find.text('Qorong‘i')), findsOneWidget);
    expect(h.kv.values[ThemePreferenceController.storageKey], 'dark');

    // And back to following the phone.
    await tester.tap(row);
    await _settle(tester);
    await tester.tap(find.byKey(const Key('profile.theme.system')));
    await _settle(tester);
    expect(paletteOnScreen(tester), AtlasPalette.light);
    expect(h.kv.values[ThemePreferenceController.storageKey], 'system');
  });

  for (final (phone, expected) in [(1.0, 1.0), (1.8, 1.8), (2.0, 2.0), (3.0, 2.0)]) {
    testWidgets('the phone\'s text size $phone gives $expected in the app', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = phone;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester);
      final scaler = MediaQuery.textScalerOf(tester.element(find.byType(LooklyTabBar)));
      expect(scaler.scale(10), closeTo(10 * expected, 0.001));
    });
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}
