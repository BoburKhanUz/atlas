import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/home/presentation/home_screen.dart' show greetingFor;
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/format/app_date.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/time/refresh_throttle.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_confirm_dialog.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/signed_image.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_detail_screen.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import '../wardrobe/wardrobe_fixtures.dart' show itemJson, pageJson, sigFor;
import 'outfit_fixtures.dart';

class OutfitsApp {
  OutfitsApp(this.tester);
  final WidgetTester tester;
  final h = SessionHarness(stored: livePair(1));
  late final ProviderContainer container;
  GoRouter get router => container.read(routerProvider);

  /// Media requests by path (403 first where [rejectFirst] says so).
  final media = <String, int>{};
  final rejectFirst = <String>{};
  final rejectAll = <String>{};

  FakeReply Function(SentRequest r) outfitsReply = (r) => r.method == 'POST'
      ? JsonReply(201, saveResponseJson('o1'))
      : JsonReply(200, listJson([summaryJson('o1', name: 'Juma ofis')]));

  Future<void> start({String at = AtlasRoutes.home, List<Override> overrides = const []}) async {
    // Decoded images are cached app-wide by (id, variant); start clean.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    h.backend.script(P.weather, [JsonReply(200, weatherJson(fetchedAt: DateTime.now().toUtc()))]);
    h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson()))]);
    h.backend.handlers[P.outfits] = (r) => outfitsReply(r);
    h.backend.handlers['${P.outfits}/o1'] = (r) => switch (r.method) {
      'GET' => JsonReply(200, detailJson('o1', name: 'Juma ofis')),
      'PATCH' => JsonReply(
        200,
        rowJson(
          'o1',
          name: (jsonDecode(r.bodyText) as Map)['name'] as String? ?? 'Juma ofis',
          isSaved: (jsonDecode(r.bodyText) as Map)['isSaved'] as bool? ?? true,
        ),
      ),
      _ => JsonReply(200, {'ok': true}),
    };
    h.backend.handlers['${P.outfits}/o1/feedback'] = (r) => JsonReply(201, feedbackJson('o1', 'liked'));
    for (final id in ['top1', 'top2', 'bottom1', 'shoes1']) {
      h.backend.handlers['${P.wardrobe}/$id'] = (r) => JsonReply(200, {'item': itemJson(id)});
      for (final variant in ['thumb', 'display']) {
        final path = '/api/v1/media/users/u1/${id}_$variant.webp';
        h.backend.handlers[path] = (r) {
          final n = media[path] = (media[path] ?? 0) + 1;
          if ((n == 1 && rejectFirst.contains(path)) || rejectAll.contains(path)) {
            return JsonReply(403, errorBody('FORBIDDEN'));
          }
          return BytesReply(200, fixtureBytes('plain_landscape.jpg'));
        };
      }
    }
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        weatherClockProvider.overrideWithValue(() => DateTime.now().toUtc()),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
    router.go(at);
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  /// Scrolls the tab page (lazy slivers) until [f] is built, then taps it.
  Future<void> reveal(Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tap(f);
  }
}

void main() {
  test('Home greeting and date', () {
    expect([4, 5, 11, 12, 17, 18, 22, 23].map(greetingFor), [
      'Xayrli tun',
      'Xayrli tong',
      'Xayrli tong',
      'Xayrli kun',
      'Xayrli kun',
      'Xayrli kech',
      'Xayrli kech',
      'Xayrli tun',
    ]);
    expect(weekdayDate(DateTime(2026, 10, 19)), 'Dushanba, 19-oktabr');
    expect(weekdayDate(DateTime(2026, 1, 4)), 'Yakshanba, 4-yanvar');
  });

  testWidgets('Home: wardrobe count; an occasion opens suggestions for it and asks for outfits for it once', (
    tester,
  ) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    app.h.backend.script(P.wardrobe, [
      JsonReply(200, pageJson(['a', 'b'])),
    ]);
    await app.start();
    await tester.scrollUntilVisible(
      find.byKey(const Key('home.wardrobe')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final tile = find.byKey(const Key('home.wardrobe'));
    expect(find.descendant(of: tile, matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('ta kiyim')), findsOneWidget);
    // Today's outfit was asked for once on opening Home (no occasion, M5).
    expect(app.h.backend.calls(P.generate), 1);
    expect((jsonDecode(app.h.backend.to(P.generate).single.bodyText) as Map<String, Object?>)['occasion'], isNull);
    await app.reveal(find.byKey(const Key('home.occasion.work')));
    expect(app.router.routerDelegate.currentConfiguration.uri.path, AtlasRoutes.outfits);
    expect(app.h.backend.calls(P.generate), 2, reason: 'one request for the occasion');
    expect((jsonDecode(app.h.backend.to(P.generate).last.bodyText) as Map<String, Object?>)['occasion'], 'work');
  });

  testWidgets('Home: no prompt on open; "Ob-havoni ko‘rish" asks once and shows the weather', (tester) async {
    final app = OutfitsApp(tester);
    await app.start();
    expect(find.byKey(const Key('weather.card')), findsOneWidget);
    expect(app.h.locator.requests, 0);
    expect(app.h.backend.calls(P.weather), 0);
    await app.tap(find.byKey(const Key('weather.locate')));
    expect(app.h.locator.requests, 1);
    expect(find.byKey(const Key('weather.temp')), findsOneWidget);
    expect(find.text('+18°'), findsOneWidget, reason: 'Home\'s tile, as on the mockup');
  });

  testWidgets('Home: permission denied → explanation + manual city → weather for that city', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.onRequest = LocationAccess.denied;
    await app.start();
    await app.tap(find.byKey(const Key('weather.locate')));
    expect(find.textContaining('ruxsat berilmadi'), findsOneWidget);
    await app.tap(find.byKey(const Key('weather.city')));
    await app.tap(find.byKey(const Key('city.samarkand')));
    expect(find.byKey(const Key('weather.temp')), findsOneWidget);
    expect(find.textContaining('Samarqand'), findsOneWidget);
    expect(app.h.backend.to(P.weather).single.uri.queryParameters, {'lat': '39.65', 'lon': '66.96'});
    expect(app.h.kv.values['atlas.weather.city.u1'], 'samarkand');
  });

  testWidgets('Home: permanently denied → detected on open without a prompt; settings button', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.deniedForever;
    await app.start();
    expect(find.textContaining('Sozlamalardan'), findsOneWidget);
    expect(app.h.locator.requests, 0);
    await app.tap(find.byKey(const Key('weather.settings')));
    expect(app.h.locator.settingsOpened, 1);
  });

  testWidgets('Outfits: generate → cards with reasons, "Nega?", weather used; like and save', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    app.outfitsReply = (r) => r.method == 'POST'
        ? JsonReply(201, saveResponseJson('o1', isSaved: (jsonDecode(r.bodyText) as Map)['isSaved'] as bool))
        : JsonReply(200, listJson(const []));
    await app.start(at: AtlasRoutes.outfits);
    await app.reveal(find.byKey(const Key('outfits.occasion.work')));
    await app.reveal(find.byKey(const Key('outfits.generate')));
    expect((jsonDecode(app.h.backend.to(P.generate).single.bodyText) as Map<String, Object?>)['occasion'], 'work');
    // The weather it was made for is the weather card's; no extra line
    // (owner, 2026-12-02), and no "not considered" either.
    expect(find.byKey(const Key('weather.temp')), findsOneWidget);
    expect(find.textContaining('Ob-havo:'), findsNothing);
    expect(find.byKey(const Key('outfits.noWeather')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('candidate.t1')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('candidate.t1')), findsOneWidget);
    expect(find.text('Ob-havoga mos'), findsWidgets);
    expect(find.text('weather'), findsNothing); // internal reason codes are never shown
    // Each tile is read as "name, layering role" (the mockup shows no text).
    expect(find.bySemanticsLabel(RegExp(r', poyabzal$')), findsWidgets);
    await app.reveal(find.byKey(const Key('candidate.t1.why')));
    expect(find.byKey(const Key('candidate.t1.explanation')), findsOneWidget);
    Finder glyphIn(String key, LucideGlyph g) => find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == g),
    );
    expect(glyphIn('candidate.t1.like', LucideGlyph.thumbsUp), findsOneWidget);
    expect(glyphIn('candidate.t1.dislike', LucideGlyph.thumbsDown), findsOneWidget);
    expect(glyphIn('candidate.t1.save', LucideGlyph.bookmark), findsOneWidget);
    await app.reveal(find.byKey(const Key('candidate.t1.like')));
    expect(app.h.backend.to(P.outfits).where((r) => r.method == 'POST'), hasLength(1));
    expect(app.h.backend.calls('${P.outfits}/o1/feedback'), 1);
    // The chosen state fills its icon.
    expect(glyphIn('candidate.t1.like', LucideGlyph.thumbsUpFilled), findsOneWidget);
    expect(glyphIn('candidate.t1.dislike', LucideGlyph.thumbsDown), findsOneWidget);
    // A screen reader hears the chosen one as selected.
    expect(tester.getSemantics(find.byKey(const Key('candidate.t1.like'))), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.byKey(const Key('candidate.t1.dislike'))), isSemantics(isSelected: false));
    // Changing one's mind: "Yoqmadi" fills and "Yoqdi" goes back to an outline.
    await app.reveal(find.byKey(const Key('candidate.t1.dislike')));
    expect(app.h.backend.calls('${P.outfits}/o1/feedback'), 2);
    expect(glyphIn('candidate.t1.dislike', LucideGlyph.thumbsDownFilled), findsOneWidget);
    expect(glyphIn('candidate.t1.like', LucideGlyph.thumbsUp), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const Key('candidate.t1.dislike'))), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.byKey(const Key('candidate.t1.like'))), isSemantics(isSelected: false));
    await app.reveal(find.byKey(const Key('candidate.t1.save')));
    expect(app.h.backend.to('${P.outfits}/o1').where((r) => r.method == 'PATCH'), hasLength(1));
    expect(find.byKey(const Key('candidate.t1.open')), findsOneWidget);
    expect(glyphIn('candidate.t1.open', LucideGlyph.bookmarkFilled), findsOneWidget);
  });

  testWidgets('Outfits: the stylist\'s choice gets the label and its text in place; the order stays', (tester) async {
    final announced = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
      m,
    ) async {
      if (m case {'type': 'announce', 'data': {'message': final message}}) announced.add(message);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        null,
      ),
    );
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    await app.start(at: AtlasRoutes.outfits);
    app.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: 'p1'))]);
    app.h.backend.script(P.pick('p1'), [
      JsonReply(200, pickJson('done', tempId: 't2', explanation: 'Ikkinchi obraz kechki uchrashuvga mosroq.')),
    ]);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.calls(P.pick('p1')), 1);
    await tester.scrollUntilVisible(
      find.byKey(const Key('candidate.t2.explanation')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('candidate.t2.chosen')), findsOneWidget);
    expect(find.byKey(const Key('candidate.t1.chosen')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('candidate.t2.explanation'))).data,
      'Ikkinchi obraz kechki uchrashuvga mosroq.',
    );
    expect(tester.widget<Text>(find.byKey(const Key('candidate.t1.explanation'))).data, 'Bugun salqin, shuning uchun…');
    // The order did not change: t1 is still above t2.
    expect(
      tester.getTopLeft(find.byKey(const Key('candidate.t1'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('candidate.t2'))).dy),
    );
    // A screen reader hears the label with the card's title, first, and
    // the arrival once.
    expect(find.bySemanticsLabel(RegExp(r'^2-variant, stilist tanlovi, moslik 82 foiz(\n|$)')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^1-variant, moslik 82 foiz(\n|$)')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Stilist tanlovi')), findsNothing, reason: 'not read again on its own');
    expect(announced, ['Stilist 2-variantni tanladi']);
    await tester.scrollUntilVisible(
      find.byKey(const Key('outfits.generate')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.settle();
    expect(announced, hasLength(1), reason: 'scrolling the card back into view does not say it again');
  });

  testWidgets('Outfits: the label fits a small phone at the largest text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    await app.start(at: AtlasRoutes.outfits);
    app.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: 'p1'))]);
    app.h.backend.script(P.pick('p1'), [JsonReply(200, pickJson('done', tempId: 't1'))]);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('candidate.t1.chosen')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('candidate.t1.chosen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Outfits: unknown save outcome is shown honestly, with check / saved list / save again', (tester) async {
    final app = OutfitsApp(tester);
    app.outfitsReply = (r) => r.method == 'POST'
        ? TransportFailure(DioExceptionType.connectionError)
        : JsonReply(200, listJson(const []), headers: {'Date': httpDate(DateTime.now().toUtc())});
    await app.start(at: AtlasRoutes.outfits);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    await app.reveal(find.byKey(const Key('candidate.t1.save')));
    expect(find.byKey(const Key('candidate.t1.unknown')), findsOneWidget);
    expect(find.byKey(const Key('candidate.t1.save')), findsNothing, reason: 'no plain re-save');
    expect(find.textContaining('noma’lum'), findsOneWidget);
    await app.reveal(find.byKey(const Key('candidate.t1.saveAgain')));
    expect(find.textContaining('ikkinchi nusxani'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(app.h.backend.to(P.outfits).where((r) => r.method == 'POST'), hasLength(1));
    await app.reveal(find.byKey(const Key('candidate.t1.openSaved')));
    expect(find.byKey(const Key('outfits.saved.empty')), findsOneWidget);
  });

  testWidgets('Outfits: "Yana saqlash" asks in the app\'s question card; confirmed, it saves once', (tester) async {
    final app = OutfitsApp(tester);
    var posts = 0;
    app.outfitsReply = (r) => r.method == 'POST'
        ? (++posts == 1 ? TransportFailure(DioExceptionType.connectionError) : JsonReply(201, saveResponseJson('o2')))
        : JsonReply(200, listJson(const []), headers: {'Date': httpDate(DateTime.now().toUtc())});
    await app.start(at: AtlasRoutes.outfits);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    await app.reveal(find.byKey(const Key('candidate.t1.save')));
    await app.reveal(find.byKey(const Key('candidate.t1.saveAgain')));
    expect(find.byType(LooklyConfirmDialog), findsOneWidget);
    expect(find.text('Yana saqlaysizmi?'), findsOneWidget);
    await app.tap(find.byKey(const Key('candidate.confirmSaveAgain')));
    expect(
      app.h.backend.to(P.outfits).where((r) => r.method == 'POST'),
      hasLength(2),
      reason: 'the lost one and one more',
    );
    expect(find.byKey(const Key('candidate.t1.unknown')), findsNothing);
    expect(find.byKey(const Key('candidate.t1.open')), findsOneWidget);
  });

  testWidgets(
    'Outfits: a save the server refused (4xx: nothing stored) says so and offers "Qayta saqlash", which then saves',
    (tester) async {
      final app = OutfitsApp(tester);
      var refuse = true;
      app.outfitsReply = (r) => r.method == 'POST'
          ? (refuse ? JsonReply(400, errorBody('VALIDATION_ERROR')) : JsonReply(201, saveResponseJson('o1')))
          : JsonReply(200, listJson(const []));
      await app.start(at: AtlasRoutes.outfits);
      await app.reveal(find.byKey(const Key('outfits.generate')));
      await app.reveal(find.byKey(const Key('candidate.t1.save')));
      final save = find.byKey(const Key('candidate.t1.save'));
      expect(find.descendant(of: save, matching: find.text('Qayta saqlash')), findsOneWidget);
      expect(find.byKey(const Key('candidate.t1.status')), findsOneWidget);
      refuse = false;
      await app.reveal(save);
      expect(find.byKey(const Key('candidate.t1.open')), findsOneWidget);
      expect(find.byKey(const Key('candidate.t1.save')), findsNothing);
    },
  );

  testWidgets('Outfits: empty wardrobe → the server message and an add-item action', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    app.h.backend.script(P.generate, [JsonReply(200, emptyWardrobeJson())]);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    expect(find.byKey(const Key('outfits.empty')), findsOneWidget);
    expect(find.textContaining('Garderobingiz bo‘sh'), findsOneWidget);
    expect(find.byKey(const Key('outfits.noWeather')), findsOneWidget);
  });

  testWidgets('Generated item image: 403 → the wardrobe item is reloaded → fresh URL (cached by item, not URL)', (
    tester,
  ) async {
    final app = OutfitsApp(tester);
    app.rejectFirst.add('/api/v1/media/users/u1/top1_thumb.webp');
    await app.start(at: AtlasRoutes.outfits);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    bool refreshed() => app.h.backend
        .to('/api/v1/media/users/u1/top1_thumb.webp')
        .any((r) => r.uri.queryParameters['sig'] == sigFor('top1', 't'));
    for (var i = 0; i < 20 && !refreshed(); i++) {
      await app.settle();
    }
    expect(app.h.backend.calls('${P.wardrobe}/top1'), 1);
    final fetched = app.h.backend.to('/api/v1/media/users/u1/top1_thumb.webp');
    expect(fetched.first.uri.queryParameters['sig'], sigOf('top1'), reason: 'the generated URL first (rejected)');
    expect(fetched.last.uri.queryParameters['sig'], sigFor('top1', 't'), reason: 'the fresh signed URL');
    expect(fetched.map((r) => r.header('Authorization')), everyElement(isNull), reason: 'no Bearer to media');
    // Cache identity is the wardrobe item + variant, never the signed URL.
    final cache = PaintingBinding.instance.imageCache;
    expect(cache.containsKey(const SignedImageKey('item:bottom1', ImageVariant.thumbnail)), isTrue);
    expect(cache.containsKey(const SignedImageKey('img-top1', ImageVariant.thumbnail)), isTrue, reason: 'refreshed');
    expect(app.h.backend.calls('${P.wardrobe}/bottom1'), 0, reason: 'only the rejected one is reloaded');
  });

  testWidgets('Generated item image rejected every time: one reload, then reloads back off (never a loop)', (
    tester,
  ) async {
    final app = OutfitsApp(tester);
    final waits = <(Duration, Completer<void>)>[];
    var now = Duration.zero;
    app.rejectAll.add('/api/v1/media/users/u1/top1_thumb.webp');
    await app.start(
      at: AtlasRoutes.outfits,
      overrides: [
        monotonicClockProvider.overrideWithValue(() => now),
        delayProvider.overrideWithValue((d) {
          final done = Completer<void>();
          waits.add((d, done));
          return done.future;
        }),
      ],
    );
    // Like the server, every answer is signed afresh.
    var signed = 0;
    app.h.backend.handlers['${P.wardrobe}/top1'] = (r) =>
        JsonReply(200, {'item': jsonDecode(jsonEncode(itemJson('top1')).replaceAll('-zz', '-zz${++signed}'))});
    await app.reveal(find.byKey(const Key('outfits.generate')));
    for (var i = 0; i < 5; i++) {
      await app.settle();
    }
    expect(app.h.backend.calls('${P.wardrobe}/top1'), 1, reason: 'one reload for the rejected URL');
    expect(waits.map((w) => w.$1), [const Duration(seconds: 30)], reason: 'the fresh URL failed too: wait');
    final (wait, done) = waits.removeAt(0);
    now += wait;
    done.complete();
    for (var i = 0; i < 5; i++) {
      await app.settle();
    }
    expect(app.h.backend.calls('${P.wardrobe}/top1'), 2);
    expect(waits.single.$1, const Duration(seconds: 60), reason: 'backed off');
  });

  testWidgets('Saved list: a failed refresh keeps the outfits and says so, with a retry', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(find.text('Saqlangan'));
    expect(find.byKey(const Key('outfit.list.o1')), findsOneWidget);
    final ok = app.outfitsReply;
    app.outfitsReply = (r) => JsonReply(500, errorBody('INTERNAL'));
    unawaited(app.container.read(outfitListProvider(true).notifier).refresh());
    await app.settle();
    expect(find.byKey(const Key('outfit.list.o1')), findsOneWidget);
    expect(find.byKey(const Key('refreshFailed')), findsOneWidget);
    app.outfitsReply = ok;
    await app.tap(find.byKey(const Key('refreshFailed.retry')));
    expect(find.byKey(const Key('refreshFailed')), findsNothing);
  });

  testWidgets('Saved list → detail → rename, unsave, delete', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(find.text('Saqlangan'));
    expect(find.byKey(const Key('outfit.list.o1')), findsOneWidget);
    await app.tap(find.byKey(const Key('outfit.list.o1')));
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    await app.tap(find.byKey(const Key('outfitDetail.rename')));
    await tester.enterText(find.byKey(const Key('outfitDetail.nameField')), '  Dushanba  ');
    await app.tap(find.byKey(const Key('outfitDetail.nameSave')));
    expect(find.text('Dushanba'), findsOneWidget);
    await app.tap(find.byKey(const Key('outfitDetail.toggleSave')));
    final patches = app.h.backend
        .to('${P.outfits}/o1')
        .where((r) => r.method == 'PATCH')
        .map((r) => jsonDecode(r.bodyText))
        .toList();
    expect(patches, [
      {'name': 'Dushanba'},
      {'isSaved': false},
    ]);
    await app.tap(find.byKey(const Key('outfitDetail.delete')));
    await app.tap(find.byKey(const Key('outfitDetail.confirmDelete')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(OutfitDetailScreen), findsNothing);
    expect(app.h.backend.to('${P.outfits}/o1').where((r) => r.method == 'DELETE'), hasLength(1));
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('layouts hold ($name): Home weather, outfits, unknown save, detail', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = OutfitsApp(tester);
      app.h.locator.current = LocationAccess.granted;
      app.outfitsReply = (r) => r.method == 'POST'
          ? TransportFailure(DioExceptionType.connectionError)
          : JsonReply(200, listJson([summaryJson('o1', name: 'Juma ofis')]));
      await app.start();
      // Home leads with today's card; the weather tile is below it (M5).
      await tester.scrollUntilVisible(
        find.byKey(const Key('home.weather')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('weather.temp')), findsOneWidget, reason: 'granted earlier: loaded on open');
      expect(tester.takeException(), isNull);
      app.router.go(AtlasRoutes.outfits);
      await app.settle();
      await app.reveal(find.byKey(const Key('outfits.generate')));
      expect(tester.takeException(), isNull);
      await app.reveal(find.byKey(const Key('candidate.t1.save')));
      expect(tester.takeException(), isNull);
      app.container.read(outfitsTabProvider.notifier).show(OutfitsTab.saved);
      await app.settle();
      await app.tap(find.byKey(const Key('outfit.list.o1')));
      expect(tester.takeException(), isNull);
      expect(find.byType(OutfitDetailScreen), findsOneWidget);
    });
  }
}
