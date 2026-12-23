import 'dart:convert';

import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai_report/ai_report_fixtures.dart';
import '../../support/fake_session.dart';
import 'chat_controller_test.dart' show Chat;
import 'stylist_fixtures.dart';
import 'stylist_screens_test.dart' show StylistApp;

/// "Shikoyat qilish" under the stylist's answers (docs/plan/R4.md): on every
/// answer the server stored, never on the user's own messages, the typing
/// bubble or a failed message; the mark after a report, kept on reloads.

Finder _key(String k) => find.byKey(Key(k));

void main() {
  testWidgets('every stored answer offers it; the user\'s messages, typing and a failed message do not', (
    tester,
  ) async {
    final app = StylistApp(tester)..acceptAs = 'answering';
    app.c1.add(messageJson('u0', 'user', 'Oldingisi', state: 'failed', createdAt: '2026-10-05T10:02:00.000Z'));
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    expect(_key('chat.answer.m1.report'), findsOneWidget);
    expect(find.text('Shikoyat qilish'), findsOneWidget, reason: 'only under the one answer');
    await app.type('Bugun nima kiyay?');
    await app.tap(_key('chat.send'));
    expect(_key('chat.typing'), findsOneWidget);
    expect(find.text('Shikoyat qilish'), findsOneWidget, reason: 'the typing bubble has none');
    app.answerAll();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Ko‘k shim va oq ko‘ylak mos keladi.'), findsOneWidget);
    expect(_key('chat.answer.a-u1.report'), findsOneWidget, reason: 'the new answer too');
    expect(find.text('Shikoyat qilish'), findsNWidgets(2));
  });

  testWidgets('reported: the mark replaces the button and stays when the conversation is read again', (tester) async {
    final app = StylistApp(tester);
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    app.h.backend.handlers[P.aiReports] = (r) {
      // The server stores it: the next reads say so.
      app.c1[1]['reported'] = true;
      return reportStored();
    };
    await app.tap(_key('chat.answer.m1.report'));
    await app.tap(_key('aiReport.reason.offensive'));
    await app.tap(_key('aiReport.send'));
    expect(jsonDecode(app.h.backend.to(P.aiReports).single.bodyText), {
      'kind': 'stylist_answer',
      'id': 'm1',
      'reason': 'offensive',
    });
    expect(find.text(aiReportSentNotice), findsOneWidget);
    expect(_key('chat.answer.m1.report'), findsNothing);
    expect(_key('chat.answer.m1.reported'), findsOneWidget);
    await app.tap(_key('chat.refresh'));
    expect(_key('chat.answer.m1.reported'), findsOneWidget, reason: 'the server\'s "reported" keeps it');
  });

  testWidgets('a read the server answered before the report was stored still shows the mark', (tester) async {
    final app = StylistApp(tester);
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    app.h.backend.handlers[P.aiReports] = (_) => reportAlreadyThere();
    await app.tap(_key('chat.answer.m1.report'));
    await app.tap(_key('aiReport.reason.wrong'));
    await app.tap(_key('aiReport.send'));
    expect(_key('chat.answer.m1.reported'), findsOneWidget);
    // This read still says "reported: false".
    await app.tap(_key('chat.refresh'));
    expect(_key('chat.answer.m1.reported'), findsOneWidget);
  });

  testWidgets('opened later: an answer reported before shows the mark, not the button', (tester) async {
    final app = StylistApp(tester);
    app.c1[1] = messageJson(
      'm1',
      'assistant',
      'Assalomu alaykum!',
      createdAt: '2026-10-05T10:01:00.000Z',
      reported: true,
    );
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    expect(_key('chat.answer.m1.reported'), findsOneWidget);
    expect(_key('chat.answer.m1.report'), findsNothing);
  });

  testWidgets('the answer is gone (NOT_FOUND): the sheet closes, the user is told, the conversation is read again', (
    tester,
  ) async {
    final app = StylistApp(tester);
    await app.start(at: AtlasRoutes.stylistChat('c1'));
    app.h.backend.handlers[P.aiReports] = (_) => reportGone();
    final reads = app.h.backend.calls('${P.conversations}/c1');
    await app.tap(_key('chat.answer.m1.report'));
    await app.tap(_key('aiReport.reason.dangerous'));
    await app.tap(_key('aiReport.send'));
    expect(_key('aiReport.sheet'), findsNothing);
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(app.h.backend.calls('${P.conversations}/c1'), greaterThan(reads));
    expect(_key('chat.answer.m1.reported'), findsNothing);
  });

  testWidgets('a report while the conversation is read for an answer: that read still shows the answer', (
    tester,
  ) async {
    final ch = Chat(key: 'c1', tester: tester)..acceptAs = 'answering';
    await ch.start();
    await ch.send('Bugun nima kiyay?');
    ch.answerAll();
    final gate = ch.h.backend.gates['${P.conversations}/c1'] = Gate();
    final before = ch.reads();
    await ch.wait(const Duration(seconds: 1));
    expect(ch.reads(), before + 1, reason: 'the read is under way');
    ch.ctl.answerReported('m1');
    gate.open();
    await ch.settle();
    expect(ch.state.messages.map((m) => m.id), ['m0', 'm1', 'u1', 'a-u1'], reason: 'the answer, from that read');
    expect(ch.state.messages[1].reported, isTrue, reason: 'and the mark');
    ch.end();
  });
}
