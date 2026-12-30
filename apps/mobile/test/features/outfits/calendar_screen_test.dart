import 'dart:convert';

import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/home/home_harness.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';

/// 10 December 2026, 10:00 in Tashkent (a Thursday).
final morning = DateTime.utc(2026, 12, 10, 5);

/// The Kalendar tab against a fake server that keeps the days it is sent.
class CalendarServer {
  CalendarServer({Map<String, (String, bool)>? days, this.saved = const ['o1', 'o2']})
    : days = days ?? {'2026-12-09': ('o1', true)};

  /// Date → (outfit id, worn).
  final Map<String, (String, bool)> days;
  final List<String> saved;
  FakeReply? failWrites;
  FakeReply? failReads;

  Map<String, Object?> outfit(String id) => summaryJson(id, name: id == 'o1' ? 'Dam olish' : 'Ofis kuni');

  void install(SessionHarness h) {
    h.backend.handlers[P.outfits] = (r) => JsonReply(200, listJson([for (final id in saved) outfit(id)]));
    h.backend.handlers[P.calendar] = (r) {
      if (failReads case final f?) return f;
      final from = r.uri.queryParameters['from']!;
      final to = r.uri.queryParameters['to']!;
      final shown = days.keys.where((d) => d.compareTo(from) >= 0 && d.compareTo(to) <= 0).toList()..sort();
      return JsonReply(
        200,
        calendarJson([for (final d in shown) calendarDayJson(d, outfit(days[d]!.$1), worn: days[d]!.$2)]),
      );
    };
    for (var d = DateTime.utc(2026, 11, 1); d.isBefore(DateTime.utc(2027, 3, 1)); d = d.add(const Duration(days: 1))) {
      final date = d.toIso8601String().substring(0, 10);
      h.backend.handlers[P.calendarDay(date)] = (r) {
        if (failWrites case final f?) return f;
        if (r.method == 'DELETE') {
          days.remove(date);
          return JsonReply(200, {'ok': true});
        }
        final body = jsonDecode(r.bodyText) as Map<String, Object?>;
        days[date] = (body['outfitId']! as String, body['worn']! as bool);
        return JsonReply(200, {'day': calendarDayJson(date, outfit(days[date]!.$1), worn: days[date]!.$2)});
      };
    }
  }
}

Future<(SessionHarness, ProviderContainer)> openCalendar(WidgetTester tester, CalendarServer server) async {
  final (h, c) = await pumpHome(
    tester,
    before: server.install,
    overrides: [calendarClockProvider.overrideWithValue(() => morning)],
  );
  c.read(routerProvider).go(AtlasRoutes.outfits);
  await settle(tester);
  final tab = find.byKey(const Key('outfits.tab.calendar'));
  await tester.ensureVisible(tab); // with large text the tabs scroll sideways
  await tester.pump();
  await tester.tap(tab);
  await settle(tester);
  return (h, c);
}

Future<void> tapDay(WidgetTester tester, String date) async {
  final day = find.byKey(Key('calendar.day.$date'));
  await tester.ensureVisible(day);
  await tester.pump();
  await tester.tap(day);
  await settle(tester);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

List<List<Object?>> writes(SessionHarness h) => [
  for (final r in h.backend.sent.where((r) => r.uri.path.startsWith('${P.calendar}/')))
    [r.method, r.uri.pathSegments.last, if (r.bodyText.isNotEmpty) jsonDecode(r.bodyText)],
];

void main() {
  setUpAll(loadAppFonts);

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: four tabs readable, the month and the day sheet whole, taps ≥ 48 pt', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openCalendar(tester, CalendarServer(days: {'2026-12-10': ('o1', true), '2026-12-09': ('o2', false)}));

      // The tabs: one size for all, none cut or shrunk (they scroll sideways).
      final sizes = <double?>{};
      for (final t in OutfitsTab.values) {
        final tab = find.byKey(Key('outfits.tab.${t.name}'));
        expect(tester.getSize(tab).height, greaterThanOrEqualTo(48), reason: t.name);
        final label = tester.renderObject<RenderParagraph>(find.descendant(of: tab, matching: find.byType(RichText)));
        expect(label.didExceedMaxLines, isFalse, reason: t.name);
        expect(label.size.width, lessThanOrEqualTo(tester.getSize(tab).width), reason: t.name);
        sizes.add(tester.widget<Text>(find.descendant(of: tab, matching: find.byType(Text))).style?.fontSize);
      }
      expect(sizes, hasLength(1));
      expect(sizes.single, 14);

      // Every day of the month is a target of at least 48 pt, inside the screen.
      for (var d = 1; d <= 31; d++) {
        final cell = find.byKey(Key('calendar.day.2026-12-${d.toString().padLeft(2, '0')}'));
        await tester.ensureVisible(cell);
        await tester.pump();
        final r = tester.getRect(cell);
        expect(r.height, greaterThanOrEqualTo(48), reason: 'day $d');
        expect(r.left, greaterThanOrEqualTo(0), reason: 'day $d');
        expect(r.right, lessThanOrEqualTo(w), reason: 'day $d');
      }
      final title = tester.renderObject<RenderParagraph>(find.text('Dekabr 2026'));
      expect(title.didExceedMaxLines, isFalse);

      // Today's sheet: the outfit, "Kiyildi" with its undo, change and remove.
      await tapDay(tester, '2026-12-10');
      for (final k in [
        'calendar.sheet.outfit',
        'calendar.sheet.unworn',
        'calendar.sheet.change',
        'calendar.sheet.remove',
      ]) {
        final f = find.byKey(Key(k));
        await tester.ensureVisible(f);
        await tester.pump();
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: k);
        expect(tester.getRect(f).bottom, lessThanOrEqualTo(h), reason: k);
      }
      final sheet = find.byKey(const Key('calendar.sheet.2026-12-10'));
      for (final e in find.descendant(of: sheet, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"${p.text.toPlainText()}": no word split',
        );
      }
    });
  }

  testWidgets('the month opens on the Tashkent month: today ringed, a worn day ticked; months move', (tester) async {
    final (h, _) = await openCalendar(tester, CalendarServer());
    expect(find.text('Dekabr 2026'), findsOneWidget);
    expect(h.backend.to(P.calendar).single.uri.queryParameters, {'from': '2026-12-01', 'to': '2026-12-31'});
    expect(find.byKey(const Key('calendar.worn.2026-12-09')), findsOneWidget);
    expect(find.bySemanticsLabel('Payshanba, 10-dekabr, bugun'), findsOneWidget);
    expect(find.bySemanticsLabel('Chorshanba, 9-dekabr, Dam olish, kiyildi'), findsOneWidget);

    await tapKey(tester, 'calendar.previous');
    expect(find.text('Noyabr 2026'), findsOneWidget);
    await tapKey(tester, 'calendar.next');
    await tapKey(tester, 'calendar.next');
    await tapKey(tester, 'calendar.next');
    expect(find.text('Fevral 2027'), findsOneWidget);
    // 10 December + 60 days is 8 February: no month after it.
    await tapKey(tester, 'calendar.next');
    expect(find.text('Fevral 2027'), findsOneWidget);
    expect(h.backend.to(P.calendar).last.uri.queryParameters, {'from': '2027-02-01', 'to': '2027-02-28'});
  });

  testWidgets('an empty later day: "Obraz tanlash" lists the saved outfits; the chosen one is planned', (tester) async {
    final server = CalendarServer();
    final (h, _) = await openCalendar(tester, server);
    await tapDay(tester, '2026-12-12');
    expect(find.text('Shanba, 12-dekabr'), findsOneWidget);
    expect(find.byKey(const Key('calendar.sheet.worn')), findsNothing); // not "Kiydim" ahead of time
    await tapKey(tester, 'calendar.sheet.choose');
    expect(find.byKey(const Key('calendar.picker.o1')), findsOneWidget);
    expect(find.byKey(const Key('calendar.picker.o2')), findsOneWidget);
    await tapKey(tester, 'calendar.picker.o2');
    expect(writes(h), [
      [
        'PUT',
        '2026-12-12',
        {'outfitId': 'o2', 'worn': false},
      ],
    ]);
    // The sheet shows the day's outfit; the grid has it too.
    expect(find.byKey(const Key('calendar.sheet.outfit')), findsOneWidget);
    expect(find.bySemanticsLabel('Shanba, 12-dekabr, Ofis kuni, rejalashtirilgan'), findsOneWidget);
  });

  testWidgets('many saved outfits: the picker builds only the tiles in view; the last one can be chosen', (
    tester,
  ) async {
    final server = CalendarServer(saved: [for (var i = 0; i < 50; i++) 'o$i']);
    final (h, _) = await openCalendar(tester, server);
    await tapDay(tester, '2026-12-12');
    await tapKey(tester, 'calendar.sheet.choose');
    expect(find.byKey(const Key('calendar.picker.o0')), findsOneWidget);
    final built = find
        .byWidgetPredicate((w) => '${w.key}'.contains('calendar.picker.o'), skipOffstage: false)
        .evaluate()
        .length;
    expect(built, lessThan(25), reason: 'every saved outfit was built, not only those in view');
    await tester.scrollUntilVisible(
      find.byKey(const Key('calendar.picker.o49')),
      300,
      scrollable: find.descendant(
        of: find.byKey(const Key('calendar.sheet.2026-12-12')),
        matching: find.byType(Scrollable),
      ),
    );
    await tapKey(tester, 'calendar.picker.o49');
    expect(writes(h).single[2], {'outfitId': 'o49', 'worn': false});
  });

  testWidgets('many saved outfits: a refused choice says why in view, wherever the list was scrolled, announced', (
    tester,
  ) async {
    final server = CalendarServer(saved: [for (var i = 0; i < 50; i++) 'o$i'])
      ..failWrites = JsonReply(503, {
        'error': 'Xizmat vaqtincha ishlamayapti',
        'code': 'SERVICE_UNAVAILABLE',
        'requestId': 'r',
      });
    await openCalendar(tester, server);
    await tapDay(tester, '2026-12-12');
    await tapKey(tester, 'calendar.sheet.choose');
    final sheet = find.byKey(const Key('calendar.sheet.2026-12-12'));
    final view = tester.getRect(find.byType(Scaffold).first);
    final error = find.byKey(const Key('calendar.sheet.error'));
    for (final id in ['o0', 'o30']) {
      await tester.scrollUntilVisible(
        find.byKey(Key('calendar.picker.$id')),
        300,
        scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
      );
      await tapKey(tester, 'calendar.picker.$id');
      expect(error, findsOneWidget, reason: 'after choosing $id the reason is not on screen');
      final at = tester.getRect(error);
      expect(view.contains(at.topLeft) && view.contains(at.bottomRight), isTrue, reason: 'choosing $id: $at');
      expect(
        find.ancestor(
          of: error,
          matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
        ),
        findsOneWidget,
      );
    }
    expect(find.text('Xizmat vaqtincha ishlamayapti'), findsOneWidget);
    expect(sheet, findsOneWidget, reason: 'the sheet stays open on a refused choice');
  });

  testWidgets('today: "Kiydim" marks it worn, "Bekor qilish" takes it back and the plan stays', (tester) async {
    final server = CalendarServer(days: {'2026-12-10': ('o1', false)});
    final (h, _) = await openCalendar(tester, server);
    await tapDay(tester, '2026-12-10');
    expect(find.text('Bugun, 10-dekabr'), findsOneWidget);
    await tapKey(tester, 'calendar.sheet.worn');
    expect(find.byKey(const Key('calendar.sheet.wornMark')), findsOneWidget);
    expect(find.byKey(const Key('calendar.worn.2026-12-10')), findsOneWidget);
    await tapKey(tester, 'calendar.sheet.unworn');
    expect(find.byKey(const Key('calendar.sheet.worn')), findsOneWidget);
    expect(writes(h), [
      [
        'PUT',
        '2026-12-10',
        {'outfitId': 'o1', 'worn': true},
      ],
      [
        'PUT',
        '2026-12-10',
        {'outfitId': 'o1', 'worn': false},
      ],
    ]);
    expect(server.days['2026-12-10'], ('o1', false));
  });

  testWidgets('a past day is filled only as worn; a planned day can be removed', (tester) async {
    final server = CalendarServer(days: {'2026-12-20': ('o1', false)});
    final (h, _) = await openCalendar(tester, server);
    await tapDay(tester, '2026-12-05');
    expect(find.textContaining('kiyilgan deb belgilanadi'), findsOneWidget);
    await tapKey(tester, 'calendar.sheet.choose');
    await tapKey(tester, 'calendar.picker.o1');
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await settle(tester);
    await tapDay(tester, '2026-12-20');
    await tapKey(tester, 'calendar.sheet.remove');
    expect(writes(h), [
      [
        'PUT',
        '2026-12-05',
        {'outfitId': 'o1', 'worn': true},
      ],
      ['DELETE', '2026-12-20'],
    ]);
    expect(find.byKey(const Key('calendar.sheet.choose')), findsOneWidget);
    expect(server.days.keys, ['2026-12-05']);
  });

  testWidgets('a day more than 30 days back opens read-only', (tester) async {
    final (h, _) = await openCalendar(tester, CalendarServer(days: {'2026-11-02': ('o1', true)}));
    await tapKey(tester, 'calendar.previous');
    await tapDay(tester, '2026-11-02');
    expect(find.byKey(const Key('calendar.sheet.outfit')), findsOneWidget);
    expect(find.byKey(const Key('calendar.sheet.readOnly')), findsOneWidget);
    expect(find.byKey(const Key('calendar.sheet.remove')), findsNothing);
    expect(find.byKey(const Key('calendar.sheet.change')), findsNothing);
    expect(find.byKey(const Key('calendar.sheet.unworn')), findsNothing);
    expect(writes(h), isEmpty);
  });

  testWidgets('no saved outfits: the picker says to save one first and leads to "Tavsiya"', (tester) async {
    final (_, c) = await openCalendar(tester, CalendarServer(saved: const []));
    await tapDay(tester, '2026-12-11');
    await tapKey(tester, 'calendar.sheet.choose');
    expect(find.byKey(const Key('calendar.picker.empty')), findsOneWidget);
    await tapKey(tester, 'calendar.picker.suggest');
    expect(c.read(outfitsTabProvider), OutfitsTab.suggest);
    expect(find.byKey(const Key('calendar.sheet.2026-12-11')), findsNothing);
  });

  testWidgets('a refused change says why in the sheet and the day keeps its outfit', (tester) async {
    final server = CalendarServer(days: {'2026-12-11': ('o1', false)})
      ..failWrites = JsonReply(503, {
        'error': 'Xizmat vaqtincha ishlamayapti',
        'code': 'SERVICE_UNAVAILABLE',
        'requestId': 'r',
      });
    await openCalendar(tester, server);
    await tapDay(tester, '2026-12-11');
    await tapKey(tester, 'calendar.sheet.remove');
    expect(find.byKey(const Key('calendar.sheet.error')), findsOneWidget);
    expect(find.byKey(const Key('calendar.sheet.outfit')), findsOneWidget);
    expect(server.days.keys, ['2026-12-11']);
  });

  testWidgets('the calendar made Premium-only (B11): a 403 PREMIUM_REQUIRED says so, without a retry', (tester) async {
    final server = CalendarServer()..failReads = JsonReply(403, errorBody('PREMIUM_REQUIRED'));
    final (h, _) = await openCalendar(tester, server);
    expect(find.byType(PremiumStateView), findsOneWidget);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(find.byType(ErrorStateView), findsNothing);
    expect(find.textContaining('Qayta'), findsNothing);
    final reads = h.backend.calls(P.calendar);
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(h.backend.calls(P.calendar), reads, reason: 'never retried on its own');
  });

  testWidgets('a change refused as Premium-only says so in the sheet, in the app\'s words', (tester) async {
    final server = CalendarServer(days: {'2026-12-10': ('o1', false)})
      ..failWrites = JsonReply(403, errorBody('PREMIUM_REQUIRED', error: 'Backend matni'));
    final (h, _) = await openCalendar(tester, server);
    await tapDay(tester, '2026-12-10');
    await tapKey(tester, 'calendar.sheet.worn'); // a PUT: setCalendarDay
    expect(
      tester.widget<Text>(find.byKey(const Key('calendar.sheet.error'))).data,
      'Bu imkoniyat Premium obunada mavjud.',
    );
    expect(writes(h).single.first, 'PUT');
    expect(server.days['2026-12-10'], ('o1', false));
  });

  testWidgets('offline: the shared offline state, and its retry reads the month', (tester) async {
    final server = CalendarServer()..failReads = TransportFailure(DioExceptionType.connectionError);
    final (h, _) = await openCalendar(tester, server);
    expect(find.text('Dekabr 2026'), findsNothing);
    server.failReads = null;
    await tester.tap(find.textContaining('Qayta'));
    await settle(tester);
    expect(find.text('Dekabr 2026'), findsOneWidget);
    expect(h.backend.calls(P.calendar), greaterThanOrEqualTo(2));
  });
}
