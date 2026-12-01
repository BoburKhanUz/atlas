import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart' show RenderBox, RenderParagraph;
import 'package:flutter/widgets.dart' show ClipRRect, FittedBox, Key, Padding, RichText, Scrollable, Size;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_fonts.dart';
import 'home_harness.dart';

/// Layout checks that measure text, so they use the app's real font (the
/// test font draws every letter as a square, wider than Manrope).
void main() {
  setUpAll(loadAppFonts);

  for (final (w, h, scale) in [(390.0, 844.0, 1.0), (360.0, 800.0, 1.0), (390.0, 844.0, 1.6), (320.0, 568.0, 1.6)]) {
    testWidgets('$w×$h at text $scale: no word in the weather and wardrobe tiles is broken across lines', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w, h);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester, city: 'tashkent');
      for (final key in ['home.weather', 'home.wardrobe']) {
        await reveal(tester, find.byKey(Key(key)));
        final paragraphs = find.descendant(of: find.byKey(Key(key)), matching: find.byType(RichText));
        expect(paragraphs, findsWidgets);
        for (final e in paragraphs.evaluate()) {
          final p = e.renderObject! as RenderParagraph;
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

  testWidgets('iPhone 390×844 with its safe areas: the tab bar floats above the home indicator with room at the sides, '
      'and the last card scrolls clear of it', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    await pumpHome(tester, city: 'tashkent');
    final bar = tester.getRect(find.byType(LooklyTabBar));
    final capsule = tester.getRect(
      find.descendant(of: find.byType(LooklyTabBar), matching: find.byType(ClipRRect)).first,
    );
    expect(capsule.bottom, lessThanOrEqualTo(844 - 34), reason: 'above the home indicator');
    expect(capsule.left, greaterThanOrEqualTo(16));
    expect(390 - capsule.right, greaterThanOrEqualTo(16));
    expect(bar.bottom, 844);
    // The greeting starts below the status bar.
    expect(tester.getRect(find.byKey(const Key('home.date'))).top, greaterThanOrEqualTo(47));
    // Scrolled to the end, the stylist card ends above the floating bar.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -4000));
    await settle(tester);
    final last = tester.getRect(find.byKey(const Key('home.stylist')));
    expect(last.bottom, lessThanOrEqualTo(capsule.top), reason: 'not hidden under the tab bar');
  });
}
