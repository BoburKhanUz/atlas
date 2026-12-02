import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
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

  Future<App> open(WidgetTester tester) async {
    final app = App(tester);
    app.item = (id, r) => r.method == 'GET'
        ? JsonReply(200, {
            'item': itemJson(
              id,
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
      for (final key in ['item.back', 'item.edit', 'item.delete']) {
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
      for (final b in tester.widgetList<RoundIconButton>(find.byType(RoundIconButton))) b.label: (b.glyph, b.color),
    };
    expect(glyphs, {
      'Orqaga': (LucideGlyph.chevronLeft, AtlasColors.accent),
      'Tuzatish': (LucideGlyph.pencil, AtlasColors.accent),
      'O‘chirish': (LucideGlyph.trash, AtlasColors.error),
    });
    for (final label in ['Orqaga', 'Tuzatish', 'O‘chirish']) {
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
}

Future<void> pumpFor(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
