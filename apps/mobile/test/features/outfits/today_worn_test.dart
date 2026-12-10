import 'dart:convert';

import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';

final dayPath = P.calendarDay('2026-12-10');

class Worn {
  Worn() {
    c = ProviderContainer(
      overrides: [...appOverrides(h), calendarClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 10, 5))],
    );
    addTearDown(c.dispose);
    h.backend.handlers[P.calendar] = (_) => JsonReply(200, calendarJson([]));
    h.backend.handlers[dayPath] = (r) {
      final body = jsonDecode(r.bodyText) as Map<String, Object?>;
      return putReply ??
          JsonReply(200, {'day': calendarDayJson('2026-12-10', summaryJson('o1'), worn: body['worn']! as bool)});
    };
  }

  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  FakeReply? putReply;

  int get told => c.read(calendarChangesProvider);

  Future<ProviderSubscription<Object?>> open() async {
    await h.session.restore();
    final sub = c.listen(todayWornProvider('o1'), (_, _) {});
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
    return sub;
  }
}

void main() {
  group('"Bugun kiydim" tells the morning reminder', () {
    test('when the day is set, and again when the mark is taken back', () async {
      final w = Worn();
      await w.open();
      final ctl = w.c.read(todayWornProvider('o1').notifier);
      expect(await ctl.toggle(), isNull);
      expect(w.told, 1);
      expect(await ctl.toggle(), isNull);
      expect(w.told, 2);
    });

    test('when the outfit was deleted elsewhere (404): it is gone from its days', () async {
      final w = Worn()..putReply = JsonReply(404, errorBody('NOT_FOUND'));
      await w.open();
      final f = await w.c.read(todayWornProvider('o1').notifier).toggle();
      expect(f, isA<ApiHttpFailure>());
      expect(w.told, 1);
    });

    test('not when the change failed', () async {
      final w = Worn()..putReply = JsonReply(500, errorBody('INTERNAL'));
      await w.open();
      expect(await w.c.read(todayWornProvider('o1').notifier).toggle(), isNotNull);
      expect(w.told, 0);
    });

    test('even when the page is closed before the server answers', () async {
      for (final gone in [false, true]) {
        final w = Worn();
        if (gone) w.putReply = JsonReply(404, errorBody('NOT_FOUND'));
        final sub = await w.open();
        final gate = Gate();
        w.h.backend.gates[dayPath] = gate;
        final sent = w.c.read(todayWornProvider('o1').notifier).toggle();
        await pumpEventQueue();
        sub.close();
        for (var i = 0; i < 20; i++) {
          await pumpEventQueue();
        }
        expect(w.c.exists(todayWornProvider('o1')), isFalse);
        gate.open();
        await sent;
        expect(w.told, 1, reason: gone ? '404' : 'set');
      }
    });
  });
}
