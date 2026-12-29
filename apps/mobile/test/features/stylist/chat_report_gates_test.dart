import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_screens_test.dart' show StylistApp;

/// The app's gates answer a report like any request: the session ended,
/// the account blocked, the maintenance mode, an app too old. Their screen
/// takes over and the report sheet is not left on top of it.

Finder _key(String k) => find.byKey(Key(k));

const _version = '/api/v1/app/version';

String _path(StylistApp app) => app.router.routerDelegate.currentConfiguration.uri.path;

/// The chat open on c1 with the report sheet for m1 open and a reason
/// picked; the report is answered [reply].
Future<StylistApp> _reporting(WidgetTester tester, FakeReply reply) async {
  final app = StylistApp(tester);
  await app.start(at: AtlasRoutes.stylistChat('c1'));
  app.h.backend.script(P.aiReports, [reply]);
  await app.tap(_key('chat.answer.m1.report'));
  await app.tap(_key('aiReport.reason.offensive'));
  return app;
}

Future<void> _send(WidgetTester tester, StylistApp app) async {
  await app.tap(_key('aiReport.send'));
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
}

void main() {
  testWidgets('the session ended (401, the refresh refused): sign-in, no sheet', (tester) async {
    final app = await _reporting(tester, JsonReply(401, errorBody('UNAUTHORIZED')));
    app.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
    await _send(tester, app);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(_key('aiReport.sheet'), findsNothing);
    expect(app.h.kv.stored, isNull, reason: 'no session left on the phone');
  });

  testWidgets('the account blocked (403 ACCOUNT_BLOCKED): sign-in with the reason, no sheet', (tester) async {
    final app = await _reporting(tester, JsonReply(403, errorBody('ACCOUNT_BLOCKED')));
    await _send(tester, app);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing.'), findsOneWidget);
    expect(_key('aiReport.sheet'), findsNothing);
  });

  testWidgets('the maintenance mode (503 MAINTENANCE): its screen, no sheet', (tester) async {
    final app = await _reporting(
      tester,
      JsonReply(503, errorBody('MAINTENANCE', error: 'Texnik ishlar.'), headers: {'retry-after': '300'}),
    );
    app.h.backend.handlers[_version] = (_) => JsonReply(200, {
      'minimumVersion': null,
      'features': {'stylist': true, 'colorProfile': true},
      'maintenance': {'active': true, 'message': null, 'startsAt': null, 'endsAt': null},
    });
    await _send(tester, app);
    expect(_path(app), AtlasRoutes.maintenance);
    expect(find.text('Texnik tanaffus'), findsOneWidget);
    expect(_key('aiReport.sheet'), findsNothing);
  });

  testWidgets('an app too old (426 APP_UPDATE_REQUIRED): the update screen, no sheet', (tester) async {
    final app = await _reporting(tester, JsonReply(426, errorBody('APP_UPDATE_REQUIRED')));
    await _send(tester, app);
    expect(_path(app), AtlasRoutes.update);
    expect(_key('aiReport.sheet'), findsNothing);
  });
}
