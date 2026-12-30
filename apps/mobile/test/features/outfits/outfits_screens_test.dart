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

  /// An action of the outfit page's "…" menu.
  Future<void> menu(String action) async {
    await tap(find.byKey(const Key('outfitDetail.more')));
    await tap(find.byKey(Key('outfitDetail.$action')));
  }

  /// Scrolls the tab page (lazy slivers) until [f] is built, then taps it;
  /// with [up] scrolls back to the page's top to find it, without a tap.
  Future<void> reveal(Finder f, {bool up = false}) async {
    await tester.scrollUntilVisible(f, up ? -200 : 200, scrollable: find.byType(Scrollable).first);
    if (!up) await tap(f);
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

  testWidgets('Home asks for today\'s outfit once, for an ordinary day; Outfits shows the same ones', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    app.h.backend.script(P.wardrobe, [
      JsonReply(200, pageJson(['a', 'b'])),
    ]);
    await app.start();
    expect(app.h.backend.calls(P.generate), 1);
    expect((jsonDecode(app.h.backend.to(P.generate).single.bodyText) as Map<String, Object?>)['occasion'], 'casual');
    app.router.go(AtlasRoutes.outfits);
    await app.settle();
    expect(find.byKey(const Key('candidate.t1')), findsOneWidget);
    expect(app.h.backend.calls(P.generate), 1);
  });

  testWidgets('Home: no prompt on open; "Ob-havoni ko‘rish" asks once and shows the weather', (tester) async {
    final app = OutfitsApp(tester);
    await app.start();
    expect(find.byKey(const Key('weather.card')), findsOneWidget);
    expect(app.h.locator.requests, 0);
    expect(app.h.backend.calls(P.weather), 0);
    await app.tap(find.byKey(const Key('weather.locate')));
    expect(app.h.locator.requests, 1);
    await app.reveal(find.byKey(const Key('weather.temp')), up: true);
    expect(find.text('18°'), findsOneWidget);
  });

  testWidgets('Home: permission denied → explanation + manual city → weather for that city', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.onRequest = LocationAccess.denied;
    await app.start();
    await app.tap(find.byKey(const Key('weather.locate')));
    expect(find.textContaining('ruxsat berilmadi'), findsOneWidget);
    await app.tap(find.byKey(const Key('weather.city')));
    await app.tap(find.byKey(const Key('city.samarkand')));
    await app.reveal(find.byKey(const Key('weather.temp')), up: true);
    await app.tap(find.byKey(const Key('weather.button')));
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

  Map<String, Object?> body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;
  Finder key(String k) => find.byKey(Key(k));

  testWidgets('Outfits: one made outfit at a time; an occasion makes outfits for it', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    await app.start(at: AtlasRoutes.outfits);
    expect(key('outfits.start'), findsOneWidget);
    app.h.backend.script(P.generate, [
      JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), occasion: 'work')),
      JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), occasion: 'casual')),
    ]);
    await app.tap(key('outfits.occasion.work'));
    expect(body(app.h.backend.to(P.generate).single)['occasion'], 'work');
    expect(key('candidate.t1'), findsOneWidget);
    expect(key('candidate.t2'), findsNothing, reason: 'the others wait behind "Boshqasi"');
    expect(tester.widget<Text>(key('candidate.t1.title')).data, 'Ish, 1-variant');
    expect(find.text('weather'), findsNothing, reason: 'internal reason codes are never shown');
    await app.tap(key('outfits.occasion.work'));
    expect(app.h.backend.calls(P.generate), 1, reason: 'already shown');
    await app.tap(key('outfits.occasion.casual'));
    expect(body(app.h.backend.to(P.generate).last)['occasion'], 'casual');
  });

  testWidgets('Outfits: nothing could be made → asked again on the same occasion or by "Qayta urinish"', (
    tester,
  ) async {
    final app = OutfitsApp(tester);
    await app.start();
    app.h.backend.script(P.generate, [
      JsonReply(200, generateJson(occasion: 'work', outfits: const [])),
      JsonReply(200, generateJson(occasion: 'work', outfits: const [])),
      JsonReply(200, generateJson(occasion: 'work')),
    ]);
    final before = app.h.backend.calls(P.generate);
    app.router.go(AtlasRoutes.outfits);
    await app.settle();
    final work = find.byKey(const Key('outfits.occasion.work'));
    await app.tap(work);
    expect(find.byKey(const Key('outfits.empty')), findsOneWidget);
    await app.tap(work);
    expect(app.h.backend.calls(P.generate), before + 2);
    await app.tap(find.byKey(const Key('outfits.askAgain')));
    expect(find.byKey(const Key('candidate.t1')), findsOneWidget);
  });

  testWidgets('Outfits: a request that failed over earlier outfits can be sent again', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(find.byKey(const Key('outfits.occasion.casual')));
    expect(find.byKey(const Key('candidate.t1')), findsOneWidget);
    app.h.backend.script(P.generate, [
      JsonReply(500, errorBody('INTERNAL')),
      JsonReply(500, errorBody('INTERNAL')),
      JsonReply(200, generateJson(occasion: 'work')),
    ]);
    final work = find.byKey(const Key('outfits.occasion.work'));
    await app.tap(work);
    expect(find.byKey(const Key('outfits.failure')), findsOneWidget);
    final sent = app.h.backend.calls(P.generate);
    await app.tap(work);
    expect(app.h.backend.calls(P.generate), sent + 1);
    await app.tap(find.byKey(const Key('outfits.retry')));
    expect(find.byKey(const Key('outfits.failure')), findsNothing);
    expect(app.h.backend.calls(P.generate), sent + 2);
  });

  testWidgets('Outfits: nothing made with a garment → the title says so', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    unawaited(app.container.read(generateControllerProvider.notifier).generateWith('bag9'));
    await app.settle();
    expect(find.text('Bu kiyim bilan obraz chiqmadi'), findsOneWidget);
  });

  testWidgets('Outfits: "Boshqasi" goes through every outfit made, then asks for new ones', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(key('outfits.generate'));
    final made = (generateJson()['outfits']! as List).length;
    for (var i = 2; i <= made; i++) {
      await app.tap(key('outfits.another'));
      expect(key('candidate.t$i'), findsOneWidget);
      expect(app.h.backend.calls(P.generate), 1);
    }
    app.h.backend.script(P.generate, [
      JsonReply(200, generateJson(outfits: [candidateJson('n1'), candidateJson('n2')])),
    ]);
    await app.tap(key('outfits.another'));
    expect(app.h.backend.calls(P.generate), 2);
    expect(key('candidate.n1'), findsOneWidget, reason: 'the new ones start from the first');
  });

  testWidgets('Outfits: "Ko‘rish" stores the outfit (not among the saved ones) and opens its page; again, no second '
      'store', (tester) async {
    final app = OutfitsApp(tester);
    app.outfitsReply = (r) => r.method == 'POST'
        ? JsonReply(201, saveResponseJson('o1', isSaved: body(r)['isSaved'] as bool))
        : JsonReply(200, listJson(const []));
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(key('outfits.generate'));
    await app.tap(key('candidate.t1.open'));
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    final posts = app.h.backend.to(P.outfits).where((r) => r.method == 'POST');
    expect(body(posts.single)['isSaved'], isFalse);
    app.router.pop();
    await app.settle();
    await app.tap(key('candidate.t1.open'));
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    expect(posts, hasLength(1));
  });

  testWidgets('Outfits: the stylist\'s choice comes to the front, says so in its title and is said once', (
    tester,
  ) async {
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
    await app.tap(key('outfits.generate'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.calls(P.pick('p1')), 1);
    expect(key('candidate.t2'), findsOneWidget);
    expect(tester.widget<Text>(key('candidate.t2.title')).data, 'Stilist tanlovi');
    expect(announced, ['Stilist 2-variantni tanladi']);
    // The first one is still there, behind "Boshqasi".
    await app.tap(key('outfits.another'));
    await app.tap(key('outfits.another'));
    expect(announced, hasLength(1));
  });

  testWidgets('Outfits: moved on by hand, the stylist\'s choice does not change what is shown', (tester) async {
    final app = OutfitsApp(tester);
    app.h.locator.current = LocationAccess.granted;
    await app.start(at: AtlasRoutes.outfits);
    app.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: 'p1'))]);
    app.h.backend.script(P.pick('p1'), [
      JsonReply(200, pickJson('pending')),
      JsonReply(200, pickJson('done', tempId: 't1')),
    ]);
    await app.tap(key('outfits.generate'));
    await app.tap(key('outfits.another'));
    expect(key('candidate.t2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await tester.pump(const Duration(seconds: 2));
    await app.settle();
    expect(app.container.read(generateControllerProvider).result!.chosenTempId, 't1');
    expect(key('candidate.t2'), findsOneWidget);
  });

  testWidgets('Outfits: unknown outcome is shown honestly, with check / saved list / save again', (tester) async {
    final app = OutfitsApp(tester);
    app.outfitsReply = (r) => r.method == 'POST'
        ? TransportFailure(DioExceptionType.connectionError)
        : JsonReply(200, listJson(const []), headers: {'Date': httpDate(DateTime.now().toUtc())});
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(key('outfits.generate'));
    await app.tap(key('candidate.t1.open'));
    expect(find.byType(OutfitDetailScreen), findsNothing);
    expect(key('candidate.t1.unknown'), findsOneWidget);
    await app.tap(key('candidate.t1.open'));
    expect(app.h.backend.to(P.outfits).where((r) => r.method == 'POST'), hasLength(1), reason: 'no plain re-store');
    await app.tap(key('candidate.t1.saveAgain'));
    expect(find.textContaining('ikkinchi nusxani'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(app.h.backend.to(P.outfits).where((r) => r.method == 'POST'), hasLength(1));
    await app.tap(key('candidate.t1.openSaved'));
    expect(key('outfits.saved.empty'), findsOneWidget);
  });

  testWidgets('Outfits: "Yana saqlash" asks in the app\'s question card; confirmed, it saves once', (tester) async {
    final app = OutfitsApp(tester);
    var posts = 0;
    app.outfitsReply = (r) => r.method == 'POST'
        ? (++posts == 1 ? TransportFailure(DioExceptionType.connectionError) : JsonReply(201, saveResponseJson('o2')))
        : JsonReply(200, listJson(const []), headers: {'Date': httpDate(DateTime.now().toUtc())});
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(key('outfits.generate'));
    await app.tap(key('candidate.t1.open'));
    await app.tap(key('candidate.t1.saveAgain'));
    expect(find.byType(LooklyConfirmDialog), findsOneWidget);
    expect(find.text('Yana saqlaysizmi?'), findsOneWidget);
    await app.tap(key('candidate.confirmSaveAgain'));
    expect(
      app.h.backend.to(P.outfits).where((r) => r.method == 'POST'),
      hasLength(2),
      reason: 'the lost one and one more',
    );
    expect(key('candidate.t1.unknown'), findsNothing);
  });

  testWidgets('Outfits: a refused store (4xx: nothing stored) says so; the next "Ko‘rish" opens the page', (
    tester,
  ) async {
    final app = OutfitsApp(tester);
    var refuse = true;
    app.outfitsReply = (r) => r.method == 'POST'
        ? (refuse ? JsonReply(400, errorBody('VALIDATION_ERROR')) : JsonReply(201, saveResponseJson('o1')))
        : JsonReply(200, listJson(const []));
    await app.start(at: AtlasRoutes.outfits);
    await app.tap(key('outfits.generate'));
    await app.tap(key('candidate.t1.open'));
    expect(key('candidate.t1.status'), findsOneWidget);
    refuse = false;
    await app.tap(key('candidate.t1.open'));
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
  });

  testWidgets('Outfits: empty wardrobe → the server message and an add-item action', (tester) async {
    final app = OutfitsApp(tester);
    await app.start(at: AtlasRoutes.outfits);
    app.h.backend.script(P.generate, [JsonReply(200, emptyWardrobeJson())]);
    await app.reveal(find.byKey(const Key('outfits.generate')));
    expect(find.byKey(const Key('outfits.empty')), findsOneWidget);
    expect(find.textContaining('Garderobingiz bo‘sh'), findsOneWidget);
    await app.tap(key('outfits.addItem'));
    expect(app.router.routerDelegate.currentConfiguration.last.matchedLocation, AtlasRoutes.wardrobeAdd);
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
    await app.menu('rename');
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
    await app.menu('delete');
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
      expect(find.byKey(const Key('weather.temp')), findsOneWidget, reason: 'granted earlier: loaded on open');
      expect(tester.takeException(), isNull);
      app.router.go(AtlasRoutes.outfits);
      await app.settle();
      await app.reveal(find.byKey(const Key('outfits.generate')));
      expect(tester.takeException(), isNull);
      await app.reveal(find.byKey(const Key('candidate.t1.open')));
      expect(tester.takeException(), isNull);
      app.container.read(outfitsTabProvider.notifier).show(OutfitsTab.saved);
      await tester.pump(const Duration(seconds: 5)); // the message over the page goes
      await app.settle();
      await app.tap(find.byKey(const Key('outfit.list.o1')));
      expect(tester.takeException(), isNull);
      expect(find.byType(OutfitDetailScreen), findsOneWidget);
    });
  }
}
