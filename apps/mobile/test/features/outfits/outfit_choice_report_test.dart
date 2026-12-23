import 'dart:convert';

import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai_report/ai_report_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_fixtures.dart';
import 'outfit_pick_test.dart' show Picks;
import 'outfits_screens_test.dart' show OutfitsApp;

/// "Shikoyat qilish" on the generated outfit whose text is the stylist's
/// choice (docs/plan/R4.md): only that card, only while it shows that text;
/// never the engine's text. Saves name the generation's choice (`pickId`).

Finder _key(String k) => find.byKey(Key(k));

const _stylistText = 'Ikkinchi obraz kechki uchrashuvga mosroq.';

/// The Outfits tab, a generation with the choice p1 whose reads answer
/// [picks] in turn (the last one repeats).
Future<OutfitsApp> _generated(WidgetTester tester, {List<FakeReply>? picks, String? pickId = 'p1'}) async {
  final app = OutfitsApp(tester);
  app.h.locator.current = LocationAccess.granted;
  await app.start(at: AtlasRoutes.outfits);
  app.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson(), pickId: pickId))]);
  app.h.backend.script(
    P.pick('p1'),
    picks ?? [JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText))],
  );
  await app.reveal(_key('outfits.generate'));
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

Future<void> _show(WidgetTester tester, String key) =>
    tester.scrollUntilVisible(_key(key), 200, scrollable: find.byType(Scrollable).first);

Map<String, Object?> _body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;

void main() {
  testWidgets('the card with the stylist\'s text offers it; the engine\'s cards do not; sent, the mark stays', (
    tester,
  ) async {
    final app = await _generated(tester);
    await _show(tester, 'candidate.t2.report');
    expect(_key('candidate.t1.report'), findsNothing, reason: 'the engine wrote t1\'s text');
    expect(find.text('Shikoyat qilish'), findsOneWidget);
    app.h.backend.script(P.aiReports, [reportStored(kind: 'outfit_choice')]);
    await app.tap(_key('candidate.t2.report'));
    await app.tap(_key('aiReport.reason.wrong'));
    await app.tap(_key('aiReport.send'));
    expect(_body(app.h.backend.to(P.aiReports).single), {'kind': 'outfit_choice', 'id': 'p1', 'reason': 'wrong'});
    expect(find.text(aiReportSentNotice), findsOneWidget);
    await _show(tester, 'candidate.t2.reported');
    expect(_key('candidate.t2.report'), findsNothing);
  });

  testWidgets('a choice without its own text: the label only, no button anywhere', (tester) async {
    final app = await _generated(tester, picks: [JsonReply(200, pickJson('done', tempId: 't2'))]);
    await _show(tester, 'candidate.t2.chosen');
    await _show(tester, 'candidate.t2.why');
    expect(find.text('Shikoyat qilish'), findsNothing);
    expect(app.h.backend.calls(P.pick('p1')), 1);
  });

  testWidgets('the sheet covers the whole app: the tab bar under its scrim takes no tap', (tester) async {
    final app = await _generated(tester);
    await _show(tester, 'candidate.t2.report');
    await app.tap(_key('candidate.t2.report'));
    expect(_key('aiReport.sheet'), findsOneWidget);
    final wardrobe = find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Garderob'));
    await tester.tapAt(tester.getCenter(wardrobe));
    await app.settle();
    expect(
      app.router.routerDelegate.currentConfiguration.uri.path,
      AtlasRoutes.outfits,
      reason: 'the tab did not change',
    );
    expect(app.h.backend.to(P.aiReports), isEmpty);
  });

  testWidgets('a generation without a choice: no button', (tester) async {
    await _generated(tester, pickId: null);
    await _show(tester, 'candidate.t2.why');
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('the outfit was saved before the choice arrived: it keeps the engine\'s text and offers nothing', (
    tester,
  ) async {
    final app = await _generated(
      tester,
      picks: [
        JsonReply(200, pickJson('pending')),
        JsonReply(200, pickJson('done', tempId: 't2', explanation: _stylistText)),
      ],
    );
    expect(app.h.backend.calls(P.pick('p1')), 1);
    await _show(tester, 'candidate.t2.save');
    await app.tap(_key('candidate.t2.save'));
    await tester.pump(const Duration(seconds: 2));
    await app.settle();
    expect(app.h.backend.calls(P.pick('p1')), 2);
    await _show(tester, 'candidate.t2.chosen');
    expect(tester.widget<Text>(_key('candidate.t2.explanation')).data, isNot(_stylistText));
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('the choice is gone (NOT_FOUND, a day old): the button goes, the outfits stay', (tester) async {
    final app = await _generated(tester);
    app.h.backend.script(P.aiReports, [reportGone()]);
    await _show(tester, 'candidate.t2.report');
    await app.tap(_key('candidate.t2.report'));
    await app.tap(_key('aiReport.reason.offensive'));
    await app.tap(_key('aiReport.send'));
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(_key('candidate.t2.report'), findsNothing);
    expect(_key('candidate.t2.reported'), findsNothing);
    expect(tester.widget<Text>(_key('candidate.t2.explanation')).data, _stylistText);
  });

  testWidgets('saving a generated outfit names the generation\'s choice', (tester) async {
    final app = await _generated(tester);
    await _show(tester, 'candidate.t2.save');
    await app.tap(_key('candidate.t2.save'));
    final save = app.h.backend.to(P.outfits).where((r) => r.method == 'POST').single;
    expect(_body(save)['pickId'], 'p1');
    expect(_body(save)['explanation'], _stylistText, reason: 'the text the server checks against the choice');
  });

  group('the controller', () {
    testWidgets('every save and every feedback that stores an outfit sends pickId; none without a choice', (
      tester,
    ) async {
      final p = Picks(tester);
      await p.start();
      await p.run(p.ctl.save('t1'));
      await p.run(p.ctl.feedback('t2', OutfitFeedback.liked));
      final posts = p.h.backend.to(P.outfits).where((r) => r.method == 'POST').toList();
      expect(posts, hasLength(2));
      expect([for (final r in posts) _body(r)['pickId']], ['p1', 'p1']);
      p.end();
    });

    testWidgets('a generation without a choice sends no pickId', (tester) async {
      final p = Picks(tester);
      p.h.backend.script(P.generate, [JsonReply(200, generateJson(weatherUsed: weatherUsedJson()))]);
      await p.start();
      await p.run(p.ctl.save('t1'));
      final post = p.h.backend.to(P.outfits).where((r) => r.method == 'POST').single;
      expect(_body(post).containsKey('pickId'), isFalse);
      p.end();
    });

    testWidgets('reported and gone choices are kept by pick id, once each; the outfits stay', (tester) async {
      final p = Picks(tester);
      await p.start();
      final before = p.state;
      p.ctl
        ..choiceReported('p1')
        ..choiceReported('p1')
        ..choiceGone('p9');
      expect(p.state.reportedChoices, {'p1'});
      expect(p.state.goneChoices, {'p9'});
      expect(p.state.result, before.result, reason: 'the outfits are untouched');
      p.end();
    });
  });
}
