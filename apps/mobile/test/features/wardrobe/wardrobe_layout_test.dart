import 'dart:convert';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show ClipRRect, Key, Offset, RichText, Scrollable, Size;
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
    testWidgets('$w×$h at text $scale: title, filter and names whole; the last row scrolls clear of the add '
        'button and the tab bar', (tester) async {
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
      expect((tester.renderObject<RenderParagraph>(title)).didExceedMaxLines, isFalse);
      // Every category pill's label whole (the row itself scrolls sideways).
      for (final key in ['all', 'outerwear', 'shirt']) {
        final pill = find.byKey(Key('wardrobe.category.$key'));
        final p = tester.renderObject<RenderParagraph>(find.descendant(of: pill, matching: find.byType(RichText)));
        expect(p.didExceedMaxLines, isFalse, reason: key);
        expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: key);
      }
      // The add button: "Qo‘shish" with its icon on a regular phone; on a
      // narrow one or with large text only the icon (read aloud as
      // "Kiyim qo‘shish"), so it never covers a row of clothes.
      final add = find.byKey(const Key('wardrobe.add'));
      final labelled = w >= 360 && scale <= 1.3;
      expect(find.descendant(of: add, matching: find.text('Qo‘shish')), labelled ? findsOneWidget : findsNothing);
      expect(find.bySemanticsLabel('Kiyim qo‘shish'), findsOneWidget);
      if (!labelled) expect(tester.getSize(add).width, lessThanOrEqualTo(56));
      // The garment names: no word broken.
      expectWhole(tester, find.byKey(const Key('wardrobe.item.item-1')), 'the first tile');

      // At the very end, the last tile ends above the add button and the bar.
      final page = find.ancestor(of: find.text('Garderobim'), matching: find.byType(Scrollable)).first;
      await tester.drag(page, const Offset(0, -8000));
      await settle(tester);
      final last = tester.getRect(find.byKey(const Key('wardrobe.item.item-7')));
      final addRect = tester.getRect(add);
      final bar = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(ClipRRect)).first,
      );
      expect(last.bottom, lessThanOrEqualTo(addRect.top), reason: 'not under the add button');
      expect(addRect.bottom, lessThanOrEqualTo(bar.top), reason: 'the add button above the tab bar');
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

  testWidgets('360×740 at text 1.6: the add button stands on the page background, so no tile shows under it', (
    tester,
  ) async {
    await smallAndroid(tester);
    final (_, c) = await pumpHome(tester, wardrobe: [JsonReply(200, freshItems(6))]);
    c.read(routerProvider).go(AtlasRoutes.wardrobe);
    await settle(tester);
    final add = tester.getRect(find.byKey(const Key('wardrobe.add')));
    final band = find.byKey(const Key('page.fabBackground'));
    expect(band, findsOneWidget);
    final rect = tester.getRect(band);
    expect(rect.left, 0);
    expect(rect.right, 360);
    expect(rect.top, lessThan(add.top), reason: 'the background starts above the button');
    expect(rect.bottom, greaterThanOrEqualTo(add.bottom));
    // A tap on the solid background, where a hidden tile may lie, opens
    // nothing.
    final router = c.read(routerProvider);
    await tester.tapAt(Offset(AtlasSpacing.screen + 4, rect.top + AtlasSpacing.lg + 8));
    await settle(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, AtlasRoutes.wardrobe);
  });

  testWidgets('an empty wardrobe has one way to add: the card\'s button, no floating button over it', (tester) async {
    await smallAndroid(tester);
    final (_, c) = await pumpHome(tester, wardrobe: [JsonReply(200, freshItems(0))]);
    c.read(routerProvider).go(AtlasRoutes.wardrobe);
    await settle(tester);
    expect(find.byKey(const Key('wardrobe.empty')), findsOneWidget);
    expect(find.text('Kiyim qo‘shish'), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.add')), findsNothing);
  });
}
