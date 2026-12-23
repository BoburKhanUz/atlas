import 'dart:convert';
import 'dart:typed_data';

import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/profile/domain/color_profile.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai_report/ai_report_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// "Shikoyat qilish" on the selfie analysis's result (the owner chose "the
/// colour profile result"): the result just analysed, and the server's
/// result shown after a lost answer; the same mark as the colour profile
/// page, kept by the one colour profile state.

Finder _key(String k) => find.byKey(Key(k));

const _analyzedAt = '2026-12-20T08:15:30.250000Z';

Finder _list() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Future<void> _show(WidgetTester tester, String k) async {
  await tester.scrollUntilVisible(_key(k), 200, scrollable: _list());
  await tester.pump();
}

void main() {
  testWidgets('the result just analysed offers it; sent with its id and time; the colour profile page shows the mark', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [JsonReply(200, analysisJson(analyzedAt: _analyzedAt))]);
    app.h.backend.script(P.aiReports, [reportStored(kind: 'color_profile')]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson(analyzedAt: _analyzedAt))]);
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.done'), findsOneWidget);
    await _show(tester, 'selfie.result.report');
    expect(
      tester.getTopLeft(_key('selfie.result.report')).dy,
      greaterThan(tester.getTopLeft(_key('color.disclaimer')).dy),
      reason: 'under the note, as on the colour profile page',
    );
    await app.tap(_key('selfie.result.report'));
    await app.tap(_key('aiReport.reason.wrong'));
    await app.tap(_key('aiReport.send'));
    expect(jsonDecode(app.h.backend.to(P.aiReports).single.bodyText), {
      'kind': 'color_profile',
      'id': 'cp1',
      'reason': 'wrong',
      'analyzedAt': '2026-12-20T08:15:30.250Z',
    });
    expect(find.text(aiReportSentNotice), findsOneWidget);
    await _show(tester, 'selfie.result.reported');
    expect(_key('selfie.result.report'), findsNothing);
    final current = app.container.read(colorProfileProvider).current;
    expect(current, isA<Analysed>());
    expect((current! as Analysed).profile.reported, isTrue, reason: 'the colour profile page shows the mark too');
  });

  testWidgets('an analysis the server says was reported (reported: true) shows the mark', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [JsonReply(200, analysisJson(reported: true))]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson(reported: true))]);
    await app.reveal(_key('selfie.gallery'));
    await _show(tester, 'selfie.result.reported');
    expect(_key('selfie.result.report'), findsNothing);
  });

  testWidgets('a lost answer: the server\'s result shown offers it too', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson(season: 'winter', analyzedAt: _analyzedAt))]);
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.unknown'), findsOneWidget);
    await _show(tester, 'selfie.result.report');
  });

  testWidgets('a lost answer and no result on the server: nothing to report', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.unknown.none'), findsOneWidget);
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('analysed again elsewhere (NOT_FOUND): told, the colour profile read again, the button gone', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [JsonReply(200, analysisJson(analyzedAt: _analyzedAt))]);
    app.h.backend.script(P.aiReports, [reportGone()]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    // The server's result is this analysis until another one replaces it.
    var replaced = false;
    app.h.backend.handlers[P.colorProfile] = (_) => JsonReply(
      200,
      replaced
          ? analysedJson(season: 'winter', analyzedAt: '2026-12-21T09:00:00.000Z')
          : analysedJson(analyzedAt: _analyzedAt),
    );
    await app.reveal(_key('selfie.gallery'));
    await _show(tester, 'selfie.result.report');
    replaced = true;
    final reads = app.h.backend.to(P.colorProfile).length;
    await app.tap(_key('selfie.result.report'));
    await app.tap(_key('aiReport.reason.offensive'));
    await app.tap(_key('aiReport.send'));
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(app.h.backend.to(P.colorProfile).length, greaterThan(reads));
    expect(find.text('Shikoyat qilish'), findsNothing, reason: 'the result shown is no longer the current one');
  });

  test('the analysis answer maps the server\'s id and "reported"', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(P.analyze, [JsonReply(200, analysisJson(analyzedAt: _analyzedAt, reported: true))]);
    final c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
    await h.session.restore();
    final a = await c
        .read(colorProfileRepositoryProvider)
        .analyze(
          PreparedImage(
            bytes: Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9]),
            filename: 'selfie.jpg',
            width: 10,
            height: 10,
          ),
        );
    expect(a.profile.id, 'cp1');
    expect(a.profile.reported, isTrue);
    expect(a.profile.analyzedAt, DateTime.utc(2026, 12, 20, 8, 15, 30, 250));
  });
}
