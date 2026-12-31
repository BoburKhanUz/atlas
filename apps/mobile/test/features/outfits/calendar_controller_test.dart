import 'dart:convert';

import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/outfits/domain/calendar.dart';
import 'package:atlas_mobile/features/outfits/presentation/calendar_controller.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';
import 'outfits_data_test.dart' show summary;

/// 10 December 2026, 10:00 in Tashkent.
final morning = DateTime.utc(2026, 12, 10, 5);

class Cal {
  Cal({DateTime? now}) : now = now ?? morning {
    c = ProviderContainer(overrides: [...appOverrides(h), calendarClockProvider.overrideWithValue(() => this.now)]);
    addTearDown(c.dispose);
    h.backend.handlers[P.calendar] = (r) => reads[r.uri.queryParameters['from']] ?? JsonReply(200, calendarJson([]));
    for (final d in ['2026-11-30', '2026-12-09', '2026-12-10', '2026-12-11', '2027-02-08']) {
      h.backend.handlers[P.calendarDay(d)] = (r) => r.method == 'DELETE'
          ? deleteReply
          : putReply ??
                JsonReply(200, {
                  'day': calendarDayJson(
                    d,
                    summaryJson((jsonDecode(r.bodyText) as Map)['outfitId'] as String),
                    worn: (jsonDecode(r.bodyText) as Map)['worn'] as bool,
                  ),
                });
    }
  }

  DateTime now;
  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;

  /// The reply per month, keyed by its first day.
  final reads = <String, FakeReply>{};
  FakeReply? putReply;
  FakeReply deleteReply = JsonReply(200, {'ok': true});

  CalendarController get ctl => c.read(calendarControllerProvider.notifier);
  CalendarState get state => c.read(calendarControllerProvider);

  List<List<Object?>> get writes => [
    for (final r in h.backend.sent.where((r) => r.uri.path.startsWith('${P.calendar}/')))
      [r.method, r.uri.pathSegments.last, if (r.bodyText.isNotEmpty) jsonDecode(r.bodyText)],
  ];

  Future<void> open() async {
    await h.session.restore();
    c.listen(calendarControllerProvider, (_, _) {});
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
  }
}

Map<String, Object?> month(List<Map<String, Object?>> days) => calendarJson(days);

void main() {
  test('opens on the Tashkent month and reads all of it', () async {
    final cal = Cal()
      ..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-09', summaryJson('a'), worn: true)]));
    await cal.open();
    expect(cal.h.backend.to(P.calendar).single.uri.queryParameters, {'from': '2026-12-01', 'to': '2026-12-31'});
    expect(cal.state.status, CalendarStatus.ready);
    expect(cal.state.today, CalendarDate(2026, 12, 10));
    expect(cal.state.days.keys, [CalendarDate(2026, 12, 9)]);
    expect(cal.state.days[CalendarDate(2026, 12, 9)]!.worn, isTrue);
  });

  test('at 19:30 UTC on the last day of a month the calendar opens on the next month', () async {
    final cal = Cal(now: DateTime.utc(2026, 11, 30, 19, 30));
    await cal.open();
    expect(cal.state.today, CalendarDate(2026, 12, 1));
    expect(cal.h.backend.to(P.calendar).single.uri.queryParameters['from'], '2026-12-01');
  });

  test('moves back without limit and forward to the month of the last plannable day', () async {
    final cal = Cal();
    await cal.open();
    cal.ctl.previousMonth();
    await cal.settle();
    expect(cal.state.month, CalendarDate(2026, 11, 1));
    expect(cal.h.backend.to(P.calendar).last.uri.queryParameters, {'from': '2026-11-01', 'to': '2026-11-30'});
    for (var i = 0; i < 5; i++) {
      cal.ctl.nextMonth();
      await cal.settle();
    }
    // 10 Dec + 60 days = 8 Feb: February is the last month.
    expect(cal.state.month, CalendarDate(2027, 2, 1));
    expect(cal.state.canGoForward, isFalse);
    expect(cal.h.backend.to(P.calendar).last.uri.queryParameters, {'from': '2027-02-01', 'to': '2027-02-28'});
  });

  test('opened for a day: read again once after midnight and after a failure, else shown as it is', () async {
    final cal = Cal();
    await cal.open();
    CalendarDate day(int d) => CalendarDate(2026, 12, d);
    expect(cal.ctl.openMonthOf(day(9)), CalendarStatus.ready);
    expect(cal.h.backend.calls(P.calendar), 1);

    cal.now = morning.add(const Duration(days: 1));
    expect(cal.ctl.openMonthOf(day(11)), CalendarStatus.loading);
    cal.reads['2026-12-01'] = JsonReply(500, errorBody('INTERNAL_ERROR'));
    await cal.settle();
    expect(cal.state.today, day(11));
    expect(cal.ctl.openMonthOf(day(11)), CalendarStatus.failed, reason: 'one read per request');

    cal.reads.clear();
    expect(cal.ctl.openMonthOf(day(11)), CalendarStatus.loading);
    await cal.settle();
    expect(cal.ctl.openMonthOf(day(11)), CalendarStatus.ready);
  });

  test('a day waiting for its month is let go on another tab', () {
    final c = Cal().c;
    c.read(calendarDayProvider.notifier).open(CalendarDate(2026, 12, 9));
    c.read(outfitsTabProvider.notifier).show(OutfitsTab.calendar);
    expect(c.read(calendarDayProvider), isNotNull);
    c.read(outfitsTabProvider.notifier).show(OutfitsTab.saved);
    expect(c.read(calendarDayProvider), isNull);
  });

  test('a slow read of a month left behind never replaces the month on screen', () async {
    final cal = Cal();
    final gate = Gate();
    await cal.open();
    cal.h.backend.handlers[P.calendar] = (r) async {
      if (r.uri.queryParameters['from'] == '2026-11-01') {
        await gate.future;
        return JsonReply(200, month([calendarDayJson('2026-11-30', summaryJson('old'), worn: true)]));
      }
      return JsonReply(200, month([calendarDayJson('2026-12-11', summaryJson('new'))]));
    };
    cal.ctl.previousMonth();
    await cal.settle();
    cal.ctl.nextMonth();
    await cal.settle();
    gate.open();
    await cal.settle();
    expect(cal.state.month, CalendarDate(2026, 12, 1));
    expect(cal.state.days.keys, [CalendarDate(2026, 12, 11)]);
  });

  group('choosing an outfit', () {
    test('a later day gets a plan, a past day a worn outfit, today keeps its mark', () async {
      final cal = Cal()
        ..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-10', summaryJson('a'), worn: true)]));
      await cal.open();
      expect(await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('b')), isNull);
      expect(await cal.ctl.choose(CalendarDate(2026, 12, 9), summary('b')), isNull);
      expect(await cal.ctl.choose(CalendarDate(2026, 12, 10), summary('c')), isNull);
      expect(cal.writes, [
        [
          'PUT',
          '2026-12-11',
          {'outfitId': 'b', 'worn': false},
        ],
        [
          'PUT',
          '2026-12-09',
          {'outfitId': 'b', 'worn': true},
        ],
        [
          'PUT',
          '2026-12-10',
          {'outfitId': 'c', 'worn': true},
        ],
      ]);
      expect(cal.state.days[CalendarDate(2026, 12, 10)]!.outfit.id, 'c');
      expect(cal.state.days[CalendarDate(2026, 12, 11)]!.worn, isFalse);
    });

    test('a day outside the windows sends nothing', () async {
      final cal = Cal();
      await cal.open();
      cal.ctl.previousMonth();
      await cal.settle();
      expect(await cal.ctl.choose(CalendarDate(2026, 11, 9), summary('b')), isNull); // 31 days back
      expect(cal.writes, isEmpty);
    });

    test('a refusal is returned and the day keeps what it had', () async {
      final cal = Cal()..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-11', summaryJson('a'))]));
      await cal.open();
      cal.putReply = JsonReply(400, {
        'error': 'Avval obrazni saqlang',
        'code': 'VALIDATION_ERROR',
        'details': [
          {'path': 'outfitId', 'message': 'Avval obrazni saqlang'},
        ],
        'requestId': 'r1',
      });
      final f = await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('b'));
      expect(f?.userMessage, 'Avval obrazni saqlang');
      expect(cal.state.days[CalendarDate(2026, 12, 11)]!.outfit.id, 'a');
      expect(cal.state.busy, isNull);
    });

    test('an outfit deleted elsewhere (404): the month is read again', () async {
      final cal = Cal()..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-11', summaryJson('a'))]));
      await cal.open();
      cal.putReply = JsonReply(404, {'error': 'Topilmadi', 'code': 'NOT_FOUND', 'requestId': 'r1'});
      cal.reads['2026-12-01'] = JsonReply(200, month([]));
      expect(await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('gone')), isA<ApiHttpFailure>());
      await cal.settle();
      expect(cal.h.backend.calls(P.calendar), 2);
      expect(cal.state.days, isEmpty);
    });

    test('one change at a time: a second tap while one runs sends nothing', () async {
      final cal = Cal();
      await cal.open();
      final gate = Gate();
      cal.h.backend.gates[P.calendarDay('2026-12-11')] = gate;
      final first = cal.ctl.choose(CalendarDate(2026, 12, 11), summary('a'));
      await pumpEventQueue();
      expect(cal.state.busy, CalendarDate(2026, 12, 11));
      expect(await cal.ctl.choose(CalendarDate(2026, 12, 10), summary('b')), isNull);
      gate.open();
      await first;
      expect(cal.writes.map((w) => w[1]), ['2026-12-11']);
    });
  });

  group('"Kiydim"', () {
    test('today: marked worn, and the mark taken back keeps the plan', () async {
      final cal = Cal()..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-10', summaryJson('a'))]));
      await cal.open();
      await cal.ctl.setWorn(CalendarDate(2026, 12, 10), worn: true);
      expect(cal.state.days[CalendarDate(2026, 12, 10)]!.worn, isTrue);
      await cal.ctl.setWorn(CalendarDate(2026, 12, 10), worn: false);
      expect(cal.writes, [
        [
          'PUT',
          '2026-12-10',
          {'outfitId': 'a', 'worn': true},
        ],
        [
          'PUT',
          '2026-12-10',
          {'outfitId': 'a', 'worn': false},
        ],
      ]);
      expect(cal.state.days[CalendarDate(2026, 12, 10)]!.worn, isFalse);
    });

    test('a past day only holds a worn outfit: taking the mark back clears it', () async {
      final cal = Cal()
        ..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-09', summaryJson('a'), worn: true)]));
      await cal.open();
      await cal.ctl.setWorn(CalendarDate(2026, 12, 9), worn: false);
      expect(cal.writes, [
        ['DELETE', '2026-12-09'],
      ]);
      expect(cal.state.days, isEmpty);
    });
  });

  test('the morning reminder is told of every change, and of none that failed', () async {
    final cal = Cal()
      ..reads['2026-12-01'] = JsonReply(
        200,
        month([
          calendarDayJson('2026-12-10', summaryJson('a')),
          calendarDayJson('2026-12-09', summaryJson('a'), worn: true),
        ]),
      );
    await cal.open();
    int told() => cal.c.read(calendarChangesProvider);
    expect(told(), 0);
    await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('b'));
    expect(told(), 1);
    await cal.ctl.setWorn(CalendarDate(2026, 12, 10), worn: true);
    expect(told(), 2);
    await cal.ctl.clear(CalendarDate(2026, 12, 11));
    expect(told(), 3);
    await cal.ctl.setWorn(CalendarDate(2026, 12, 9), worn: false); // a past day: cleared
    expect(told(), 4);

    // Outside the windows, refused or offline: nothing changed.
    await cal.ctl.choose(CalendarDate(2027, 3, 1), summary('b'));
    cal.putReply = JsonReply(400, {'error': 'Xato', 'code': 'VALIDATION_ERROR', 'requestId': 'r1'});
    await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('b'));
    cal.putReply = TransportFailure(DioExceptionType.connectionError);
    await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('b'));
    expect(told(), 4);

    // The outfit was deleted elsewhere: gone from its days.
    cal.putReply = JsonReply(404, {'error': 'Topilmadi', 'code': 'NOT_FOUND', 'requestId': 'r1'});
    await cal.ctl.choose(CalendarDate(2026, 12, 11), summary('gone'));
    expect(told(), 5);
  });

  test('a change the server takes after the calendar was closed is still told to the morning reminder', () async {
    final cal = Cal();
    await cal.h.session.restore();
    final sub = cal.c.listen(calendarControllerProvider, (_, _) {});
    await cal.settle();
    final gate = Gate();
    cal.h.backend.gates[P.calendarDay('2026-12-11')] = gate;
    final sent = cal.ctl.choose(CalendarDate(2026, 12, 11), summary('a'));
    await pumpEventQueue();
    sub.close();
    await cal.settle();
    expect(cal.c.exists(calendarControllerProvider), isFalse, reason: 'closed');
    gate.open();
    await sent;
    expect(cal.writes, hasLength(1));
    expect(cal.c.read(calendarChangesProvider), 1);
  });

  test('removing an outfit clears the day; offline it stays and says why', () async {
    final cal = Cal()..reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-11', summaryJson('a'))]));
    await cal.open();
    cal.deleteReply = TransportFailure(DioExceptionType.connectionError);
    expect(await cal.ctl.clear(CalendarDate(2026, 12, 11)), isA<ApiFailure>());
    expect(cal.state.days.keys, [CalendarDate(2026, 12, 11)]);
    cal.deleteReply = JsonReply(200, {'ok': true});
    expect(await cal.ctl.clear(CalendarDate(2026, 12, 11)), isNull);
    expect(cal.state.days, isEmpty);
  });

  test('a failed first read is a failed state with a retry; a failed re-read keeps the days', () async {
    final cal = Cal()
      ..reads['2026-12-01'] = JsonReply(500, {'error': 'Xato', 'code': 'INTERNAL_ERROR', 'requestId': 'r'});
    await cal.open();
    expect(cal.state.status, CalendarStatus.failed);
    cal.reads['2026-12-01'] = JsonReply(200, month([calendarDayJson('2026-12-11', summaryJson('a'))]));
    await cal.ctl.refresh();
    expect(cal.state.status, CalendarStatus.ready);
    cal.reads['2026-12-01'] = JsonReply(500, {'error': 'Xato', 'code': 'INTERNAL_ERROR', 'requestId': 'r'});
    await cal.ctl.refresh();
    expect(cal.state.status, CalendarStatus.ready);
    expect(cal.state.failure, isNotNull);
    expect(cal.state.days.keys, [CalendarDate(2026, 12, 11)]);
  });

  test('today moves on at the Tashkent midnight while the calendar stays open', () async {
    final cal = Cal(now: DateTime.utc(2026, 12, 10, 18, 50));
    await cal.open();
    cal.now = DateTime.utc(2026, 12, 10, 19, 10); // 00:10 on 11 December in Tashkent
    // Yesterday (10 Dec) is now a past day: choosing marks it worn.
    await cal.ctl.choose(CalendarDate(2026, 12, 10), summary('a'));
    expect(cal.writes.single[2], {'outfitId': 'a', 'worn': true});
    expect(cal.state.today, CalendarDate(2026, 12, 11));
  });
}
