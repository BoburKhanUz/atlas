import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/fixtures.dart';
import '../features/outfits/outfit_fixtures.dart';
import '../features/stylist/stylist_fixtures.dart';
import '../support/app_fonts.dart';
import '../support/fake_http.dart';
import '../support/fake_session.dart';

/// The bottom of the tab pages on a small Android phone with the app's
/// largest text (360×740, text 1.6): the tab bar and the offline banner
/// stand on the page's own background, so no page content shows around or
/// under them, and the Stylist tab's first button is whole and in view.
void main() {
  setUpAll(loadAppFonts);

  Future<SessionHarness> pump(
    WidgetTester tester, {
    required String route,
    bool online = true,
    bool content = false,
    Size size = const Size(360, 740),
    double scale = 1.6,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 24 * 3, bottom: 16 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: 16 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = SessionHarness(stored: pair(1), online: online);
    h.backend.handlers[P.conversations] = (_) => JsonReply(
      200,
      content ? conversationsJson([for (var i = 0; i < 9; i++) 'c$i']) : {'conversations': <Object>[]},
    );
    // Photo links valid for the whole test (no refresh timer left pending).
    h.backend.handlers[P.wardrobe] = (_) => JsonReply(
      200,
      jsonDecode(
        jsonEncode({
          'items': [
            if (content)
              for (var i = 0; i < 9; i++) wardrobeItemJson()..['id'] = 'w$i',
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
    final container = ProviderContainer(overrides: appOverrides(h));
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await _settle(tester);
    container.read(routerProvider).go(route);
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    return h;
  }

  Rect background(WidgetTester tester) => tester.getRect(find.byKey(const Key('shell.barBackground')));

  testWidgets('the tab bar stands on the page background, from above the bar to the bottom edge', (tester) async {
    await pump(tester, route: AtlasRoutes.profile);
    final box = find.byKey(const Key('shell.barBackground'));
    expect(box, findsOneWidget);
    expect(tester.widget<ColoredBox>(box).color, AtlasColors.background);
    final rect = background(tester);
    final bar = tester.getRect(find.byType(LooklyTabBar));
    expect(rect.left, 0);
    expect(rect.right, 360);
    expect(rect.bottom, 740, reason: 'down to the bottom edge, round the home indicator');
    expect(rect.top, lessThanOrEqualTo(bar.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline: the banner stands on the same background, above the tab bar', (tester) async {
    await pump(tester, route: AtlasRoutes.profile, online: false);
    final banner = find.byKey(const Key('networkBanner'));
    expect(banner, findsOneWidget);
    final rect = tester.getRect(banner);
    final bar = tester.getRect(find.byType(LooklyTabBar));
    expect(background(tester).top, lessThanOrEqualTo(rect.top), reason: 'nothing of the page beside the banner');
    expect(rect.bottom, lessThanOrEqualTo(bar.top));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stylist, no conversation yet: "Suhbat boshlash" is one line beside its icon, fully above the '
      'tab bar without scrolling', (tester) async {
    await pump(tester, route: AtlasRoutes.stylist);
    final start = find.byKey(const Key('stylist.start'));
    expect(start, findsOneWidget);
    final label = find.descendant(of: start, matching: find.text('Suhbat boshlash'));
    final p = tester.renderObject<RenderParagraph>(label);
    final lines = p
        .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 'Suhbat boshlash'.length))
        .map((b) => b.top.round())
        .toSet();
    expect(lines, hasLength(1), reason: 'one line');
    final button = tester.getRect(start);
    expect(
      button.bottom,
      lessThanOrEqualTo(background(tester).top - AtlasSpacing.md),
      reason: 'not behind the tab bar, nor in the fade above it',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stylist, no conversation yet, on a 320×568 phone at text 1.6: scrolled to its end, '
      '"Suhbat boshlash" is whole and above the tab bar', (tester) async {
    await pump(tester, route: AtlasRoutes.stylist, size: const Size(320, 568));
    final page = find.byType(CustomScrollView).first;
    final position = tester
        .state<ScrollableState>(find.descendant(of: page, matching: find.byType(Scrollable)).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pump(const Duration(milliseconds: 100));
    final button = tester.getRect(find.byKey(const Key('stylist.start')));
    expect(button.top, greaterThanOrEqualTo(0));
    expect(button.bottom, lessThanOrEqualTo(background(tester).top - AtlasSpacing.md));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stylist with conversations: "Yangi suhbat" has no background band behind it (only Wardrobe has one)', (
    tester,
  ) async {
    await pump(tester, route: AtlasRoutes.stylist, content: true);
    expect(find.byKey(const Key('stylist.new')), findsOneWidget);
    expect(find.byKey(const Key('page.fabBackground')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  // Every tab, scrolled to its end, on both phones: no line of the page
  // reaches into the fade above the bar (nor behind the floating button's
  // background, where the tab has one).
  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(360, 740), 1.6)]) {
    for (final route in [
      AtlasRoutes.home,
      AtlasRoutes.wardrobe,
      AtlasRoutes.outfits,
      AtlasRoutes.stylist,
      AtlasRoutes.profile,
    ]) {
      testWidgets('$route at ${size.width.toInt()}×${size.height.toInt()}, text $scale: at the end of the page '
          'all of it is above the tab bar', (tester) async {
        await pump(tester, route: route, content: true, size: size, scale: scale);
        final page = find.byType(CustomScrollView).first;
        final position = tester
            .state<ScrollableState>(find.descendant(of: page, matching: find.byType(Scrollable)).first)
            .position;
        for (var i = 0; i < 5; i++) {
          position.jumpTo(position.maxScrollExtent);
          await tester.pump(const Duration(milliseconds: 100));
        }
        final fab = find.byKey(const Key('page.fabBackground'));
        final limit = fab.evaluate().isEmpty ? background(tester).top - AtlasSpacing.md : tester.getRect(fab).top;
        var lines = 0;
        for (final e in find.descendant(of: page, matching: find.byType(RichText)).evaluate()) {
          final box = e.renderObject! as RenderBox;
          if (!box.hasSize || !box.attached) continue;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          if (rect.bottom <= 0 || rect.top >= size.height || rect.width == 0) continue;
          lines++;
          expect(
            rect.bottom,
            lessThanOrEqualTo(limit + 0.5),
            reason: '"${(box as RenderParagraph).text.toPlainText()}" is not behind the bar or the button',
          );
        }
        expect(lines, greaterThan(0), reason: 'the page shows something');
        expect(tester.takeException(), isNull);
      });
    }
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}
