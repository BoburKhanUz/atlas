import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home/home_harness.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import 'outfit_fixtures.dart';

/// The Outfits tab (the owner's three mockups), measured with the app's real
/// font on a regular and a small phone, at the normal and a large text size.
void main() {
  setUpAll(loadAppFonts);

  Map<String, Object?> fourPiece(String id, num score) =>
      candidateJson(id, itemIds: const ['a', 'top1', 'bottom1', 'shoes1'], score: score, explanation: 'Bugun salqin.');

  void serve(SessionHarness h, {bool savedEmpty = false, String condition = 'clear'}) {
    h.backend.handlers[P.generate] = (r) => JsonReply(
      200,
      generateJson(weatherUsed: weatherUsedJson(temperature: 8), outfits: [fourPiece('t1', 86), fourPiece('t2', 82)]),
    );
    h.backend.handlers[P.outfits] = (r) => JsonReply(
      200,
      listJson(
        savedEmpty
            ? const []
            : [
                summaryJson(
                  'o1',
                  occasion: 'casual',
                  createdAt: DateTime.utc(2026, 11, 25, 10),
                  items: const [('a', 'top'), ('top1', 'top'), ('bottom1', 'bottom'), ('shoes1', 'shoes')],
                  weatherSnapshot: {'temperature': 12, 'condition': condition},
                ),
              ],
      ),
    );
    for (final id in ['a', 'top1', 'bottom1', 'shoes1']) {
      h.backend.handlers['/api/v1/media/users/u1/${id}_thumb.webp'] = (r) =>
          BytesReply(200, fixtureBytes('plain_landscape.jpg'));
    }
  }

  Future<void> sized(WidgetTester tester, double w, double h, double top, double bottom, double scale) async {
    tester.view.physicalSize = Size(w * 3, h * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Finder page() => find
      .ancestor(of: find.byKey(const Key('outfits.tabs'), skipOffstage: false), matching: find.byType(Scrollable))
      .first;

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
    testWidgets('$w×$h at text $scale: suggestions and the saved list lay out whole, taps ≥ 48 pt', (tester) async {
      await sized(tester, w, h, top, bottom, scale);
      final (_, c) = await pumpHome(tester, deviceLocation: true, before: serve);
      c.read(routerProvider).go(AtlasRoutes.outfits);
      await settle(tester);

      // The three tabs: each at least 48 pt tall, the labels on one line.
      for (final t in OutfitsTab.values) {
        final tab = find.byKey(Key('outfits.tab.${t.name}'));
        expect(tester.getSize(tab).height, greaterThanOrEqualTo(48), reason: t.name);
        final label = tester.renderObject<RenderParagraph>(find.descendant(of: tab, matching: find.byType(RichText)));
        expect(label.didExceedMaxLines, isFalse, reason: t.name);
        expect(label.size.width, lessThanOrEqualTo(tester.getSize(tab).width), reason: t.name);
      }
      // All three in one size, the longest deciding (none shrinks alone).
      final sizes = {
        for (final t in OutfitsTab.values)
          tester
              .widget<Text>(find.descendant(of: find.byKey(Key('outfits.tab.${t.name}')), matching: find.byType(Text)))
              .style
              ?.fontSize,
      };
      expect(sizes, hasLength(1));
      // The weather in one compact card.
      expect(find.byKey(const Key('weather.strip')), findsOneWidget);
      expect(find.text('+8°'), findsOneWidget);

      await tap(tester, find.byKey(const Key('outfits.generate')));
      await tester.scrollUntilVisible(find.byKey(const Key('candidate.t1.save')), 200, scrollable: page());
      await settle(tester);
      expect(tester.takeException(), isNull);
      final like = tester.getRect(find.byKey(const Key('candidate.t1.like')));
      final save = tester.getRect(find.byKey(const Key('candidate.t1.save')));
      for (final r in [like, save]) {
        expect(r.height, greaterThanOrEqualTo(48));
      }
      // On a regular phone at the normal size the mockup's single row of
      // three; otherwise saving gets its own row, never a cut label.
      final oneRow = w >= 390 && scale == 1.0;
      expect(save.top == like.top, oneRow);
      expectWhole(tester, find.byKey(const Key('candidate.t1')), 'the first suggestion');
      for (final label in ['Yoqdi', 'Yoqmadi', 'Saqlash']) {
        expect(tester.renderObject<RenderParagraph>(find.text(label).first).didExceedMaxLines, isFalse, reason: label);
      }

      // The saved list.
      await tester.drag(page(), const Offset(0, 8000));
      await settle(tester);
      await tap(tester, find.byKey(const Key('outfits.tab.saved')));
      final row = find.byKey(const Key('outfit.list.o1'));
      expect(row, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.descendant(of: row, matching: find.text('Kundalik obraz')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('25-noyabr')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('+12° · Ochiq')), findsOneWidget);
      expectWhole(tester, row, 'the saved outfit');
    });
  }

  // A save whose answer was lost: the amber notice inside the suggestion
  // card, its three pills full width with every word whole ("Saqlanganlar"
  // beside its icon on a small phone at large text).
  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: the unknown save notice lays out whole inside its card', (tester) async {
      await sized(tester, w, h, top, bottom, scale);
      final (_, c) = await pumpHome(
        tester,
        deviceLocation: true,
        before: (h) {
          serve(h);
          final list = h.backend.handlers[P.outfits]!;
          h.backend.handlers[P.outfits] = (r) =>
              r.method == 'POST' ? TransportFailure(DioExceptionType.connectionError) : list(r);
        },
      );
      c.read(routerProvider).go(AtlasRoutes.outfits);
      await settle(tester);
      await reveal(tester, find.byKey(const Key('candidate.t1.save')));
      await tap(tester, find.byKey(const Key('candidate.t1.save')));
      final notice = find.byKey(const Key('candidate.t1.unknown'));
      await reveal(tester, notice);
      expect(tester.takeException(), isNull);
      expectWhole(tester, notice, 'the unknown save notice');
      for (final e in find.descendant(of: notice, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}": cut');
      }
      final box = tester.getRect(notice);
      for (final k in ['recheck', 'openSaved', 'saveAgain']) {
        final pill = tester.getRect(find.byKey(Key('candidate.t1.$k')));
        expect(box.left <= pill.left && pill.right <= box.right, isTrue, reason: '$k inside the notice');
        expect(pill.height, greaterThanOrEqualTo(48), reason: k);
      }
    });
  }

  // The stylist's choice with its own text: "Shikoyat qilish" beside
  // "Nega aynan shu?", or under it when the row is too narrow.
  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the stylist\'s choice card with "Shikoyat qilish" lays out whole', (
      tester,
    ) async {
      await sized(tester, 320, 568, 20, 0, scale);
      final (_, c) = await pumpHome(
        tester,
        deviceLocation: true,
        before: (h) {
          serve(h);
          h.backend.handlers[P.generate] = (r) => JsonReply(
            200,
            generateJson(
              weatherUsed: weatherUsedJson(temperature: 8),
              outfits: [fourPiece('t1', 86), fourPiece('t2', 82)],
              pickId: 'p1',
            ),
          );
          h.backend.handlers[P.pick('p1')] = (_) => JsonReply(
            200,
            pickJson('done', tempId: 't2', explanation: 'Ikkinchi obraz kechki uchrashuvga mosroq va issiqroq.'),
          );
        },
      );
      c.read(routerProvider).go(AtlasRoutes.outfits);
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      final report = find.byKey(const Key('candidate.t2.report'));
      await reveal(tester, report);
      await tester.ensureVisible(report);
      await settle(tester);
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byKey(const Key('candidate.t2')));
      final box = tester.getRect(report);
      expect(box.height, greaterThanOrEqualTo(48));
      expect(box.width, greaterThanOrEqualTo(48));
      expect(box.left, greaterThanOrEqualTo(card.left), reason: 'inside its card');
      expect(box.right, lessThanOrEqualTo(card.right + 0.5), reason: 'inside its card');
      final why = tester.getRect(find.byKey(const Key('candidate.t2.why')));
      expect(why.overlaps(box), isFalse, reason: 'beside or under "Nega aynan shu?", never over it');
      expectWhole(tester, find.byKey(const Key('candidate.t2')), 'the chosen suggestion');
      expect(find.byKey(const Key('candidate.t1.report')), findsNothing);
    });
  }

  testWidgets('tabs are read as tabs with their state and switch by a screen reader tap', (tester) async {
    final semantics = tester.ensureSemantics();
    final (_, c) = await pumpHome(tester, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    expect(
      tester.getSemantics(find.byKey(const Key('outfits.tab.suggest'))),
      isSemantics(label: 'Tavsiya', isButton: true, isSelected: true, hasTapAction: true),
    );
    tester.semantics.performAction(find.semantics.byLabel('Saqlangan'), SemanticsAction.tap);
    await settle(tester);
    expect(c.read(outfitsTabProvider), OutfitsTab.saved);
    expect(
      tester.getSemantics(find.byKey(const Key('outfits.tab.saved'))),
      isSemantics(label: 'Saqlangan', isButton: true, isSelected: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('known weather: the compact card opens the full one (city, location) in a sheet', (tester) async {
    final (_, c) = await pumpHome(tester, deviceLocation: true, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    expect(find.byKey(const Key('weather.strip.icon.cloudy')), findsOneWidget);
    expect(find.text('Joylashuvingiz · Bulutli'), findsOneWidget);
    expect(find.byKey(const Key('weather.card')), findsNothing);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byKey(const Key('weather.strip'))),
      isSemantics(hint: 'Shahar yoki joylashuvni o‘zgartirish', hasTapAction: true),
    );
    semantics.dispose();
    await tap(tester, find.byKey(const Key('weather.strip')));
    expect(find.byKey(const Key('weather.card')), findsOneWidget);
    // The owner's 3D icon, as on the strip (M5.21.1).
    final condition = find.descendant(
      of: find.byKey(const Key('weather.card')),
      matching: find.byKey(const Key('weather.card.icon.cloudy')),
    );
    expect(tester.getSize(condition), const Size(64, 64));
    // The sheet is as tall as the card, not the whole screen.
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(tester.view.physicalSize.height / 3 * 0.6));
    expect(find.byKey(const Key('weather.city')), findsOneWidget);
  });

  testWidgets('unknown weather: the full card, so the location can be allowed or a city picked', (tester) async {
    final (_, c) = await pumpHome(tester, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    expect(find.byKey(const Key('weather.strip')), findsNothing);
    expect(find.byKey(const Key('weather.card')), findsOneWidget);
    expect(find.byKey(const Key('weather.locate')), findsOneWidget);
  });

  testWidgets('a cold day: "Ob-havoga mos" carries a snowflake; tiles read as name and role', (tester) async {
    final semantics = tester.ensureSemantics();
    final (_, c) = await pumpHome(tester, deviceLocation: true, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    await tap(tester, find.byKey(const Key('outfits.generate')));
    final card = find.byKey(const Key('candidate.t1'));
    await tester.scrollUntilVisible(card, 200, scrollable: page());
    final weatherReason = find.ancestor(of: find.text('Ob-havoga mos').first, matching: find.byType(Row)).first;
    expect(find.descendant(of: weatherReason, matching: _glyph(LucideGlyph.snowflake)), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r', poyabzal$')), findsWidgets);
    // The card is read from its number and score down.
    expect(find.semantics.byLabel(RegExp(r'^1-variant, moslik 86 foiz\n')), findsOne);
    semantics.dispose();
  });

  testWidgets('nothing saved: the bookmark illustration; nothing made: the outfit one', (tester) async {
    final (_, c) = await pumpHome(tester, before: (h) => serve(h, savedEmpty: true));
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    await tap(tester, find.byKey(const Key('outfits.tab.saved')));
    final empty = find.byKey(const Key('outfits.saved.empty'));
    expect(empty, findsOneWidget);
    expect(find.descendant(of: empty, matching: find.text('Saqlangan obrazlar yo‘q')), findsOneWidget);
    final image = tester.widget<Image>(find.descendant(of: empty, matching: find.byType(Image)));
    expect((image.image as AssetImage).assetName, 'assets/illustrations/empty_saved.webp');
    await tap(tester, find.byKey(const Key('outfits.tab.recent')));
    final recent = find.byKey(const Key('outfits.recent.empty'));
    expect(find.descendant(of: recent, matching: find.text('Hali obraz yo‘q')), findsOneWidget);
    final outfit = tester.widget<Image>(find.descendant(of: recent, matching: find.byType(Image)));
    expect((outfit.image as AssetImage).assetName, 'assets/illustrations/intro_outfit.webp');
    // The picture's weather pill carries its words, as on the intro slide.
    expect(find.descendant(of: recent, matching: find.text('+18°')), findsOneWidget);
  });

  for (final (w, scale) in [(360.0, 1.3), (375.0, 1.6), (393.0, 1.3), (412.0, 1.6)]) {
    testWidgets('$w pt at text $scale: a long weather word ("Momaqaldiroq") is never split', (tester) async {
      await sized(tester, w, 800, 20, 0, scale);
      final (_, c) = await pumpHome(tester, before: (h) => serve(h, condition: 'thunderstorm'));
      c.read(routerProvider).go(AtlasRoutes.outfits);
      await settle(tester);
      await tap(tester, find.byKey(const Key('outfits.tab.saved')));
      final row = find.byKey(const Key('outfit.list.o1'));
      expect(find.descendant(of: row, matching: find.text('+12° · Momaqaldiroq')), findsOneWidget);
      expectWhole(tester, row, 'the saved outfit');
    });
  }

  testWidgets('a row\'s weather tag is read in degrees, not as "+12°"', (tester) async {
    final semantics = tester.ensureSemantics();
    final (_, c) = await pumpHome(tester, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    await tap(tester, find.byKey(const Key('outfits.tab.saved')));
    // The row is one node: its clothes, title, day and weather tag together.
    final label = tester.getSemantics(find.byKey(const Key('outfit.list.o1'))).label;
    expect(label, contains(RegExp(r'(minus )?\d+ daraja')));
    expect(label, isNot(contains('°')));
    semantics.dispose();
  });

  testWidgets('So‘nggi marks the saved outfits; Saqlangan, where all are, does not', (tester) async {
    final semantics = tester.ensureSemantics();
    final (_, c) = await pumpHome(tester, before: serve);
    c.read(routerProvider).go(AtlasRoutes.outfits);
    await settle(tester);
    final row = find.byKey(const Key('outfit.list.o1'));
    await tap(tester, find.byKey(const Key('outfits.tab.recent')));
    expect(find.descendant(of: row, matching: _glyph(LucideGlyph.bookmarkFilled)), findsOneWidget);
    // The row itself is read with "Saqlangan" (not only the tab's label).
    expect(tester.getSemantics(row).label, contains('Saqlangan'));
    await tap(tester, find.byKey(const Key('outfits.tab.saved')));
    expect(find.descendant(of: row, matching: _glyph(LucideGlyph.bookmarkFilled)), findsNothing);
    expect(tester.getSemantics(row).label, isNot(contains('Saqlangan')));
    semantics.dispose();
  });
}

Finder _glyph(LucideGlyph g) => find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == g);
