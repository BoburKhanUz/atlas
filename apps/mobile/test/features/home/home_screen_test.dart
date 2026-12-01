import 'dart:convert';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_images.dart';
import 'package:atlas_mobile/features/stylist/presentation/chat_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show Key, Size;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../outfits/outfit_fixtures.dart';
import 'home_harness.dart';

void main() {
  testWidgets(
    'today\'s outfit: with clothes, Home asks for suggestions once, without a location prompt, and shows the first one',
    (tester) async {
      final (h, c) = await pumpHome(tester);
      expect(h.backend.calls(homeGenerate), 1);
      expect(h.locator.requests, 0, reason: 'an automatic request never shows the permission prompt');
      final today = find.byKey(const Key('home.today'));
      expect(find.descendant(of: today, matching: find.text('Bugun nima kiyamiz?')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.byType(GeneratedItemImage)), findsNWidgets(3));
      expect(find.descendant(of: today, matching: find.text('Obrazni ko‘rish')), findsOneWidget);

      // Back on Home later: the same suggestion, no new request.
      c.read(routerProvider).go(AtlasRoutes.wardrobe);
      await settle(tester);
      c.read(routerProvider).go(AtlasRoutes.home);
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 1);

      await tap(tester, find.byKey(const Key('home.outfits')));
      expect(path(c), AtlasRoutes.outfits);
    },
  );

  testWidgets('an empty wardrobe: no request, and the card leads to adding clothes', (tester) async {
    final (h, c) = await pumpHome(tester, items: 0);
    expect(h.backend.calls(homeGenerate), 0);
    final today = find.byKey(const Key('home.today'));
    expect(find.descendant(of: today, matching: find.text('Kiyim qo‘shish')), findsOneWidget);
    await tap(tester, find.byKey(const Key('home.outfits')));
    expect(find.byType(AddItemScreen), findsOneWidget);
  });

  testWidgets('no suggestion could be made: the card still leads to the outfits screen', (tester) async {
    final (_, c) = await pumpHome(tester, generate: JsonReply(200, generateJson(outfits: const [])));
    final today = find.byKey(const Key('home.today'));
    expect(find.descendant(of: today, matching: find.byType(GeneratedItemImage)), findsNothing);
    await tap(tester, find.byKey(const Key('home.outfits')));
    expect(path(c), AtlasRoutes.outfits);
  });

  testWidgets('weather known (a chosen city): the weather tile with its icon, temperature, place and a tip', (
    tester,
  ) async {
    final (_, _) = await pumpHome(tester, city: 'tashkent');
    final tile = find.byKey(const Key('home.weather'));
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('8°')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining('Toshkent')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.byKey(const Key('home.weather.icon.cloudy'))), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.byKey(const Key('home.weather.tip'))), findsOneWidget);
  });

  testWidgets('weather not known yet: the full weather card offers location or a city', (tester) async {
    final (_, _) = await pumpHome(tester);
    expect(find.byKey(const Key('home.weather')), findsNothing);
    expect(find.text('Ob-havoni ko‘rish'), findsOneWidget);
    expect(find.text('Shaharni tanlash'), findsOneWidget);
  });

  testWidgets('the wardrobe tile counts the clothes and opens the wardrobe', (tester) async {
    final (_, c) = await pumpHome(tester);
    final tile = find.byKey(const Key('home.wardrobe'));
    await reveal(tester, tile);
    expect(find.descendant(of: tile, matching: find.text('3')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('ta kiyim')), findsOneWidget);
    await tap(tester, tile);
    expect(path(c), AtlasRoutes.wardrobe);
  });

  testWidgets('an occasion opens the outfits for it', (tester) async {
    final (h, c) = await pumpHome(tester);
    await reveal(tester, find.byKey(const Key('home.occasion.work')));
    for (final o in ['work', 'date', 'wedding', 'travel', 'casual']) {
      expect(find.byKey(Key('home.occasion.$o')), findsOneWidget, reason: o);
    }
    // Every label is whole, the longest ("Uchrashuv") and at the 1.6 text cap too.
    for (final scale in [1.0, 1.6]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pump();
      for (final label in ['Ish', 'Uchrashuv', 'To‘y', 'Sayohat']) {
        final p = tester.renderObject<RenderParagraph>(find.text(label));
        expect(p.didExceedMaxLines, isFalse, reason: '$label at $scale');
      }
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pump();
    await tap(tester, find.byKey(const Key('home.occasion.work')));
    expect(path(c), AtlasRoutes.outfits);
    expect(h.backend.calls(homeGenerate), 2);
    expect((jsonDecode(h.backend.to(homeGenerate).last.bodyText) as Map)['occasion'], 'work');
  });

  testWidgets('the stylist card starts a new conversation', (tester) async {
    await pumpHome(tester);
    await tap(tester, find.byKey(const Key('home.stylist')));
    expect(find.byType(ChatScreen), findsOneWidget);
  });

  testWidgets('a small phone at the largest text size: no overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpHome(tester, city: 'tashkent');
    expect(tester.takeException(), isNull);
    await tester.drag(find.byKey(const Key('home.today')), const Offset(0, -2000));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
