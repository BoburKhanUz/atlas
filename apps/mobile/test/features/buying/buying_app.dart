import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_notice.dart';
import 'package:atlas_mobile/features/buying/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/jpeg_fixtures.dart';
import '../wardrobe/app_harness.dart';
import 'buying_fixtures.dart';

Finder key(String k) => find.byKey(Key(k));

/// The app with the buying check on, its pictures answered.
Future<App> openApp(WidgetTester tester, {bool on = true}) async {
  final app = App(tester);
  for (final id in ['coat1', 'top1', 'bottom1', 'shoes1', 'dress1']) {
    for (final path in ['$id.webp', '${id}_thumb.webp']) {
      app.h.backend.handlers['/api/v1/media/users/u1/$path'] = (_) =>
          BytesReply(200, fixtureBytes('plain_landscape.jpg'));
    }
  }
  await app.start(overrides: [buyingClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 5, 10))]);
  if (on) switchOn(app);
  await app.settle();
  // Pages that read again later leave no timer behind.
  addTearDown(app.container.dispose);
  return app;
}

void switchOn(App app) => app.container
    .read(featureSwitchesProvider.notifier)
    .apply(const AppFeatures(emailSignIn: true, buyingAdvisor: true));

Future<void> go(App app, String to) async {
  app.router.go(to);
  await app.settle();
  await app.tester.pump(const Duration(seconds: 1));
  await app.settle();
}

Future<App> openCheck(
  WidgetTester tester,
  List<Map<String, Object?>> reads, {
  FakeReply Function(SentRequest)? on,
}) async {
  final app = await openApp(tester);
  app.h.backend.check([for (final r in reads) checkReply(r)], on: on);
  await go(app, AtlasRoutes.check);
  app.router.push(AtlasRoutes.checkItem(checkId)).ignore();
  await app.settle();
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

/// Closes the app, with what closing sends answered.
Future<void> end(App app) async {
  await app.tester.pumpWidget(const SizedBox.shrink());
  app.container.dispose();
  await app.settle();
}

Iterable<SentRequest> sent(App app, String method, String path) =>
    app.h.backend.to(path).where((r) => r.method == method);

String noticeIn(WidgetTester tester, String k) => tester.widget<LooklyNotice>(key(k)).message;
