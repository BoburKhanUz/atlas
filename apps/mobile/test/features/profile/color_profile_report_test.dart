import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/profile/domain/color_profile.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai_report/ai_report_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// "Shikoyat qilish" under the colour profile (docs/plan/R4.md): the
/// result as analysed is reported by its id and time; the mark once
/// reported, from the server's `reported` on every read.

Finder _key(String k) => find.byKey(Key(k));

const _analyzedAt = '2026-12-01T10:00:00.123456Z';

/// The colour profile page; the server answers [colour] on every read.
Future<ProfileApp> _open(WidgetTester tester, Map<String, Object?> Function() colour) async {
  final app = ProfileApp(tester);
  app.h.backend.handlers[P.colorProfile] = (_) => JsonReply(200, colour());
  await app.start(at: AtlasRoutes.profileColor);
  return app;
}

Future<void> _show(WidgetTester tester, String k) async {
  await tester.scrollUntilVisible(_key(k), 200, scrollable: find.byType(Scrollable).last);
  await tester.pump();
}

void main() {
  testWidgets('the result offers it under the note; sent with its id and time, the mark stays on a reload', (
    tester,
  ) async {
    var reported = false;
    final app = await _open(tester, () => analysedJson(analyzedAt: _analyzedAt, reported: reported));
    app.h.backend.handlers[P.aiReports] = (_) {
      reported = true;
      return reportStored(kind: 'color_profile');
    };
    await _show(tester, 'color.report');
    expect(
      tester.getTopLeft(_key('color.report')).dy,
      greaterThan(tester.getTopLeft(_key('color.disclaimer')).dy),
      reason: 'under the note',
    );
    await app.tap(_key('color.report'));
    await app.tap(_key('aiReport.reason.wrong'));
    await app.tap(_key('aiReport.send'));
    expect(jsonDecode(app.h.backend.to(P.aiReports).single.bodyText), {
      'kind': 'color_profile',
      'id': 'cp1',
      'reason': 'wrong',
      'analyzedAt': _analyzedAt,
    });
    expect(find.text(aiReportSentNotice), findsOneWidget);
    await _show(tester, 'color.reported');
    expect(_key('color.report'), findsNothing);
  });

  testWidgets('a read answered before the report was stored still shows the mark; a new analysis does not', (
    tester,
  ) async {
    var current = analysedJson(analyzedAt: _analyzedAt);
    final app = await _open(tester, () => current);
    app.h.backend.script(P.aiReports, [reportAlreadyThere(kind: 'color_profile')]);
    await _show(tester, 'color.report');
    await app.tap(_key('color.report'));
    await app.tap(_key('aiReport.reason.other'));
    await app.tap(_key('aiReport.send'));
    // This read still says "reported: false".
    unawaited(app.container.read(colorProfileProvider.notifier).refresh());
    await app.settle();
    await _show(tester, 'color.reported');
    // Analysed again: a new result, not reported.
    current = analysedJson(analyzedAt: '2026-12-03T08:00:00.000Z');
    unawaited(app.container.read(colorProfileProvider.notifier).refresh());
    await app.settle();
    await _show(tester, 'color.report');
    expect(_key('color.reported'), findsNothing);
  });

  testWidgets('reported before: the page opens with the mark', (tester) async {
    await _open(tester, () => analysedJson(reported: true));
    await _show(tester, 'color.reported');
    expect(_key('color.report'), findsNothing);
  });

  testWidgets('not analysed yet: nothing to report', (tester) async {
    await _open(tester, notAnalysedJson);
    await tester.pump();
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('analysed again elsewhere (NOT_FOUND): the user is told and the new result is read', (tester) async {
    var current = analysedJson(analyzedAt: _analyzedAt);
    final app = await _open(tester, () => current);
    app.h.backend.script(P.aiReports, [reportGone()]);
    await _show(tester, 'color.report');
    await app.tap(_key('color.report'));
    await app.tap(_key('aiReport.reason.offensive'));
    final reads = app.h.backend.to(P.colorProfile).length;
    current = analysedJson(season: 'winter', analyzedAt: '2026-12-02T09:00:00.000Z');
    await app.tap(_key('aiReport.send'));
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(app.h.backend.to(P.colorProfile).length, greaterThan(reads));
    expect(tester.widget<Text>(_key('color.season')).data, 'Qish');
    await _show(tester, 'color.report');
    expect(_key('color.reported'), findsNothing, reason: 'the new result was not reported');
  });

  testWidgets('reported while a delete runs, the delete fails: the result shown keeps the mark', (tester) async {
    final app = await _open(tester, () => analysedJson(analyzedAt: _analyzedAt));
    app.h.backend.handlers[P.colorProfile] = (r) => r.method == 'DELETE'
        ? JsonReply(500, errorBody('INTERNAL'))
        : JsonReply(200, analysedJson(analyzedAt: _analyzedAt));
    final gate = app.h.backend.gates[P.colorProfile] = Gate();
    final ctl = app.container.read(colorProfileProvider.notifier);
    unawaited(ctl.delete());
    await tester.pump();
    ctl.reported(DateTime.parse(_analyzedAt));
    gate.open();
    await app.settle();
    final current = app.container.read(colorProfileProvider).current;
    expect(current, isA<Analysed>());
    expect((current! as Analysed).profile.reported, isTrue);
    expect(app.container.read(colorProfileProvider).failure, isNotNull, reason: 'the delete failed');
  });
}
