import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/logging/app_log.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:atlas_mobile/features/outfits/presentation/generate_controller.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';

const _engineText = 'Bugun salqin, shuning uchun…';
const _stylistText = 'Ikkinchi obraz kechki uchrashuvga mosroq.';

/// The generate controller on a fake server whose generations carry a
/// `pickId`; the waits between reads of the choice run on [tester]'s clock.
class Picks {
  Picks(this.tester) {
    c = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        outfitSeedProvider.overrideWithValue(() => ++seed),
        weatherClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 5, 10, 5)),
        // The test's fake clock: it moves with the waits.
        outfitPickClockProvider.overrideWithValue(() => tester.binding.clock.now()),
      ],
    );
    addTearDown(end);
    final sink = AppLog.sink;
    AppLog.sink = log.add;
    addTearDown(() => AppLog.sink = sink);
    h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: 'p1'))]);
    h.backend.script(P.weather, [JsonReply(200, weatherJson())]);
    h.backend.handlers[P.outfits] = (r) => JsonReply(201, saveResponseJson('o1', isSaved: true));
    h.backend.handlers[P.pick('p1')] = (_) => p1();
    h.backend.handlers['${P.outfits}/o1/feedback'] = (_) => JsonReply(201, feedbackJson('o1', 'liked'));
  }

  final WidgetTester tester;
  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  var seed = 100;
  var _ended = false;
  final log = <String>[];
  List<String> get pickLog => [
    for (final l in log)
      if (l.contains('outfit pick')) l,
  ];

  /// The server's answer to reading choice p1.
  FakeReply Function() p1 = () => JsonReply(200, pickJson('pending'));

  GenerateController get ctl => c.read(generateControllerProvider.notifier);
  GenerateState get state => c.read(generateControllerProvider);
  int reads([String id = 'p1']) => h.backend.calls(P.pick(id));

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(Duration.zero);
    }
  }

  /// Waits for [f] without moving the clock.
  Future<void> run(Future<void> f) async {
    var finished = false;
    unawaited(f.then((_) => finished = true));
    for (var i = 0; i < 50 && !finished; i++) {
      await tester.pump(Duration.zero);
    }
    if (!finished) fail('did not finish without the clock moving');
    await settle();
  }

  Future<void> wait(Duration d) async {
    await tester.pump(d);
    await settle();
  }

  Future<void> start() async {
    unawaited(h.session.restore());
    await settle();
    c.listen(generateControllerProvider, (_, _) {});
    await run(ctl.generate());
  }

  /// Ends the app's side (and its timers) before the test checks that none
  /// is left.
  void end() {
    if (_ended) return;
    _ended = true;
    c.dispose();
  }
}

void main() {
  testWidgets('the choice arrives: t2 gets the label and the stylist text; the order stays; Home follows', (
    tester,
  ) async {
    final p = Picks(tester);
    await p.start();
    expect(p.state.result!.pickId, 'p1');
    expect(p.state.result!.chosenTempId, isNull);
    expect(p.state.today!.featured!.tempId, 't1', reason: 'the first outfit until the choice is here');
    expect(p.reads(), 0, reason: 'nothing is read before the first wait');

    await p.wait(const Duration(milliseconds: 999));
    expect(p.reads(), 0);
    await p.wait(const Duration(milliseconds: 1));
    expect(p.reads(), 1, reason: 'the first read a second after the answer');
    expect(p.state.result!.chosenTempId, isNull, reason: 'pending changes nothing');

    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.wait(const Duration(seconds: 2));
    expect(p.reads(), 2, reason: 'the second wait is twice the first');
    final result = p.state.result!;
    expect(result.chosenTempId, 't2');
    expect(result.outfits.map((o) => o.tempId), ['t1', 't2'], reason: 'the list never reorders');
    expect(result.outfits[1].explanation, _stylistText);
    expect(result.outfits[0].explanation, _engineText, reason: 'the other outfits keep the engine text');
    expect(p.state.today, result, reason: 'today is the same generation (no occasion)');
    expect(p.state.today!.featured!.tempId, 't2', reason: "Home shows the stylist's choice");

    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 2, reason: 'nothing more is read once the choice is here');
  });

  testWidgets('a choice without a text: the label only, the engine text stays', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't1'));
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.chosenTempId, 't1');
    expect(p.state.result!.outfits[0].explanation, _engineText);
  });

  testWidgets('a choice of an outfit that is not in the answer changes nothing', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't9', explanation: _stylistText));
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.chosenTempId, isNull);
    expect(p.state.result!.outfits.map((o) => o.explanation), [_engineText, null]);
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1);
  });

  testWidgets('no pickId: nothing is read', (tester) async {
    final p = Picks(tester);
    p.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson()))]);
    await p.start();
    expect(p.state.result!.pickId, isNull);
    await p.wait(const Duration(minutes: 2));
    expect(p.h.backend.sent.where((r) => r.uri.path.startsWith('/api/v1/outfits/picks/')), isEmpty);
    expect(p.state.today!.featured!.tempId, 't1');
  });

  testWidgets('none: nothing changes and reading stops', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('none'));
    await p.start();
    final before = p.state.result;
    await p.wait(const Duration(seconds: 1));
    expect(p.reads(), 1);
    expect(p.state.result, before);
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1);
  });

  testWidgets('still pending: read at 1, 3, 7, 15, 23, … 55 s, then given up after a minute', (tester) async {
    final p = Picks(tester);
    await p.start();
    final at = <int>[];
    for (var s = 1; s <= 120; s++) {
      final n = p.reads();
      await p.wait(const Duration(seconds: 1));
      if (p.reads() > n) at.add(s);
    }
    expect(at, [1, 3, 7, 15, 23, 31, 39, 47, 55]);
    expect(p.state.result!.chosenTempId, isNull);
  });

  testWidgets('a failed read is read again later; 404 stops reading', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(503, errorBody('INTERNAL'));
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.reads(), 1);
    p.p1 = () => JsonReply(404, errorBody('NOT_FOUND'));
    await p.wait(const Duration(seconds: 2));
    expect(p.reads(), 2, reason: 'the failure was read again after the next wait');
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 2, reason: 'gone: nothing more is read');
    expect(p.state.result!.chosenTempId, isNull);
    expect(p.state.phase, GeneratePhase.ready, reason: 'no error is shown for the choice');
  });

  testWidgets('a lost connection is read again, and the choice still arrives', (tester) async {
    final p = Picks(tester);
    p.p1 = () => TransportFailure(DioExceptionType.connectionError);
    await p.start();
    await p.wait(const Duration(seconds: 1));
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.wait(const Duration(seconds: 2));
    expect(p.state.result!.chosenTempId, 't2');
  });

  testWidgets("another generation stops reading the old one's choice and reads its own", (tester) async {
    final p = Picks(tester);
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.reads(), 1);
    p.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: 'p2'))]);
    p.h.backend.handlers[P.pick('p2')] = (_) => JsonReply(200, pickJson('done', tempId: 't1', explanation: 'Yangi.'));
    await p.run(p.ctl.generate());
    // p1 would now answer with a choice: it must not land on the new outfits.
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1, reason: 'the old choice is not read any more');
    expect(p.reads('p2'), 1);
    expect(p.state.result!.pickId, 'p2');
    expect(p.state.result!.chosenTempId, 't1');
    expect(p.state.result!.outfits[0].explanation, 'Yangi.');
  });

  testWidgets("an occasion's outfits do not stop Home's choice; each lands on its own outfits", (tester) async {
    final p = Picks(tester);
    await p.start(); // today: p1, no occasion
    p.ctl.chooseOccasion('work');
    p.h.backend.script(P.generate, [
      JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), occasion: 'work', pickId: 'p2')),
    ]);
    p.h.backend.handlers[P.pick('p2')] = (_) => JsonReply(200, pickJson('done', tempId: 't1', explanation: 'Ish.'));
    await p.run(p.ctl.generate());
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.pickId, 'p2');
    expect(p.state.result!.chosenTempId, 't1');
    expect(p.state.result!.outfits[0].explanation, 'Ish.');
    expect(p.state.today!.pickId, 'p1');
    expect(p.state.today!.featured!.tempId, 't2');
    expect(p.state.today!.outfits[1].explanation, _stylistText);
  });

  testWidgets('a save before the choice keeps the text shown then; the choice does not change it', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't1', explanation: _stylistText));
    await p.start();
    await p.run(p.ctl.save('t1'));
    final saved = jsonDecode(p.h.backend.to(P.outfits).single.bodyText) as Map<String, Object?>;
    expect(saved['explanation'], _engineText);
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.outfits[0].explanation, _engineText, reason: 'the card shows the text it was saved with');
    expect(p.state.result!.chosenTempId, 't1', reason: 'the label still shows');
    expect(p.h.backend.to(P.outfits), hasLength(1), reason: 'the saved outfit is not written again');
    expect(p.state.candidate('t1').save, SaveStatus.saved);
  });

  testWidgets('a like before the choice, a save after it: the text the like stored stays', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't1', explanation: _stylistText));
    await p.start();
    await p.run(p.ctl.feedback('t1', OutfitFeedback.liked));
    final liked = jsonDecode(p.h.backend.to(P.outfits).single.bodyText) as Map<String, Object?>;
    expect(liked['explanation'], _engineText);
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.outfits[0].explanation, _engineText);
    p.h.backend.handlers['${P.outfits}/o1'] = (_) => JsonReply(200, rowJson('o1'));
    await p.run(p.ctl.save('t1'));
    expect(p.h.backend.to(P.outfits), hasLength(1), reason: 'saved by a PATCH of the stored outfit');
    expect(p.state.candidate('t1').save, SaveStatus.saved);
    expect(p.state.result!.outfits[0].explanation, _engineText);
  });

  testWidgets('a save running when the choice arrives keeps the text it sends', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't1', explanation: _stylistText));
    await p.start();
    final gate = p.h.backend.gates[P.outfits] = Gate();
    unawaited(p.ctl.save('t1'));
    await p.settle();
    await p.wait(const Duration(seconds: 1));
    expect(p.state.result!.chosenTempId, 't1');
    expect(p.state.result!.outfits[0].explanation, _engineText);
    gate.open();
    await p.settle();
    expect(p.state.candidate('t1').save, SaveStatus.saved);
    expect(p.state.result!.outfits[0].explanation, _engineText);
  });

  testWidgets('a like after the choice stores the stylist text', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't1', explanation: _stylistText));
    await p.start();
    await p.wait(const Duration(seconds: 1));
    await p.run(p.ctl.feedback('t1', OutfitFeedback.liked));
    final saved = jsonDecode(p.h.backend.to(P.outfits).single.bodyText) as Map<String, Object?>;
    expect(saved['explanation'], _stylistText);
  });

  testWidgets('slow reads count: reading ends a minute after the answer, not after nine reads', (tester) async {
    final p = Picks(tester);
    // Each read takes 20 s to be answered.
    p.h.backend.handlers[P.pick('p1')] = (_) async {
      await Future<void>.delayed(const Duration(seconds: 20));
      return JsonReply(200, pickJson('pending'));
    };
    await p.start();
    final at = <int>[];
    for (var s = 1; s <= 180; s++) {
      final n = p.reads();
      await p.wait(const Duration(seconds: 1));
      if (p.reads() > n) at.add(s);
    }
    expect(at, [1, 23, 47], reason: 'a read after 21 s waits 2 s, after 43 s 4 s; then a minute has passed');
    expect(p.pickLog.last, contains('still pending after a minute'));
  });

  testWidgets('a choice that ended is not read again when outfits for an occasion arrive', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.state.today!.chosenTempId, 't2');
    p.ctl.chooseOccasion('work');
    p.h.backend.script(P.generate, [
      JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), occasion: 'work', pickId: 'p2')),
    ]);
    p.h.backend.handlers[P.pick('p2')] = (_) => JsonReply(200, pickJson('none'));
    await p.run(p.ctl.generate());
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1, reason: "Home's choice ended: it is not read again");
    expect(p.reads('p2'), 1);
    expect(p.state.today!.chosenTempId, 't2');
  });

  testWidgets('a refusal for good (403) stops reading', (tester) async {
    final p = Picks(tester);
    p.p1 = () => JsonReply(403, errorBody('CONSENT_REQUIRED'));
    await p.start();
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1);
    expect(p.state.result!.chosenTempId, isNull);
  });

  testWidgets('the app leaving the screen stops reading; a choice later is not shown', (tester) async {
    final p = Picks(tester);
    await p.start();
    await p.wait(const Duration(seconds: 1));
    expect(p.reads(), 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    p.p1 = () => JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText));
    await p.wait(const Duration(minutes: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 1, reason: 'not read while away, nor after coming back');
    expect(p.state.result!.chosenTempId, isNull);
  });

  testWidgets('signing out stops reading', (tester) async {
    final p = Picks(tester);
    await p.start();
    p.h.backend.handlers[P.logout] = (_) => JsonReply(200, {'ok': true});
    unawaited(p.h.session.logout());
    await p.settle();
    expect(p.state.result, isNull, reason: 'the signed-out user sees nothing of the last one');
    final before = p.pickLog.length;
    await p.wait(const Duration(minutes: 2));
    expect(p.reads(), 0);
    expect(p.pickLog.length, before, reason: 'no read was even tried: the wait was cancelled');
  });

  testWidgets('closing the app side cancels the wait (no timer is left)', (tester) async {
    final p = Picks(tester);
    await p.start();
    p.end();
    // No pump: a wait still pending now fails the test (Timer still pending).
    expect(p.reads(), 0);
  });
}
