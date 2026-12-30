import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/outfits/presentation/calendar_view.dart' show DaySheet;
import 'package:atlas_mobile/features/outfits/presentation/outfit_detail_screen.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_images.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:atlas_mobile/features/stylist/presentation/stylist_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:flutter/widgets.dart' show Key, Scrollable, Size;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';

import '../../features/outfits/outfit_fixtures.dart';
import '../../features/wardrobe/wardrobe_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'home_harness.dart';

void main() {
  testWidgets(
    'today\'s outfit: with clothes, Home asks for suggestions once, without a location prompt, and shows the first one',
    (tester) async {
      final (h, c) = await pumpHome(tester);
      expect(h.backend.calls(homeGenerate), 1);
      expect(h.locator.requests, 0, reason: 'an automatic request never shows the permission prompt');
      final today = find.byKey(const Key('home.today'));
      expect(find.descendant(of: today, matching: find.text('Bugun shuni kiying')), findsOneWidget);
      expect(find.descendant(of: today, matching: find.byType(GeneratedItemImage)), findsNWidgets(3));
      expect(find.descendant(of: today, matching: find.text('Bugun kiydim')), findsOneWidget);

      // Back on Home later: the same suggestion, no new request.
      c.read(routerProvider).go(AtlasRoutes.wardrobe);
      await settle(tester);
      c.read(routerProvider).go(AtlasRoutes.home);
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('home.today')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(h.backend.calls(homeGenerate), 1);

      // "Ko‘rish" stores the outfit and opens its page.
      h.backend.handlers[P.outfits] = (_) => JsonReply(201, saveResponseJson('o1'));
      h.backend.handlers['${P.outfits}/o1'] = (_) => JsonReply(200, detailJson('o1'));
      await tap(tester, find.byKey(const Key('home.outfits')));
      expect(h.backend.calls(P.outfits), 1);
      expect(find.byType(OutfitDetailScreen), findsOneWidget);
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

  testWidgets('weather known (a chosen city): the header button has its icon and temperature, no weather card', (
    tester,
  ) async {
    await pumpHome(tester, city: 'tashkent');
    final button = find.byKey(const Key('weather.button'));
    expect(find.descendant(of: button, matching: find.text('8°')), findsOneWidget);
    expect(find.descendant(of: button, matching: find.byKey(const Key('weather.button.icon.cloudy'))), findsOneWidget);
    expect(find.byKey(const Key('weather.card')), findsNothing);
  });

  testWidgets('weather not known yet: the full weather card offers location or a city', (tester) async {
    final (_, _) = await pumpHome(tester);
    expect(find.byKey(const Key('weather.temp')), findsNothing);
    expect(find.text('Ob-havoni ko‘rish'), findsOneWidget);
    expect(find.text('Shaharni tanlash'), findsOneWidget);
  });

  testWidgets('the stylist card opens the stylist; a day of the week opens the calendar', (tester) async {
    final (_, c) = await pumpHome(
      tester,
      before: (h) => h.backend.handlers[P.calendar] = (_) => JsonReply(200, calendarJson(const [])),
    );
    await tap(tester, find.byKey(const Key('home.stylist')));
    expect(path(c), AtlasRoutes.stylist);
    expect(find.byType(StylistScreen), findsOneWidget);
    c.read(routerProvider).go(AtlasRoutes.home);
    await settle(tester);
    for (var day = 1; day <= 7; day++) {
      expect(find.byKey(Key('home.week.$day')), findsOneWidget);
    }
    await tap(tester, find.byKey(const Key('home.week.3')));
    expect(path(c), AtlasRoutes.outfits);
    expect(c.read(outfitsTabProvider), OutfitsTab.calendar);
    expect(tester.widget<DaySheet>(find.byType(DaySheet)).date.weekday, 3, reason: 'that day, a Wednesday');
  });

  group('today\'s outfit and the user\'s own requests', () {
    /// The user's own request on Outfits.
    void forOccasion(ProviderContainer c, String occasion) {
      final g = c.read(generateControllerProvider.notifier)..chooseOccasion(occasion);
      unawaited(g.generate());
    }

    Map<String, Object?> forWork() => generateJson(
      occasion: 'work',
      outfits: [
        candidateJson('w1', itemIds: const ['top9', 'bottom9', 'shoes9']),
      ],
    );

    testWidgets(
      'an occasion tapped while today\'s outfit is still being made is sent, and its answer is the one shown',
      (tester) async {
        final gate = Gate();
        final (h, c) = await pumpHome(
          tester,
          before: (h) {
            var call = 0;
            h.backend.handlers[homeGenerate] = (_) async {
              if (++call == 1) {
                await gate.future; // today's outfit, held
                return JsonReply(200, generateJson());
              }
              return JsonReply(200, forWork());
            };
          },
        );
        expect(h.backend.calls(homeGenerate), 1);
        forOccasion(c, 'work');
        await settle(tester);
        expect(h.backend.calls(homeGenerate), 2, reason: 'the tap is not swallowed by the automatic request');
        final bodies = [for (final r in h.backend.to(homeGenerate)) jsonDecode(r.bodyText) as Map];
        expect(bodies.last['occasion'], 'work');
        // Home's own request asks the stylist for no choice and costs nothing
        // (owner decision 2026-12-19); the user's tap is an ordinary request.
        expect(bodies.first['automatic'], isTrue);
        expect(bodies.last.containsKey('automatic'), isFalse);
        gate.open(); // the automatic answer arrives last
        await settle(tester);
        final s = c.read(generateControllerProvider);
        expect(s.occasion, 'work');
        expect(s.result?.outfits.single.tempId, 'w1', reason: 'the automatic answer does not replace the user\'s');
      },
    );

    testWidgets('Home keeps showing today\'s outfit after outfits for an occasion', (tester) async {
      final (h, c) = await pumpHome(
        tester,
        before: (h) => h.backend.script(homeGenerate, [JsonReply(200, generateJson()), JsonReply(200, forWork())]),
      );
      forOccasion(c, 'work');
      await settle(tester);
      expect(c.read(generateControllerProvider).result?.outfits.single.tempId, 'w1');
      c.read(routerProvider).go(AtlasRoutes.home);
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('home.today')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      final images = tester.widgetList<GeneratedItemImage>(
        find.descendant(of: find.byKey(const Key('home.today')), matching: find.byType(GeneratedItemImage)),
      );
      expect([for (final i in images) i.itemId], ['top1', 'bottom1', 'shoes1']);
    });

    // Home's own request never has a choice (the server asks the stylist
    // only for a user's request); a user's request for an
    // ordinary day ("Boshqasi") becomes today's outfit, and its choice is shown.
    testWidgets('today\'s outfit switches to the stylist\'s choice of a user\'s request when it arrives', (
      tester,
    ) async {
      final (h, c) = await pumpHome(
        tester,
        before: (h) {
          h.backend.script(homeGenerate, [JsonReply(200, generateJson()), JsonReply(200, generateJson(pickId: 'p1'))]);
          h.backend.script(P.pick('p1'), [
            JsonReply(200, pickJson('pending')),
            JsonReply(200, pickJson('done', tempId: 't2', explanation: 'Ikkinchisi mosroq.')),
          ]);
        },
      );
      List<String> shown() => [
        for (final i in tester.widgetList<GeneratedItemImage>(
          find.descendant(of: find.byKey(const Key('home.today')), matching: find.byType(GeneratedItemImage)),
        ))
          i.itemId,
      ];
      expect(shown(), ['top1', 'bottom1', 'shoes1'], reason: 'Home\'s own answer: the first outfit');
      expect(h.backend.calls(P.pick('p1')), 0);
      unawaited(c.read(generateControllerProvider.notifier).generate());
      await settle(tester);
      expect((jsonDecode(h.backend.to(homeGenerate).last.bodyText) as Map).containsKey('automatic'), isFalse);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(h.backend.calls(P.pick('p1')), 2);
      expect(shown(), ['top2', 'bottom1', 'shoes1'], reason: 'the chosen (second) outfit, not the first');
      expect(c.read(generateControllerProvider).today!.outfits.first.tempId, 't1', reason: 'no reordering');
    });

    // Home never shows the stylist's own words: nothing the AI wrote is there
    // to report (docs/plan/R4.md).
    testWidgets('Home never offers "Shikoyat qilish", before or after the stylist\'s choice', (tester) async {
      final (h, c) = await pumpHome(
        tester,
        before: (h) {
          h.backend.script(homeGenerate, [JsonReply(200, generateJson()), JsonReply(200, generateJson(pickId: 'p1'))]);
          h.backend.script(P.pick('p1'), [
            JsonReply(200, pickJson('done', tempId: 't2', explanation: 'Ikkinchisi mosroq.')),
          ]);
        },
      );
      expect(find.byKey(const Key('home.today')), findsOneWidget);
      expect(find.text('Shikoyat qilish', skipOffstage: false), findsNothing, reason: 'Home\'s own outfit');
      unawaited(c.read(generateControllerProvider.notifier).generate());
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(h.backend.calls(P.pick('p1')), 1);
      expect(c.read(generateControllerProvider).today!.chosenTempId, 't2', reason: 'the choice is on Home');
      expect(find.text('Shikoyat qilish', skipOffstage: false), findsNothing, reason: 'with the stylist\'s choice');
      expect(find.text('Ikkinchisi mosroq.', skipOffstage: false), findsNothing);
      expect(find.text('3 ta kiyim. Ob-havo va kunga mos.'), findsOneWidget);
    });

    testWidgets('an occasion chosen earlier is not sent with today\'s outfit', (tester) async {
      final (h, c) = await pumpHome(tester, items: 0);
      c.read(generateControllerProvider.notifier).chooseOccasion('wedding');
      h.backend.script(P.wardrobe, [JsonReply(200, homeItems(3))]);
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 1);
      final body = jsonDecode(h.backend.to(homeGenerate).single.bodyText) as Map;
      expect(body['occasion'], 'casual');
      expect(body['automatic'], isTrue);
      expect(c.read(generateControllerProvider).occasion, 'wedding', reason: 'the user\'s choice stays');
    });

    testWidgets('with the device location already allowed, today\'s outfit waits for it and carries the place', (
      tester,
    ) async {
      final gps = Gate(); // a slow GPS fix, as on a real phone
      final (h, _) = await pumpHome(tester, deviceLocation: true, before: (h) => h.locator.hold = gps.future);
      expect(h.backend.calls(homeGenerate), 0, reason: 'waits for the place');
      gps.open();
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 1);
      final body = jsonDecode(h.backend.to(homeGenerate).single.bodyText) as Map;
      expect(body['weather'] ?? body['lat'], isNotNull, reason: 'the weather (or the place) is known by then');
      expect(h.locator.requests, 0);
    });

    testWidgets('the automatic request fails: the card says so, and a wardrobe reload does not ask again', (
      tester,
    ) async {
      final (h, c) = await pumpHome(tester, generate: JsonReply(500, errorBody('INTERNAL_ERROR')));
      expect(find.text('Bugungi obraz tayyorlanmadi. Obrazlar bo‘limida qayta urinib ko‘ring.'), findsOneWidget);
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 1);
      // Outfits shows no error for a request the user never made.
      c.read(routerProvider).go(AtlasRoutes.outfits);
      await settle(tester);
      expect(find.byKey(const Key('outfits.failure'), skipOffstage: false), findsNothing);
    });

    testWidgets('too few clothes for an outfit: asked again only when the wardrobe grows', (tester) async {
      final (h, c) = await pumpHome(tester, items: 1, generate: JsonReply(200, emptyWardrobeJson()));
      expect(h.backend.calls(homeGenerate), 1);
      unawaited(c.read(wardrobeListProvider.notifier).refresh());
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 1, reason: 'the same clothes: nothing new to ask');
      c.read(wardrobeListProvider.notifier).insert(itemFrom(itemJson('new')));
      await settle(tester);
      expect(h.backend.calls(homeGenerate), 2);
      expect((jsonDecode(h.backend.to(homeGenerate).last.bodyText) as Map)['automatic'], isTrue);
    });

    testWidgets('while today\'s outfit is being made the card says so to screen readers', (tester) async {
      final gate = Gate();
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, before: (h) => h.backend.gates[homeGenerate] = gate);
      expect(find.bySemanticsLabel('Bugungi obraz tayyorlanmoqda'), findsOneWidget);
      gate.open();
      await settle(tester);
      expect(find.bySemanticsLabel('Bugungi obraz tayyorlanmoqda'), findsNothing);
      semantics.dispose();
    });
  });

  testWidgets('a wardrobe filter on the Wardrobe tab does not change what Home knows', (tester) async {
    final (h, c) = await pumpHome(
      tester,
      wardrobe: [
        JsonReply(200, homeItems(3)),
        JsonReply(200, homeItems(0)), // shoes: none
      ],
    );
    unawaited(c.read(wardrobeListProvider.notifier).setCategory('shoes'));
    await settle(tester);
    expect(find.text('Bugun shuni kiying'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('home.today')), matching: find.text('Kiyim qo‘shish')),
      findsNothing,
    );
  });

  testWidgets('the wardrobe could not be loaded: the card says so and tries again on a tap', (tester) async {
    final (h, _) = await pumpHome(
      tester,
      wardrobe: [JsonReply(500, errorBody('INTERNAL_ERROR')), JsonReply(200, homeItems(2))],
    );
    await reveal(tester, find.byKey(const Key('home.wardrobe.retry')));
    await tester.tap(find.byKey(const Key('home.wardrobe.retry')));
    await settle(tester);
    expect(find.text('Bugun shuni kiying'), findsOneWidget);
    expect(h.backend.calls(P.wardrobe), 2);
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
