import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show DecoratedBox, Key, RichText, Scrollable, Size;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import 'home_harness.dart';

/// Layout checks that measure text, so they use the app's real font (the
/// test font draws every letter as a square, wider than Manrope).
void main() {
  setUpAll(loadAppFonts);

  /// Every text of [within] whole: not cut, no word split.
  void expectWhole(WidgetTester tester, Finder within, String where) {
    final paragraphs = find.descendant(of: within, matching: find.byType(RichText));
    expect(paragraphs, findsWidgets, reason: where);
    for (final e in paragraphs.evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}" in $where: cut');
      // The longest word's width: narrower than that, a word is split.
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" in $where',
      );
    }
  }

  for (final (w, h, scale) in [
    (390.0, 844.0, 1.0),
    (360.0, 800.0, 1.0),
    (390.0, 844.0, 1.6),
    (320.0, 568.0, 1.6),
    (320.0, 568.0, 2.0),
  ]) {
    // Today's card with an outfit, with no clothes yet ("Kiyim qo‘shish")
    // and when they could not be read ("Qayta urinish").
    for (final (state, wardrobe, button) in [
      ('with clothes', null, 'outfit.wearToday'),
      ('empty', [JsonReply(200, homeItems(0))], 'home.outfits'),
      ('not loaded', [JsonReply(500, errorBody('INTERNAL_ERROR'))], 'home.wardrobe.retry'),
    ]) {
      testWidgets('$w×$h at text $scale, wardrobe $state: nothing in the header and in today\'s card is cut, its '
          'button inside it and at least 48 pt tall', (tester) async {
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpHome(tester, city: 'tashkent', wardrobe: wardrobe);
        expect(tester.takeException(), isNull);
        expectWhole(tester, find.byKey(const Key('weather.button')), 'the weather');
        final today = find.byKey(const Key('home.today'));
        await reveal(tester, today);
        await reveal(tester, find.byKey(Key(button)));
        expectWhole(tester, today, 'today\'s card');
        final card = tester.getRect(today);
        final r = tester.getRect(find.byKey(Key(button)));
        expect(r.left, greaterThanOrEqualTo(card.left));
        expect(r.right, lessThanOrEqualTo(card.right));
        expect(r.bottom, lessThanOrEqualTo(card.bottom));
        expect(r.height, greaterThanOrEqualTo(48));
      });
    }
  }

  for (final (w, scale) in [(390.0, 1.0), (320.0, 1.0), (390.0, 2.0), (320.0, 2.0)]) {
    testWidgets('$w pt at text $scale: the tab labels are whole and of one size', (tester) async {
      tester.view.physicalSize = Size(w, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester);
      final sizes = <double>{};
      for (final label in ['Asosiy', 'Garderob', 'Obrazlar', 'Stilist']) {
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byType(LooklyTabBar), matching: find.text(label)),
        );
        expect(p.didExceedMaxLines, isFalse, reason: label);
        expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: label);
        sizes.add(double.parse(p.textScaler.scale(p.text.style!.fontSize!).toStringAsFixed(2)));
      }
      expect(sizes, hasLength(1));
      if (scale == 1 && w == 390) expect(sizes.single, 12, reason: 'room enough: not shrunk');
    });
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0), // iPhone 14: status bar, home indicator
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0), // a small phone without a home indicator
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h (safe areas $top/$bottom) at text $scale: the tab bar floats above the home indicator with '
        'room at the sides, the date starts below the status bar, and the week scrolls clear of the bar', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester, city: 'tashkent');
      final block = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(DecoratedBox)).first,
      );
      expect(block.bottom, lessThanOrEqualTo(h - bottom), reason: 'above the home indicator');
      expect(block.left, greaterThanOrEqualTo(12));
      expect(w - block.right, greaterThanOrEqualTo(12));
      expect(tester.getRect(find.byKey(const Key('home.date'))).top, greaterThanOrEqualTo(top));
      // Scrolled to the very end, the week ends above the bar.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
      await settle(tester);
      for (var day = 1; day <= 7; day++) {
        final r = tester.getRect(find.byKey(Key('home.week.$day')));
        expect(block.top - r.bottom, greaterThanOrEqualTo(12), reason: 'day $day not covered by the tab bar');
        expect(r.right, lessThanOrEqualTo(w), reason: 'day $day on screen');
      }
    });
  }
}
