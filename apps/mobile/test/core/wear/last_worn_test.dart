import 'package:atlas_mobile/core/wear/last_worn.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/outfits/outfit_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

void main() {
  Future<(DateTime?, List<SentRequest>)> read(
    List<Map<String, Object?>> days, {
    DateTime? now,
    String image = 'img-top1',
  }) async {
    final h = SessionHarness(stored: pair(1));
    h.backend.handlers[P.calendar] = (_) => JsonReply(200, calendarJson(days));
    final c = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        lastWornClockProvider.overrideWithValue(() => now ?? DateTime.utc(2026, 12, 10, 9)),
      ],
    );
    addTearDown(c.dispose);
    await h.session.restore();
    final sub = c.listen(lastWornProvider(image).future, (_, _) {});
    return (await sub.read(), h.backend.to(P.calendar));
  }

  const with1 = [('top1', 'top'), ('shoes1', 'shoes')];
  const without = [('top2', 'top')];

  test('the latest worn day of an outfit with the garment', () async {
    final (day, _) = await read([
      calendarDayJson('2026-12-08', summaryJson('b', items: with1), worn: true),
      calendarDayJson('2026-12-02', summaryJson('a', items: with1), worn: true),
    ]);
    expect(day, DateTime(2026, 12, 8));
  });

  test('a planned day, and a day of another garment, do not count', () async {
    final (day, _) = await read([
      calendarDayJson('2026-12-10', summaryJson('c', items: with1)),
      calendarDayJson('2026-12-09', summaryJson('b', items: without), worn: true),
      calendarDayJson('2026-11-20', summaryJson('a', items: with1), worn: true),
    ]);
    expect(day, DateTime(2026, 11, 20));
  });

  test('never worn: null', () async {
    final (day, _) = await read([]);
    expect(day, isNull);
  });

  test('the calendar cannot be read: null, asked once', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.handlers[P.calendar] = (_) => JsonReply(500, errorBody('INTERNAL'));
    final c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
    await h.session.restore();
    c.listen(lastWornProvider('img-top1'), (_, _) {});
    expect(await c.read(lastWornProvider('img-top1').future), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(h.backend.calls(P.calendar), 1);
  });

  test('60 days up to today are asked for, today by the clock in Tashkent', () async {
    // 21:00 UTC on the 10th is already the 11th in Tashkent.
    final (_, sent) = await read([], now: DateTime.utc(2026, 12, 10, 21));
    expect(sent, hasLength(1));
    expect(sent.single.uri.queryParameters, {'from': '2026-10-12', 'to': '2026-12-11'});
  });
}
