import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/wardrobe/data/analysis_review.dart';
import 'package:atlas_mobile/features/wardrobe/data/wardrobe_catalog.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/edit_item_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

/// Low confidence on fit and gender only.
const _twoLow = {'category': 0.92, 'color': 0.9, 'fit': 0.15, 'gender': 0.3};

/// Every choice of every attribute for item 'a' (a shirt), in the screen's
/// order: the mockup's (category, type, colours, season, material, fit,
/// formality, gender) with pattern, style and sleeve length after material.
Map<ItemAttribute, List<String>> get _choices => {
  ItemAttribute.category: WardrobeCatalog.categories,
  ItemAttribute.subcategory: WardrobeCatalog.subcategoriesOf('shirt'),
  ItemAttribute.colors: WardrobeCatalog.colors,
  ItemAttribute.season: WardrobeCatalog.seasons,
  ItemAttribute.material: WardrobeCatalog.materials,
  ItemAttribute.pattern: WardrobeCatalog.patterns,
  ItemAttribute.style: WardrobeCatalog.styles,
  ItemAttribute.sleeveLength: WardrobeCatalog.sleeveLengths,
  ItemAttribute.fit: WardrobeCatalog.fits,
  ItemAttribute.formality: WardrobeCatalog.formalities,
  ItemAttribute.gender: WardrobeCatalog.genders,
};

/// The app with item 'a' (fit and gender to check); PATCH answers with the
/// changes applied unless [patch] answers first.
App _app(
  WidgetTester tester, {
  FakeReply? Function(SentRequest)? patch,
  Map<String, Object?> confidences = _twoLow,
  Map<String, Object?> fields = const {},
}) {
  final app = App(tester);
  app.item = (id, r) {
    if (r.method == 'PATCH') {
      final early = patch?.call(r);
      if (early != null) return early;
      final changes = jsonDecode(r.bodyText) as Map<String, Object?>;
      return JsonReply(200, {
        'item': {...itemJson(id, confidences: confidences), ...changes},
      });
    }
    return r.method == 'GET'
        ? JsonReply(200, {
            'item': {...itemJson(id, confidences: confidences), ...fields},
          })
        : null;
  };
  return app;
}

Future<void> _openEditor(App app, {bool alone = false}) async {
  if (alone) {
    app.router.go(AtlasRoutes.wardrobeItemEdit('a'));
  } else {
    unawaited(app.router.push(AtlasRoutes.wardrobeItemEdit('a')));
  }
  await app.tester.pump(const Duration(seconds: 1)); // route transition done
  await app.settle();
}

/// The editor (the owner's mockup `design/m5-edit-item.png`) with the app's
/// real font, on a common phone and a small one, at text 1.0 and the cap of
/// 1.6: every section and every choice whole, each choice a 48 pt target,
/// "Saqlash" always on screen above the home indicator.
void main() {
  setUpAll(loadAppFonts);

  /// No text in the editor is split inside a word or cut by a line limit.
  void expectWhole(WidgetTester tester, String step) {
    final screen = find.byType(EditItemScreen);
    for (final e in find.descendant(of: screen, matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      final text = p.text.toPlainText();
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" in $step: cut');
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"$text" in $step: no word split',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    group('$w×$h at text $scale', () {
      Future<App> open(WidgetTester tester, {FakeReply? Function(SentRequest)? patch}) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = _app(tester, patch: patch);
        await app.start();
        await _openEditor(app);
        return app;
      }

      /// "Saqlash" on screen without scrolling, 48 pt, above the home indicator.
      void expectSave(WidgetTester tester) {
        final save = tester.getRect(find.byKey(const Key('edit.save')));
        expect(save.height, greaterThanOrEqualTo(48 - 0.01));
        expect(save.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: 'above the home indicator');
        expect(save.top, greaterThanOrEqualTo(top));
        expect(save.left, greaterThanOrEqualTo(0));
        expect(save.right, lessThanOrEqualTo(w));
      }

      testWidgets('the header, the item with its notice, every section and choice whole; Save on screen', (
        tester,
      ) async {
        await open(tester);
        expect(tester.takeException(), isNull);
        final back = tester.getRect(find.byKey(const Key('edit.back')));
        expect(back.width, moreOrLessEquals(48, epsilon: 0.01));
        expect(back.height, moreOrLessEquals(48, epsilon: 0.01));
        expect(back.top, greaterThanOrEqualTo(top));
        final title = tester.getRect(find.text('Xususiyatlarni tuzatish'));
        expect(title.center.dx, moreOrLessEquals(w / 2, epsilon: 1));
        expect(find.byKey(const Key('edit.item')), findsOneWidget);
        expect(find.text('2 ta xususiyatni tekshiring'), findsOneWidget);
        expectWhole(tester, 'editor');
        expectSave(tester);
        for (final MapEntry(key: a, value: values) in _choices.entries) {
          expect(find.byKey(Key('edit.section.${a.field}')), findsOneWidget, reason: a.field);
          for (final v in values) {
            final pill = find.byKey(Key('edit.${a.field}.$v'));
            expect(pill, findsOneWidget, reason: '${a.field}.$v');
            await tester.ensureVisible(pill);
            await tester.pump();
            final r = tester.getRect(pill);
            expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: '${a.field}.$v: a 48 pt target');
            expect(r.width, greaterThanOrEqualTo(48 - 0.01), reason: '${a.field}.$v: a 48 pt target');
            expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: '${a.field}.$v: inside');
            expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: '${a.field}.$v: inside');
          }
        }
        expectSave(tester);
        // Changed: "o‘zgartirildi" beside the title, still whole.
        await tester.ensureVisible(find.byKey(const Key('edit.gender.female')));
        await tester.tap(find.byKey(const Key('edit.gender.female')));
        await tester.pump();
        expect(
          find.descendant(of: find.byKey(const Key('edit.section.gender')), matching: find.text('o‘zgartirildi')),
          findsOneWidget,
        );
        expectWhole(tester, 'changed');
      });

      testWidgets('a failed save: the reason and "Qayta urinish" whole, on screen', (tester) async {
        final app = await open(tester, patch: (_) => JsonReply(503, errorBody('INTERNAL_ERROR')));
        await tester.ensureVisible(find.byKey(const Key('edit.fit.slim')));
        await app.tap(find.byKey(const Key('edit.fit.slim')));
        await app.tap(find.byKey(const Key('edit.save')));
        expect(find.byKey(const Key('edit.failure')), findsOneWidget);
        expect(find.text('Qayta urinish'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'failed');
        expectSave(tester);
        expect(tester.getRect(find.byKey(const Key('edit.failure'))).top, greaterThanOrEqualTo(top));
      });
    });
  }

  testWidgets('a changed attribute says "o‘zgartirildi" instead of "Past ishonch"; the notice counts one fewer', (
    tester,
  ) async {
    final app = _app(tester);
    await app.start();
    await _openEditor(app);
    Finder inSection(String field, String text) =>
        find.descendant(of: find.byKey(Key('edit.section.$field')), matching: find.text(text));
    expect(inSection('fit', 'Past ishonch'), findsOneWidget);
    expect(inSection('gender', 'Past ishonch'), findsOneWidget);
    expect(inSection('category', 'Past ishonch'), findsNothing, reason: 'only what needs checking is tagged');
    expect(find.text('o‘zgartirildi'), findsNothing);
    await app.reveal(find.byKey(const Key('edit.fit.slim')), screen: EditItemScreen);
    expect(inSection('fit', 'o‘zgartirildi'), findsOneWidget);
    expect(inSection('fit', 'Past ishonch'), findsNothing);
    expect(find.text('1 ta xususiyatni tekshiring'), findsOneWidget);
    // A choice taken back is no change.
    await app.reveal(find.byKey(const Key('edit.fit.regular')), screen: EditItemScreen);
    expect(inSection('fit', 'o‘zgartirildi'), findsNothing);
    expect(find.text('2 ta xususiyatni tekshiring'), findsOneWidget);
    // Changing a confident attribute is marked too and leaves the count.
    await app.reveal(find.byKey(const Key('edit.material.linen')), screen: EditItemScreen);
    expect(inSection('material', 'o‘zgartirildi'), findsOneWidget);
    expect(find.text('2 ta xususiyatni tekshiring'), findsOneWidget);
  });

  testWidgets('the sections in the mockup\'s order, pattern, style and sleeve after material', (tester) async {
    final app = _app(tester);
    await app.start();
    await _openEditor(app);
    final tops = [
      for (final a in _choices.keys)
        tester.getTopLeft(find.byKey(Key('edit.section.${a.field}'), skipOffstage: false)).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: '${_choices.keys.elementAt(i).field} after the one before');
    }
  });

  testWidgets('"Saqlash" carries the check icon, as on Profile edit; a failed save "Qayta urinish" the refresh', (
    tester,
  ) async {
    final app = _app(tester, patch: (_) => JsonReply(503, errorBody('INTERNAL_ERROR')));
    await app.start();
    await _openEditor(app);
    var save = tester.widget<LooklyPillButton>(find.byKey(const Key('edit.save')));
    expect((save.label, save.glyph), ('Saqlash', LucideGlyph.check));
    await tester.ensureVisible(find.byKey(const Key('edit.fit.slim')));
    await app.tap(find.byKey(const Key('edit.fit.slim')));
    await app.tap(find.byKey(const Key('edit.save')));
    expect(find.byKey(const Key('edit.failure')), findsOneWidget);
    save = tester.widget<LooklyPillButton>(find.byKey(const Key('edit.save')));
    expect((save.label, save.glyph), ('Qayta urinish', LucideGlyph.refresh));
  });

  testWidgets('nothing to check: no notice and no "Past ishonch"', (tester) async {
    final app = _app(tester, confidences: const {'category': 0.92});
    await app.start();
    await _openEditor(app);
    expect(find.byKey(const Key('edit.item')), findsOneWidget);
    expect(find.textContaining('ta xususiyatni tekshiring'), findsNothing);
    expect(find.text('Past ishonch', skipOffstage: false), findsNothing);
  });

  testWidgets('the longest name, on the small phone with large text, is whole', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = _app(tester, fields: const {'category': 'outerwear', 'subcategory': 'windbreaker'});
    await app.start();
    await _openEditor(app);
    expect(tester.widget<Text>(find.byKey(const Key('edit.name'))).data, 'Shamoldan himoya kurtka');
    expect(tester.takeException(), isNull);
    expectWhole(tester, 'the longest name');
  });

  testWidgets('while saving: back, system back and the choices wait; then the editor closes', (tester) async {
    final app = _app(tester);
    await app.start();
    await _openEditor(app);
    await app.reveal(find.byKey(const Key('edit.fit.slim')), screen: EditItemScreen);
    final gate = Gate();
    app.h.backend.gates['${P.wardrobe}/a'] = gate;
    await app.tap(find.byKey(const Key('edit.save')));
    await app.tap(find.byKey(const Key('edit.back')));
    expect(find.byType(EditItemScreen), findsOneWidget, reason: 'the back button waits');
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.byType(EditItemScreen), findsOneWidget, reason: 'system back waits');
    await tester.ensureVisible(find.byKey(const Key('edit.fit.relaxed')));
    await app.tap(find.byKey(const Key('edit.fit.relaxed')));
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('edit.fit.relaxed'))).selected, isFalse);
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('edit.fit.slim'))).selected, isTrue);
    gate.open();
    await app.settle(); // the save done
    await tester.pump(const Duration(seconds: 1)); // the way back done
    await app.settle();
    expect(find.byType(EditItemScreen), findsNothing);
    final patches = app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'PATCH').toList();
    expect(patches, hasLength(1));
    expect(jsonDecode(patches.single.bodyText), {'fit': 'slim'});
  });

  testWidgets('screen readers: each choice one button with its state; the title a heading; Save a button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = _app(tester);
    await app.start();
    await _openEditor(app);
    expect(
      tester.getSemantics(find.byKey(const Key('edit.fit.regular'))),
      isSemantics(
        label: 'O‘rtacha',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.byKey(const Key('edit.fit.slim'))),
      isSemantics(
        label: 'Tor',
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('Xususiyatlarni tuzatish')),
      isSemantics(label: 'Xususiyatlarni tuzatish', isHeader: true),
    );
    expect(find.bySemanticsLabel('Orqaga'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('edit.save'))),
      isSemantics(label: 'Saqlash', isButton: true, hasTapAction: true, hasEnabledState: true, isEnabled: true),
    );
    semantics.dispose();
  });

  testWidgets('colours: at most five; the sixth is shown but cannot be chosen, also for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final app = _app(tester);
    await app.start();
    await _openEditor(app);
    for (final c in ['black', 'red', 'green']) {
      await app.reveal(find.byKey(Key('edit.colors.$c')), screen: EditItemScreen);
    }
    final blue = find.byKey(const Key('edit.colors.blue'));
    expect(tester.widget<LooklyChoicePill>(blue).onTap, isNull);
    expect(
      tester.getSemantics(blue),
      isSemantics(
        label: 'Ko‘k',
        isButton: true,
        hasSelectedState: true,
        hasEnabledState: true,
        isEnabled: false,
        isFocusable: false,
      ),
    );
    semantics.dispose();
  });

  testWidgets('opened on its own (a link): back and a saved change both lead to the item', (tester) async {
    final app = _app(tester);
    await app.start();
    await _openEditor(app, alone: true);
    expect(app.router.canPop(), isFalse, reason: 'nothing below the editor');
    await app.tap(find.byKey(const Key('edit.back')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.location, '/wardrobe/item/a');

    await _openEditor(app, alone: true);
    await app.reveal(find.byKey(const Key('edit.fit.slim')), screen: EditItemScreen);
    await app.tap(find.byKey(const Key('edit.save')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.location, '/wardrobe/item/a');
    expect(app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'PATCH'), hasLength(1));

    // Android's system back does the same, instead of closing the app.
    await _openEditor(app, alone: true);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.location, '/wardrobe/item/a');
  });

  testWidgets('opened on its own, an item deleted elsewhere: the wardrobe with a notice', (tester) async {
    final app = App(tester);
    app.item = (id, r) => r.method == 'GET' ? JsonReply(404, errorBody('NOT_FOUND')) : null;
    await app.start();
    await _openEditor(app, alone: true);
    await tester.pump(const Duration(seconds: 1)); // the way to the wardrobe done
    await app.settle();
    expect(app.location, '/wardrobe');
    expect(find.text('Kiyim topilmadi — u o‘chirilgan.'), findsOneWidget);
  });
}
