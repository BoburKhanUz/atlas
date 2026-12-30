import 'dart:convert';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_row.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show DecoratedBox, Key, Offset, RichText, Scrollable, Size;
import 'package:flutter_test/flutter_test.dart';

import '../../app/home/home_harness.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';

/// The Wardrobe tab's layout, measured with the app's real font.
void main() {
  setUpAll(loadAppFonts);

  void expectWhole(WidgetTester tester, Finder within, String where) {
    for (final e in find.descendant(of: within, matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      // No word split across lines (narrower than the longest word).
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" in $where',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: title, filter and names whole; the last row scrolls clear of '
        'the tab bar', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Photo links that are still valid (the shared fixture's are long
      // expired, which would schedule link refreshes).
      final fresh = jsonDecode(
        jsonEncode(homeItems(7)).replaceAll('2026-10-05T11:00:00.000Z', '2099-01-01T00:00:00.000Z'),
      );
      final (_, c) = await pumpHome(tester, wardrobe: [JsonReply(200, fresh)]);
      c.read(routerProvider).go(AtlasRoutes.wardrobe);
      await settle(tester);

      // The title on one line, below the status bar.
      final title = find.text('Garderobim');
      expect(tester.getRect(title).top, greaterThanOrEqualTo(top));
      expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
      // Every category pill's label whole (the row itself scrolls sideways).
      for (final key in ['all', 'outerwear', 'shirt']) {
        final pill = find.byKey(Key('wardrobe.category.$key'));
        final row = find.descendant(of: find.byType(LooklyPillRow), matching: find.byType(Scrollable));
        await tester.scrollUntilVisible(pill, 80, scrollable: row);
        final p = tester.renderObject<RenderParagraph>(find.descendant(of: pill, matching: find.byType(RichText)));
        expect(p.didExceedMaxLines, isFalse, reason: key);
        expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: key);
      }
      // The tab bar's add button, read aloud as "Kiyim qo‘shish".
      final add = find.byKey(const Key('shell.addItem'));
      expect(find.bySemanticsLabel('Kiyim qo‘shish'), findsOneWidget);
      expect(tester.getSize(add).shortestSide, greaterThanOrEqualTo(kAtlasMinTouchTarget));
      // The garment names: no word broken.
      expectWhole(tester, find.byKey(const Key('wardrobe.item.item-1')), 'the first tile');

      // At the very end, the last tile ends above the bar.
      final page = find.ancestor(of: find.text('Garderobim'), matching: find.byType(Scrollable)).first;
      await tester.drag(page, const Offset(0, -8000));
      await settle(tester);
      final last = tester.getRect(find.byKey(const Key('wardrobe.item.item-7')));
      final bar = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(DecoratedBox)).first,
      );
      expect(last.bottom, lessThanOrEqualTo(bar.top), reason: 'not under the tab bar');
      expect(bar.bottom, lessThanOrEqualTo(h - bottom), reason: 'above the home indicator');
    });
  }

  Future<void> smallAndroid(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 24 * 3, bottom: 16 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: 16 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Map<String, Object?> freshItems(int n) =>
      jsonDecode(jsonEncode(homeItems(n)).replaceAll('2026-10-05T11:00:00.000Z', '2099-01-01T00:00:00.000Z'))
          as Map<String, Object?>;

  testWidgets('360×740 at text 1.6: a long garment name is shown whole, never cut', (tester) async {
    await smallAndroid(tester);
    final items = freshItems(3);
    final first = (items['items']! as List).first as Map<String, Object?>;
    first
      ..['category'] = 'pants'
      ..['subcategory'] = 'trousers'
      ..['colors'] = ['navy'];
    final (_, c) = await pumpHome(tester, wardrobe: [JsonReply(200, items)]);
    c.read(routerProvider).go(AtlasRoutes.wardrobe);
    await settle(tester);
    final tile = find.byKey(const Key('wardrobe.item.item-1'));
    final name = find.descendant(of: tile, matching: find.text('To‘q ko‘k klassik shim'));
    expect(name, findsOneWidget);
    final p = tester.renderObject<RenderParagraph>(name);
    expect(p.didExceedMaxLines, isFalse, reason: 'no "…"');
    expect(
      p.size.height,
      greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width) - 0.5),
      reason: 'every line laid out',
    );
    final box = tester.getRect(name);
    final card = tester.getRect(tile);
    expect(box.bottom, lessThanOrEqualTo(card.bottom + 0.5), reason: 'inside its tile, not clipped');
  });
}
