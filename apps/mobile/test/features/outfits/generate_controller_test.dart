import 'dart:convert';

import 'package:atlas_mobile/core/weather/data/cities.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/outfits/presentation/generate_controller.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';

class Gen {
  Gen() {
    c = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        outfitSeedProvider.overrideWithValue(() => ++seed),
        weatherClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 5, 10, 5)),
      ],
    );
    addTearDown(c.dispose);
    h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson()))]);
    h.backend.script(P.weather, [JsonReply(200, weatherJson())]);
    h.backend.handlers[P.outfits] = (r) =>
        r.method == 'POST' ? postReplies[(posts++).clamp(0, postReplies.length - 1)] : listReply();
    h.backend.handlers['${P.outfits}/o1'] = (r) => JsonReply(200, rowJson('o1'));
  }

  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  var seed = 100;
  var posts = 0;
  var postReplies = <FakeReply>[JsonReply(201, saveResponseJson('o1'))];
  FakeReply Function() listReply = () => JsonReply(200, listJson(const []));

  GenerateController get ctl => c.read(generateControllerProvider.notifier);
  GenerateState get state => c.read(generateControllerProvider);
  CandidateState get t1 => state.candidate('t1');

  List<SentRequest> get saves => h.backend.to(P.outfits).where((r) => r.method == 'POST').toList();
  List<SentRequest> get listReads => h.backend.to(P.outfits).where((r) => r.method == 'GET').toList();
  List<SentRequest> get patches => h.backend.to('${P.outfits}/o1').where((r) => r.method == 'PATCH').toList();
  Map<String, Object?> json(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;

  /// Paths of the writes after generation, in order.
  List<String> get writes => [
    for (final r in h.backend.sent)
      if (r.method != 'GET' && r.uri.path != P.generate) '${r.method} ${r.uri.path}',
  ];

  Future<void> start({bool generated = true}) async {
    await h.session.restore();
    c.listen(generateControllerProvider, (_, _) {});
    if (generated) await ctl.generate();
  }
}

void main() {
  group('generate', () {
    test(
      'no location known, permission not asked: the user action prompts once; fresh weather is sent as an object',
      () async {
        final g = Gen();
        await g.start();
        expect(g.h.locator.requests, 1);
        final body = g.json(g.h.backend.to(P.generate).single);
        expect(body['weather'], weatherUsedJson(), reason: 'fresh weather → object');
        expect(body.containsKey('lat'), isFalse);
        expect(body['seed'], 101);
        expect(g.state.phase, GeneratePhase.ready);
        expect(g.state.result!.outfits, hasLength(2));
      },
    );

    test('location denied → generated WITHOUT weather; null weatherUsed decodes', () async {
      final g = Gen();
      g.h.locator.onRequest = LocationAccess.denied;
      g.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: null))]);
      await g.start();
      final body = g.json(g.h.backend.to(P.generate).single);
      expect(body.keys.toSet(), {'occasion', 'seed', 'topN'});
      expect(g.state.result!.weatherUsed, isNull);
      expect(g.h.backend.calls(P.weather), 0);
    });

    test('weather unavailable but location known → the rounded lat/lon (server looks it up)', () async {
      final g = Gen();
      g.h.locator.current = LocationAccess.granted;
      g.h.backend.script(P.weather, [JsonReply(500, errorBody('INTERNAL'))]);
      await g.start();
      final body = g.json(g.h.backend.to(P.generate).single);
      expect((body['lat'], body['lon']), (41.31, 69.28));
      expect(body.containsKey('weather'), isFalse);
    });

    test('a chosen city is used (no device location at all)', () async {
      final g = Gen();
      g.h.kv.values['atlas.weather.city.u1'] = Cities.byId('termez')!.id;
      await g.start();
      expect(g.h.locator.requests + g.h.locator.reads, 0);
      expect(g.h.backend.to(P.weather).single.uri.queryParameters, {'lat': '37.22', 'lon': '67.28'});
    });

    test('empty wardrobe → ready with the server message, no suggestions', () async {
      final g = Gen();
      g.h.backend.script(P.generate, [JsonReply(200, emptyWardrobeJson())]);
      await g.start();
      expect(g.state.phase, GeneratePhase.ready);
      expect(g.state.result!.outfits, isEmpty);
      expect(g.state.result!.message, contains('bo‘sh'));
    });

    test('occasion is sent and kept after a failure; no automatic retry; "Boshqa variant" = new seed', () async {
      final g = Gen();
      await g.start(generated: false);
      g.ctl.chooseOccasion('wedding');
      g.h.backend.script(P.generate, [
        TransportFailure(DioExceptionType.connectionError),
        JsonReply(200, generateJson()),
      ]);
      await g.ctl.generate();
      expect(g.state.phase, GeneratePhase.failed);
      expect(g.state.occasion, 'wedding');
      expect(g.h.backend.calls(P.generate), 1, reason: 'POST never retried automatically');
      await g.ctl.generate();
      await g.ctl.generate();
      final bodies = g.h.backend.to(P.generate).map(g.json).toList();
      expect(bodies.map((b) => b['occasion']), everyElement('wedding'));
      expect(bodies.map((b) => b['seed']).toSet(), hasLength(3));
    });

    test(
      'an ordinary day is the occasion from the start; "Shu kiyim bilan" asks for any occasion with the garment, and '
      'choosing an occasion lets the garment go',
      () async {
        final g = Gen();
        await g.start();
        Map<String, Object?> last() => g.json(g.h.backend.to(P.generate).last);
        expect(last()['occasion'], 'casual');
        expect(last().containsKey('itemId'), isFalse);
        await g.ctl.generateWith('top1');
        expect(last()['itemId'], 'top1');
        expect(last()['occasion'], isNull);
        expect(g.state.itemId, 'top1');
        await g.ctl.generate();
        expect(last()['itemId'], 'top1', reason: 'new ones for the same garment');
        g.ctl.chooseOccasion('work');
        await g.ctl.generate();
        expect(last()['occasion'], 'work');
        expect(last().containsKey('itemId'), isFalse);
      },
    );

    test('"Shu kiyim bilan" replaces a request still running; tapped twice it is one', () async {
      final g = Gen();
      await g.start(generated: false);
      final held = Gate();
      var call = 0;
      g.h.backend.handlers[P.generate] = (r) async {
        if (++call == 1) await held.future;
        return JsonReply(200, generateJson(occasion: call == 1 ? 'work' : null));
      };
      g.ctl.chooseOccasion('work');
      final first = g.ctl.generate();
      await pumpEventQueue();
      await Future.wait([g.ctl.generateWith('top1'), g.ctl.generateWith('top1')]);
      expect(call, 2);
      expect(g.json(g.h.backend.to(P.generate).last)['itemId'], 'top1');
      held.open();
      await first;
      expect(g.state.itemId, 'top1');
      expect([for (final o in g.state.result!.outfits) o.tempId], ['t1'], reason: 'the late answer is dropped');
    });

    test('a server that does not know the garment: outfits without it are never shown as made with it', () async {
      final g = Gen();
      await g.start();
      await g.ctl.generateWith('top2');
      expect([for (final o in g.state.result!.outfits) o.tempId], ['t2']);
      await g.ctl.generateWith('bag9');
      expect(g.state.phase, GeneratePhase.ready);
      expect(g.state.result!.outfits, isEmpty);
    });

    test('Home\'s own request is never about the garment asked for before it', () async {
      final g = Gen();
      await g.start(generated: false);
      g.h.backend.script(P.generate, [
        JsonReply(200, emptyWardrobeJson()),
        JsonReply(200, emptyWardrobeJson()),
        JsonReply(200, generateJson()),
      ]);
      await g.ctl.requestTodaysOutfit(wardrobeCount: 2);
      await g.ctl.generateWith('bag9');
      expect(g.state.result!.outfits, isEmpty);
      await g.ctl.requestTodaysOutfit(wardrobeCount: 3);
      final body = g.json(g.h.backend.to(P.generate).last);
      expect((body['automatic'], body.containsKey('itemId')), (true, false));
      expect(g.state.today!.outfits, hasLength(2));
      expect((g.state.itemId, g.state.occasion), (null, GenerateState.everyday), reason: 'shown as everyday outfits');
      expect(g.state.result!.outfits, hasLength(2));
    });

    test('Home\'s own request leaves the outfits the user asked for on the Outfits screen', () async {
      final g = Gen();
      await g.start(generated: false);
      g.h.backend.script(P.generate, [
        JsonReply(200, generateJson(occasion: 'work')),
        JsonReply(200, generateJson(outfits: [candidateJson('t9')])),
      ]);
      g.ctl.chooseOccasion('work');
      await g.ctl.generate();
      await g.ctl.save('t1');
      await g.ctl.requestTodaysOutfit(wardrobeCount: 5);
      expect([for (final o in g.state.today!.outfits) o.tempId], ['t9']);
      expect([for (final o in g.state.result!.outfits) o.tempId], ['t1', 't2']);
      expect((g.state.occasion, g.t1.isSaved), ('work', true));
    });

    test(
      'today\'s outfit replaced by the user\'s request, sent or still waiting for the weather, is asked for again',
      () async {
        for (final sent in [true, false]) {
          final g = Gen();
          await g.start(generated: false);
          final held = Gate();
          var call = 0;
          g.h.backend.handlers[P.generate] = (r) async {
            if (++call == 1 && sent) await held.future;
            return JsonReply(200, generateJson());
          };
          final automatic = g.ctl.requestTodaysOutfit(wardrobeCount: 5);
          if (sent) await pumpEventQueue(times: 200);
          expect(call, sent ? 1 : 0);
          await g.ctl.generateWith('top1');
          held.open();
          await automatic;
          expect(g.state.today, isNull);
          await g.ctl.requestTodaysOutfit(wardrobeCount: 6);
          expect(g.state.today?.outfits, isNotEmpty, reason: 'sent: $sent');
        }
      },
    );

    test('double tap → one request', () async {
      final g = Gen();
      await g.start(generated: false);
      g.h.backend.gates[P.generate] = Gate();
      final a = g.ctl.generate();
      final b = g.ctl.generate();
      await pumpEventQueue();
      g.h.backend.gates[P.generate]!.open();
      await Future.wait([a, b]);
      expect(g.h.backend.calls(P.generate), 1);
    });

    test('401 → refresh → generate re-sent once with the new token', () async {
      final g = Gen();
      await g.start(generated: false);
      g.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
      g.h.backend.script(P.generate, [JsonReply(401, errorBody('UNAUTHORIZED')), JsonReply(200, generateJson())]);
      await g.ctl.generate();
      expect(g.state.phase, GeneratePhase.ready);
      expect(g.h.bearers(P.generate), ['Bearer ${access(1)}', 'Bearer ${access(2)}']);
    });
  });

  group('storing and saving', () {
    test('Save → exactly one POST (isSaved: true) with the candidate and the weather used', () async {
      final g = Gen();
      await g.start();
      await g.ctl.save('t1');
      expect(g.t1.save, SaveStatus.saved);
      expect(g.t1.outfitId, 'o1');
      final body = g.json(g.saves.single);
      expect(body['isSaved'], isTrue);
      expect(body['weather'], weatherUsedJson());
      expect((body['items']! as List).length, 3);
    });

    test('double tap on Save → one POST', () async {
      final g = Gen();
      await g.start();
      g.h.backend.gates[P.outfits] = Gate();
      final a = g.ctl.save('t1');
      final b = g.ctl.save('t1');
      await pumpEventQueue();
      g.h.backend.gates[P.outfits]!.open();
      await Future.wait([a, b]);
      expect(g.saves, hasLength(1));
    });

    test('its page asks for an id: stored once, not among the saved ones; Save then PATCHes it', () async {
      final g = Gen();
      g.postReplies = [JsonReply(201, saveResponseJson('o1', isSaved: false))];
      await g.start();
      expect(await g.ctl.stored('t1'), 'o1');
      expect(g.json(g.saves.single)['isSaved'], isFalse);
      expect(g.t1.isSaved, isFalse);
      expect(await g.ctl.stored('t1'), 'o1');
      expect(g.saves, hasLength(1), reason: 'the stored id is used again');
      await g.ctl.save('t1');
      expect(g.saves, hasLength(1));
      expect(g.json(g.patches.single), {'isSaved': true});
      expect(g.t1.isSaved, isTrue);
    });

    test('"Bugun kiydim" needs a saved outfit: stored as saved at once, or a stored one saved', () async {
      final g = Gen();
      await g.start();
      expect(await g.ctl.stored('t1', saved: true), 'o1');
      expect(g.json(g.saves.single)['isSaved'], isTrue);
      expect(g.t1.isSaved, isTrue);

      final h = Gen();
      h.postReplies = [JsonReply(201, saveResponseJson('o1', isSaved: false))];
      await h.start();
      await h.ctl.stored('t1');
      expect(await h.ctl.stored('t1', saved: true), 'o1');
      expect(h.json(h.patches.single), {'isSaved': true});
    });

    test('deleted on its page: the next time it is stored anew; taken out of the saved ones: saved again', () async {
      final g = Gen();
      await g.start();
      await g.ctl.save('t1');
      g.h.backend.handlers['${P.outfits}/o1'] = (r) => JsonReply(200, switch (r.method) {
        'GET' => detailJson('o1'),
        'PATCH' => rowJson('o1', isSaved: false),
        _ => {'ok': true},
      });
      g.c.listen(outfitDetailControllerProvider('o1'), (_, _) {});
      await pumpEventQueue(times: 200);
      final page = g.c.read(outfitDetailControllerProvider('o1').notifier);
      await page.setSaved(saved: false);
      expect((g.t1.isSaved, g.t1.outfitId), (false, 'o1'));
      await page.delete();
      expect(g.t1.outfitId, isNull);
      expect(await g.ctl.stored('t1'), 'o1');
      expect(g.saves, hasLength(2));
    });

    test('storing that fails gives no id and says why; the next tap asks again', () async {
      final g = Gen();
      g.postReplies = [JsonReply(403, errorBody('FORBIDDEN')), JsonReply(201, saveResponseJson('o1', isSaved: false))];
      await g.start();
      expect(await g.ctl.stored('t1'), isNull);
      expect(g.t1.save, SaveStatus.failed);
      expect(await g.ctl.stored('t1'), 'o1');
    });

    test('a definite rejection (4xx) → failed, nothing re-sent, no check', () async {
      final g = Gen();
      g.postReplies = [JsonReply(403, errorBody('FORBIDDEN'))];
      await g.start();
      await g.ctl.save('t1');
      expect(g.t1.save, SaveStatus.failed);
      expect(g.saves, hasLength(1));
      expect(g.listReads, isEmpty);
    });
  });

  group('D4: unknown save outcome', () {
    final serverNow = DateTime.utc(2026, 10, 5, 12, 0, 30);
    JsonReply list(List<Map<String, Object?>> outfits) =>
        JsonReply(200, listJson(outfits), headers: {'Date': httpDate(serverNow)});
    Map<String, Object?> stored(String id, {bool isSaved = true, DateTime? at}) => summaryJson(
      id,
      isSaved: isSaved,
      explanation: 'Bugun salqin, shuning uchun…',
      createdAt: at ?? serverNow.subtract(const Duration(seconds: 1)),
    );

    test(
      'lost answer → ONE read of saved outfits; an exact match in the window confirms it (no second POST)',
      () async {
        final g = Gen();
        g.postReplies = [TransportFailure(DioExceptionType.receiveTimeout)];
        g.listReply = () => list([stored('o9')]);
        await g.start();
        await g.ctl.save('t1');
        expect(g.saves, hasLength(1));
        expect(g.listReads.single.uri.queryParameters, {'saved': 'true'});
        expect(g.t1.save, SaveStatus.saved);
        expect(g.t1.outfitId, 'o9');
      },
    );

    test('no proof → "unknown" (never "failed"), never re-sent; Save is blocked until the user decides', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError)];
      g.listReply = () => list(const []);
      await g.start();
      await g.ctl.save('t1');
      expect(g.t1.save, SaveStatus.unknown);
      await g.ctl.save('t1');
      expect(await g.ctl.stored('t1'), isNull);
      expect(g.saves, hasLength(1), reason: 'no automatic or implicit second POST');
    });

    test('inconclusive (two identical saves in the window) → unknown', () async {
      final g = Gen();
      g.postReplies = [JsonReply(500, errorBody('INTERNAL'))];
      g.listReply = () => list([stored('o8'), stored('o9')]);
      await g.start();
      await g.ctl.save('t1');
      expect(g.t1.save, SaveStatus.unknown);
    });

    test('the list read itself fails → unknown', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError)];
      g.listReply = () => JsonReply(500, errorBody('INTERNAL'));
      await g.start();
      await g.ctl.save('t1');
      expect(g.t1.save, SaveStatus.unknown);
    });

    test('"Qayta tekshirish" reads again and can confirm later', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError)];
      g.listReply = () => list(const []);
      await g.start();
      await g.ctl.save('t1');
      g.listReply = () => list([stored('o9')]);
      await g.ctl.recheck('t1');
      expect(g.t1.save, SaveStatus.saved);
      expect(g.saves, hasLength(1));
    });

    test('"Yana saqlash" is an explicit NEW save (may duplicate; the UI warns)', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError), JsonReply(201, saveResponseJson('o2'))];
      g.listReply = () => list(const []);
      await g.start();
      await g.ctl.save('t1');
      await g.ctl.saveAgain('t1');
      expect(g.saves, hasLength(2));
      expect(g.t1.save, SaveStatus.saved);
      expect(g.t1.outfitId, 'o2');
    });

    test('"Yana saqlash" pressed twice at once (two confirmations) sends one save, not two', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError), JsonReply(201, saveResponseJson('o2'))];
      g.listReply = () => list(const []);
      await g.start();
      await g.ctl.save('t1');
      await Future.wait([g.ctl.saveAgain('t1'), g.ctl.saveAgain('t1')]);
      expect(g.saves, hasLength(2), reason: 'the lost one and one new save');
      expect(g.t1.save, SaveStatus.saved);
    });

    test('opening the page: the answer lost → the recent (unfiltered) list is checked; no proof → no id', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError)];
      g.listReply = () => list(const []);
      await g.start();
      expect(await g.ctl.stored('t1'), isNull);
      expect(g.listReads.single.uri.queryParameters, isEmpty);
      expect(g.t1.save, SaveStatus.unknown);
    });

    test('opening the page: the lost answer confirmed by the check → that id, no second POST', () async {
      final g = Gen();
      g.postReplies = [TransportFailure(DioExceptionType.connectionError)];
      g.listReply = () => list([stored('o1', isSaved: false)]);
      await g.start();
      expect(await g.ctl.stored('t1'), 'o1');
      expect(g.writes, ['POST ${P.outfits}']);
    });
  });
}
