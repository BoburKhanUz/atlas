import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

/// The item page (the owner's mockup `design/m5-item-detail.png`), with the
/// app's real font: two attributes to check and one correction.
void main() {
  setUpAll(loadAppFonts);

  Future<App> open(WidgetTester tester, {String category = 'shirt'}) async {
    final app = App(tester);
    app.item = (id, r) => r.method == 'GET'
        ? JsonReply(200, {
            'item': itemJson(
              id,
              category: category,
              expiresAt: DateTime.utc(2099),
              confidences: {'category': 0.92, 'material': 0.2, 'fit': 0.2},
              correctionLog: [
                {'field': 'pattern', 'from': 'striped', 'to': 'solid', 'at': '2026-12-01T10:00:00.000Z'},
              ],
            ),
          })
        : null;
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    await app.settle();
    return app;
  }

  void expectWhole(WidgetTester tester, Finder within, String where) {
    for (final e in find.descendant(of: within, matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"${p.text.toPlainText()}" in $where: no word split',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: buttons ≥ 48 pt, nothing cut, the end reachable', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      expect(tester.takeException(), isNull);

      // The round buttons below the status bar, each a 48 pt target.
      for (final key in ['item.back', 'item.edit', 'item.more']) {
        final r = tester.getRect(find.byKey(Key(key)));
        expect(r.size, const Size(48, 48), reason: key);
        expect(r.top, greaterThanOrEqualTo(top), reason: key);
      }
      final page = find.descendant(of: find.byType(ItemDetailScreen), matching: find.byType(Scrollable)).first;
      expectWhole(tester, find.byKey(const Key('item.name')), 'the name');
      // Each row of attributes whole, and the "To‘g‘ri" / "Tuzatish" of
      // the two to check at least 48 pt tall.
      for (final field in ['category', 'material', 'pattern', 'fit', 'formality']) {
        // (Found on screen: a row scrolled out of view would check nothing.)
        final row = find.byKey(Key('review.$field'));
        await tester.scrollUntilVisible(row, 120, scrollable: page);
        expect(
          find.descendant(of: row, matching: find.byType(RichText)),
          findsWidgets,
          reason: field,
        );
        expectWhole(tester, row, field);
      }
      for (final field in ['material', 'fit']) {
        final row = find.byKey(Key('review.$field'));
        await tester.scrollUntilVisible(row, 120, scrollable: page);
        final ok = find.descendant(of: row, matching: find.text('To‘g‘ri'));
        expect(tester.getSize(find.ancestor(of: ok, matching: find.byType(InkWell)).first).height, 48);
      }
      // The correction at the very end, above the bottom edge.
      await tester.drag(page, const Offset(0, -6000));
      await pumpFor(tester);
      final correction = tester.getRect(find.byKey(const Key('item.correction')));
      expect(correction.bottom, lessThanOrEqualTo(h - bottom));
      expect(tester.takeException(), isNull);

      // The delete question: both choices whole and at least 48 pt.
      await tester.tap(find.byKey(const Key('item.more')));
      await pumpFor(tester);
      await tester.tap(find.byKey(const Key('item.delete')));
      await pumpFor(tester);
      expect(find.text('Kiyimni o‘chirasizmi?'), findsOneWidget);
      final cancel = find.ancestor(of: find.text('Bekor qilish'), matching: find.byType(LooklyPillButton));
      for (final f in [cancel, find.byKey(const Key('item.confirmDelete'))]) {
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48));
      }
      expectWhole(tester, find.byType(Dialog), 'the delete question');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the corrected field: "Naqsh: Yo‘l-yo‘l → Bir rangli", the new value in bold', (tester) async {
    await open(tester);
    final page = find.descendant(of: find.byType(ItemDetailScreen), matching: find.byType(Scrollable)).first;
    final line = find.byKey(const Key('item.correction'));
    await tester.scrollUntilVisible(line, 200, scrollable: page);
    final text = tester.widget<Text>(line);
    expect(text.textSpan!.toPlainText(), 'Naqsh: Yo‘l-yo‘l → Bir rangli');
    final last = (text.textSpan! as TextSpan).children!.last as TextSpan;
    expect((last.text, last.style?.fontWeight), ('Bir rangli', FontWeight.w800));
  });

  testWidgets('round buttons: Lucide icons; read as buttons with their names and tap actions', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    final glyphs = {
      // The colour the icon is painted in (the button's default is the theme's violet).
      for (final b in tester.widgetList<RoundIconButton>(find.byType(RoundIconButton)))
        b.label: (
          b.glyph,
          tester.widget<LucideIcon>(find.descendant(of: find.byWidget(b), matching: find.byType(LucideIcon))).color,
        ),
    };
    expect(glyphs, {
      'Orqaga': (LucideGlyph.chevronLeft, AtlasColors.textPrimary),
      'Tuzatish': (LucideGlyph.pencil, AtlasColors.textPrimary),
      'Yana': (LucideGlyph.ellipsis, AtlasColors.textPrimary),
    });
    for (final label in ['Orqaga', 'Tuzatish', 'Yana']) {
      expect(
        tester.getSemantics(find.byWidgetPredicate((w) => w is RoundIconButton && w.label == label)),
        isSemantics(label: label, isButton: true, isEnabled: true, hasEnabledState: true, hasTapAction: true),
      );
    }
    // A screen reader's tap on "Orqaga" goes back to the wardrobe.
    tester.semantics.performAction(find.semantics.byLabel('Orqaga'), SemanticsAction.tap);
    await pumpFor(tester);
    await tester.pump(const Duration(seconds: 2)); // the page's exit transition
    expect(find.byType(ItemDetailScreen), findsNothing);
    semantics.dispose();
  });

  testWidgets('the system back (Android) still leaves the page', (tester) async {
    final app = await open(tester);
    await tester.binding.handlePopRoute();
    await app.settle();
    await tester.pump(const Duration(seconds: 2)); // the page's exit transition
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(app.location, AtlasRoutes.wardrobe);
  });

  for (final (w, scale) in [(320.0, 1.6), (390.0, 1.6), (360.0, 1.3)]) {
    testWidgets('$w pt at text $scale: long values ("Aksessuarlar") are never split', (tester) async {
      tester.view.physicalSize = Size(w * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, category: 'accessory');
      final page = find.descendant(of: find.byType(ItemDetailScreen), matching: find.byType(Scrollable)).first;
      final row = find.byKey(const Key('review.category'));
      await tester.scrollUntilVisible(row, 120, scrollable: page);
      expect(find.descendant(of: row, matching: find.text('Aksessuarlar')), findsOneWidget);
      expectWhole(tester, row, 'category');
    });
  }

  // The delete question's two buttons side by side only when both labels
  // fit on one line (a narrow phone or larger text stacks them).
  for (final (w, scale) in [(320.0, 1.0), (340.0, 1.0), (360.0, 1.1), (390.0, 1.0), (390.0, 1.6)]) {
    testWidgets('$w pt at text $scale: the delete choices keep their labels on one line', (tester) async {
      tester.view.physicalSize = Size(w * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);
      await tester.tap(find.byKey(const Key('item.more')));
      await pumpFor(tester);
      await tester.tap(find.byKey(const Key('item.delete')));
      await pumpFor(tester);
      for (final label in ['Bekor qilish', 'O‘chirish']) {
        final p = tester.renderObject<RenderParagraph>(find.text(label));
        expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5), reason: label);
      }
    });
  }

  testWidgets('the round buttons answer a tap anywhere in their 48 pt square', (tester) async {
    final app = await open(tester);
    final back = tester.getRect(find.byKey(const Key('item.back')));
    // Just inside the square's left edge, outside the 44 pt circle.
    await tester.tapAt(back.centerLeft + const Offset(1, 0));
    await pumpFor(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(app.location, AtlasRoutes.wardrobe);
  });

  testWidgets('opened on its own (no page below), back goes to the wardrobe', (tester) async {
    final app = App(tester);
    await app.start();
    app.router.go(AtlasRoutes.wardrobeItem('a'));
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('item.back')));
    await pumpFor(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(app.location, AtlasRoutes.wardrobe);
  });
}

Future<void> pumpFor(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
