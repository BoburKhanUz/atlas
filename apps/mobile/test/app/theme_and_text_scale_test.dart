import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/palette.dart';
import 'package:atlas_mobile/core/design/theme_preference.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_http.dart';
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

  AtlasPalette paletteOnScreen(WidgetTester tester) => AtlasPalette.of(tester.element(find.byType(Scaffold).last));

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

  for (final (startup, first) in [(null, Brightness.light), (ThemePreference.dark, Brightness.dark)]) {
    testWidgets(
      'a stored dark look ${startup == null ? 'read after start shows the phone\'s light look first' : 'read before the first frame is the first frame'}',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final h = SessionHarness(stored: pair(1));
        h.kv.values[ThemePreferenceController.storageKey] = 'dark';
        final container = ProviderContainer(
          overrides: [...appOverrides(h), startupThemePreferenceProvider.overrideWithValue(startup)],
        );
        addTearDown(container.dispose);
        unawaited(h.session.restore());
        await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
        expect(Theme.of(tester.element(find.byType(Navigator).first)).brightness, first);
        await _settle(tester);
        expect(paletteOnScreen(tester), AtlasPalette.dark);
      },
    );
  }

  testWidgets('a screen reader can open the setting and pick a look', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final (container, _) = await start(tester);
    container.read(routerProvider).go(AtlasRoutes.profile);
    await _settle(tester);
    final row = find.byKey(const Key('profile.theme'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    expect(tester.getSemantics(row), isSemantics(label: 'Mavzu', value: 'Tizim', isButton: true, hasTapAction: true));

    tester.semantics.tap(find.semantics.byLabel('Mavzu'));
    await _settle(tester);
    final dark = find.byKey(const Key('profile.theme.dark'));
    expect(tester.getSemantics(dark), isSemantics(label: 'Qorong‘i', isButton: true, hasTapAction: true));
    expect(
      tester.getSemantics(find.byKey(const Key('profile.theme.system'))),
      isSemantics(label: 'Tizim', isSelected: true),
    );
    tester.semantics.tap(find.semantics.byLabel('Qorong‘i'));
    await _settle(tester);
    expect(paletteOnScreen(tester), AtlasPalette.dark);
    semantics.dispose();
  });

  testWidgets('the chosen look is the phone\'s, not the account\'s: it stays after signing out', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final (container, h) = await start(tester, stored: 'dark');
    h.backend.handlers[P.logout] = (_) => JsonReply(204, null);
    await tester.runAsync(h.session.logout);
    await _settle(tester);
    expect(h.session.state, isA<Unauthenticated>());
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(find.byType(LooklyTabBar), findsNothing, reason: 'signed out');
    expect(h.kv.values[ThemePreferenceController.storageKey], 'dark');
    expect(AtlasPalette.of(tester.element(find.byType(Scaffold).first)), AtlasPalette.dark);
    expect(container.read(themePreferenceProvider), ThemePreference.dark);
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
