import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderBox, RenderParagraph;
import 'package:flutter/widgets.dart' show ClipRRect, FittedBox, Key, Padding, RichText, Scrollable, Size;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import 'home_harness.dart';

/// Layout checks that measure text, so they use the app's real font (the
/// test font draws every letter as a square, wider than Manrope).
void main() {
  setUpAll(loadAppFonts);

  for (final (w, h, scale) in [(390.0, 844.0, 1.0), (360.0, 800.0, 1.0), (390.0, 844.0, 1.6), (320.0, 568.0, 1.6)]) {
    // The wardrobe tile with clothes, empty (its "Qo‘shish" pill) and not
    // loaded (its "Qayta urinish" pill).
    for (final (state, wardrobe, pill) in [
      ('with clothes', null, null),
      ('empty', [JsonReply(200, homeItems(0))], 'home.addItem'),
      ('not loaded', [JsonReply(500, errorBody('INTERNAL_ERROR'))], 'home.wardrobe.retry'),
    ]) {
      testWidgets('$w×$h at text $scale, wardrobe $state: no word in the weather and wardrobe tiles is broken '
          'across lines or cut', (tester) async {
        tester.view.physicalSize = Size(w, h);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpHome(tester, city: 'tashkent', wardrobe: wardrobe);
        if (pill != null) {
          await reveal(tester, find.byKey(const Key('home.wardrobe')));
          final tile = tester.getRect(find.byKey(const Key('home.wardrobe')));
          final button = tester.getRect(find.byKey(Key(pill)));
          expect(
            tile.left <= button.left && button.right <= tile.right && button.bottom <= tile.bottom,
            isTrue,
            reason: 'the pill inside its tile',
          );
        }
        for (final key in ['home.weather', 'home.wardrobe']) {
          await reveal(tester, find.byKey(Key(key)));
          final paragraphs = find.descendant(of: find.byKey(Key(key)), matching: find.byType(RichText));
          expect(paragraphs, findsWidgets);
          for (final e in paragraphs.evaluate()) {
            final p = e.renderObject! as RenderParagraph;
            expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}" in $key: cut');
            // The longest word's width: narrower than that, a word is split.
            expect(
              p.size.width,
              greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
              reason: '"${p.text.toPlainText()}" in $key',
            );
          }
        }
      });
    }
  }

  testWidgets('390×844 at text 1.0: the tab labels are drawn at full size (none shrunk to fit its pill)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester);
    for (final label in ['Bosh sahifa', 'Garderob', 'Obrazlar', 'Stilist', 'Profil']) {
      final box = find.ancestor(of: find.text(label), matching: find.byType(FittedBox)).first;
      final fitted = tester.getSize(box);
      final natural = tester
          .renderObject<RenderBox>(find.ancestor(of: find.text(label), matching: find.byType(Padding)).first)
          .size;
      expect(fitted.width, greaterThanOrEqualTo(natural.width - 0.5), reason: label);
    }
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0), // iPhone 14: status bar, home indicator
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0), // a small phone without a home indicator
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h (safe areas $top/$bottom) at text $scale: the tab bar floats above the home indicator with '
        'room at the sides, the date starts below the status bar, the occasion labels are whole, and the last card '
        'scrolls clear of the bar', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester, city: 'tashkent');
      final capsule = tester.getRect(
        find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(ClipRRect)).first,
      );
      expect(capsule.bottom, lessThanOrEqualTo(h - bottom), reason: 'above the home indicator');
      expect(capsule.left, greaterThanOrEqualTo(16));
      expect(w - capsule.right, greaterThanOrEqualTo(16));
      expect(tester.getRect(find.byKey(const Key('home.date'))).top, greaterThanOrEqualTo(top));
      // Every occasion label whole in its chip, measured with the real font.
      for (final o in ['work', 'wedding', 'date', 'travel', 'casual', 'other']) {
        final chip = find.byKey(Key('home.occasion.$o'));
        await tester.scrollUntilVisible(chip, 120, scrollable: find.byType(Scrollable).first);
        final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: chip, matching: find.byType(RichText)).first,
        );
        expect(p.didExceedMaxLines, isFalse, reason: o);
        expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: o);
        expect(tester.getRect(chip).right, lessThanOrEqualTo(w), reason: '$o on screen');
      }
      // Scrolled to the very end, the stylist card ends a card gap above the bar.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
      await settle(tester);
      final last = tester.getRect(find.byKey(const Key('home.stylist')));
      expect(capsule.top - last.bottom, greaterThanOrEqualTo(12), reason: 'not covered by the tab bar');
    });
  }
}
