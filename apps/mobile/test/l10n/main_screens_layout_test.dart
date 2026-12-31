import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/fixtures.dart';
import '../features/outfits/outfit_fixtures.dart';
import '../features/stylist/stylist_fixtures.dart';
import '../support/app_fonts.dart';
import '../support/fake_http.dart';
import '../support/fake_session.dart';

/// The five tabs in each of the app's languages on the smallest phone with
/// the largest text (320×568, text 1.6 and the cap 2.0, docs/plan/M3.md and
/// M4.md): English and
/// Russian words are longer than Uzbek ones, and nothing may overflow or be
/// cut, empty or with content, scrolled from top to end.
void main() {
  setUpAll(loadAppFonts);

  const tabs = {
    AppLanguage.uz: ['Asosiy', 'Garderob', 'Obrazlar', 'Stilist'],
    AppLanguage.en: ['Home', 'Wardrobe', 'Outfits', 'Stylist'],
    AppLanguage.ru: ['Главная', 'Гардероб', 'Образы', 'Стилист'],
  };

  const profile = {AppLanguage.uz: 'Profil', AppLanguage.en: 'Profile', AppLanguage.ru: 'Профиль'};

  for (final language in AppLanguage.values) {
    for (final (scale, content) in [(1.6, false), (1.6, true), (2.0, false), (2.0, true)]) {
      for (final (i, route) in [
        AtlasRoutes.home,
        AtlasRoutes.wardrobe,
        AtlasRoutes.outfits,
        AtlasRoutes.stylist,
        AtlasRoutes.profile,
      ].indexed) {
        testWidgets('${language.name}, ${content ? 'with content' : 'empty'}: $route fits 320×568 at text $scale', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(320, 568) * 3;
          tester.view.devicePixelRatio = 3;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final h = SessionHarness(stored: pair(1));
          _serve(h, content: content);
          final container = ProviderContainer(overrides: appOverrides(h, language: language));
          addTearDown(container.dispose);
          unawaited(h.session.restore());
          await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
          await _settle(tester);
          container.read(routerProvider).go(route);
          await _settle(tester);
          await tester.pump(const Duration(seconds: 1));

          // The screen is in the chosen language: the tab bar says so; the
          // profile, a page over the tabs, by its title.
          final bar = find.byType(LooklyTabBar);
          if (route == AtlasRoutes.profile) {
            expect(find.text(profile[language]!), findsWidgets);
          } else {
            for (final label in tabs[language]!) {
              expect(
                find.descendant(of: bar, matching: find.text(label)),
                findsOneWidget,
                reason: label,
              );
            }
          }
          expect(tester.takeException(), isNull, reason: 'at the top of tab ${i + 1}');
          // Scroll to the end as a person would; an overflow anywhere on the
          // way is reported as an exception.
          for (var step = 0; step < 8; step++) {
            await tester.dragFrom(const Offset(160, 260), const Offset(0, -300));
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull, reason: 'scrolled $step times');
          }
        });
      }
    }
  }
}

/// The lists the tabs load: empty, or a page of each.
void _serve(SessionHarness h, {required bool content}) {
  h.backend.handlers[P.conversations] = (_) =>
      JsonReply(200, content ? conversationsJson([for (var i = 0; i < 6; i++) 'c$i']) : {'conversations': <Object>[]});
  // Photo links valid for the whole test (no refresh timer left pending).
  h.backend.handlers[P.wardrobe] = (_) => JsonReply(
    200,
    jsonDecode(
      jsonEncode({
        'items': [
          if (content)
            for (var i = 0; i < 6; i++) wardrobeItemJson()..['id'] = 'w$i',
        ],
        'nextCursor': null,
      }).replaceAll('2026-10-05T11:00:00.000Z', '2099-01-01T00:00:00.000Z'),
    ),
  );
  h.backend.handlers[P.outfits] = (_) => JsonReply(
    200,
    listJson([
      if (content)
        for (var i = 0; i < 6; i++) summaryJson('o$i'),
    ]),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}
