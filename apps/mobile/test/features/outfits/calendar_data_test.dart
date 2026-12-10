import 'dart:convert';

import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/outfits/data/outfits_repository.dart';
import 'package:atlas_mobile/features/outfits/domain/calendar.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';

void main() {
  late SessionHarness h;
  late OutfitsRepository repo;

  setUp(() async {
    h = SessionHarness(stored: pair(1));
    await h.session.restore();
    repo = OutfitsRepository(h.client);
  });

  test('a range is read with dates and its days are mapped, oldest first', () async {
    h.backend.script(P.calendar, [
      JsonReply(
        200,
        calendarJson([
          calendarDayJson('2026-12-09', summaryJson('a', name: 'Dam olish'), worn: true),
          calendarDayJson('2026-12-12', summaryJson('b')),
        ]),
      ),
    ]);
    final days = await repo.calendar(CalendarDate(2026, 12, 1), CalendarDate(2026, 12, 31));
    expect(h.backend.to(P.calendar).single.uri.queryParameters, {'from': '2026-12-01', 'to': '2026-12-31'});
    expect(days.map((d) => (d.date, d.worn, d.outfit.id)), [
      (CalendarDate(2026, 12, 9), true, 'a'),
      (CalendarDate(2026, 12, 12), false, 'b'),
    ]);
    expect(days.first.outfit.name, 'Dam olish');
    expect(days.first.outfit.items.map((i) => i.id), ['top1', 'bottom1', 'shoes1']);
  });

  test('putting an outfit on a day sends its id and worn, and returns the day', () async {
    h.backend.script(P.calendarDay('2026-12-10'), [
      JsonReply(200, {'day': calendarDayJson('2026-12-10', summaryJson('a'), worn: true)}),
    ]);
    final day = await repo.setDay(CalendarDate(2026, 12, 10), outfitId: 'a', worn: true);
    final sent = h.backend.to(P.calendarDay('2026-12-10')).single;
    expect(sent.method, 'PUT');
    expect(jsonDecode(sent.bodyText), {'outfitId': 'a', 'worn': true});
    expect((day.date, day.worn, day.outfit.id), (CalendarDate(2026, 12, 10), true, 'a'));
  });

  test('clearing a day is a DELETE of that date', () async {
    h.backend.script(P.calendarDay('2027-01-05'), [
      JsonReply(200, {'ok': true}),
    ]);
    await repo.clearDay(CalendarDate(2027, 1, 5));
    expect(h.backend.to(P.calendarDay('2027-01-05')).single.method, 'DELETE');
  });

  test('a refusal comes back as an ApiFailure with the server message', () async {
    h.backend.script(P.calendarDay('2026-12-10'), [
      JsonReply(400, {
        'error': 'Avval obrazni saqlang',
        'code': 'VALIDATION_ERROR',
        'details': [
          {'path': 'outfitId', 'message': 'Avval obrazni saqlang'},
        ],
        'requestId': 'r1',
      }),
    ]);
    await expectLater(
      repo.setDay(CalendarDate(2026, 12, 10), outfitId: 'a', worn: false),
      throwsA(isA<ApiFailure>().having((f) => f.userMessage, 'userMessage', 'Avval obrazni saqlang')),
    );
  });
}
