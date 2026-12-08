import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_fonts.dart';
import '../support/fake_http.dart';
import '../support/fake_session.dart';

/// On the smallest phone with the largest text, a tab whose first load
/// failed scrolls its "Qayta urinish" fully clear of the floating tab bar
/// and of the tab's floating button (M5.19; the M5 rule: nothing cut at
/// 320×568 with text up to 1.6).
void main() {
  setUpAll(loadAppFonts);

  for (final (tab, route, path, subTab) in [
    ('Garderob', AtlasRoutes.wardrobe, P.wardrobe, null),
    ('Obrazlar, Saqlangan', AtlasRoutes.outfits, P.outfits, 'Saqlangan'),
    ('Stilist', AtlasRoutes.stylist, P.conversations, null),
    ('Profil', AtlasRoutes.profile, P.profile, null),
  ]) {
    for (final (name, reply, online) in [
      ('error', () => JsonReply(500, errorBody('INTERNAL_ERROR')) as FakeReply, true),
      ('offline', () => TransportFailure(DioExceptionType.connectionError) as FakeReply, false),
    ]) {
      testWidgets('$tab, $name: "Qayta urinish" scrolls clear of the tab bar and the floating button', (tester) async {
        tester.view.physicalSize = const Size(320, 568) * 3;
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final h = SessionHarness(stored: pair(1), online: online);
        h.backend.handlers[path] = (_) => reply();
        final container = ProviderContainer(overrides: appOverrides(h));
        addTearDown(container.dispose);
        unawaited(h.session.restore());
        await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
        await _settle(tester);
        container.read(routerProvider).go(route);
        await _settle(tester);
        if (subTab != null) {
          await tester.tap(find.text(subTab));
          await _settle(tester);
        }
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(name == 'error' ? ErrorStateView : OfflineStateView), findsOneWidget);

        final retry = find.widgetWithText(LooklyPillButton, 'Qayta urinish');
        expect(retry, findsOneWidget);
        // Scroll as a person would: wherever the finger lands, to the end.
        for (var i = 0; i < 6; i++) {
          await tester.dragFrom(const Offset(160, 300), const Offset(0, -300));
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(tester.takeException(), isNull);
        final pill = tester.getRect(retry);
        final bar = tester.getRect(find.byType(LooklyTabBar));
        expect(pill.bottom, lessThanOrEqualTo(bar.top), reason: 'under the tab bar');
        for (final key in ['wardrobe.add', 'stylist.new']) {
          final fab = find.byKey(Key(key));
          if (fab.evaluate().isEmpty) continue;
          expect(pill.overlaps(tester.getRect(fab)), isFalse, reason: 'under the floating button');
        }
      });
    }
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}
