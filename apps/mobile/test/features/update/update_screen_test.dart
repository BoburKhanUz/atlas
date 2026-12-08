import 'dart:async';
import 'dart:io';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/features/update/store_link.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

const _appVersion = '/api/v1/app/version';
const _playLink = 'https://play.google.com/store/apps/details?id=uz.lookly.app';

Map<String, Object?> _tooOld() => {
  'error': 'Ilovaning yangi versiyasi chiqdi. Davom etish uchun ilovani yangilang.',
  'code': 'APP_UPDATE_REQUIRED',
  'requestId': 'req-426',
};

/// The real app on a fake backend, signed in as u1, with the real start
/// check (GET /api/v1/app/version) answered [version]; store links open
/// through [launched] (true: the store opened).
Future<(SessionHarness, ProviderContainer, List<Uri>)> pumpApp(
  WidgetTester tester, {
  FakeReply? version,
  List<FakeReply>? versions,
  bool launches = true,
  bool signedIn = true,
}) async {
  final h = SessionHarness(stored: signedIn ? pair(1) : null);
  h.backend.script(_appVersion, versions ?? [version!]);
  final launched = <Uri>[];
  final container = ProviderContainer(
    overrides: [
      ...appOverrides(h, realUpdateCheck: true),
      linkLauncherProvider.overrideWithValue((uri) async {
        launched.add(uri);
        return launches;
      }),
    ],
  );
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await settle(tester);
  return (h, container, launched);
}

String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

void main() {
  testWidgets('below the minimum: the start check opens the update screen as designed; the button opens Google Play', (
    tester,
  ) async {
    final (h, c, launched) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': '1.2.0'}));
    expect(path(c), AtlasRoutes.update);
    expect(find.text('Yangi versiya chiqdi'), findsOneWidget);
    expect(
      find.text('Lookly’dan foydalanishda davom etish uchun ilovani yangilang. Bu bir daqiqa vaqt oladi.'),
      findsOneWidget,
    );
    expect(find.text('Versiya 0.1.0 → 1.2.0'), findsOneWidget);
    expect(find.byKey(const Key('update.illustration')), findsOneWidget);
    expect(find.text('Yangilash'), findsOneWidget);
    // The app's gradient pill, as every other main action.
    expect(tester.widget<LooklyPillButton>(find.widgetWithText(LooklyPillButton, 'Yangilash')).filled, isTrue);
    expect(h.backend.to(_appVersion).single.header('X-Lookly-App-Version'), '0.1.0+1');

    await tester.tap(find.byKey(const Key('update.store')));
    await settle(tester);
    expect(launched, [Uri.parse(_playLink)]);
    // Still signed in: after the update the user goes on where they were.
    expect(h.session.state, isA<Authenticated>());
    expect(h.kv.values, isNotEmpty);
  });

  testWidgets('at the minimum: the app opens as usual', (tester) async {
    final (_, c, _) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': '0.1.0'}));
    expect(path(c), AtlasRoutes.home);
    expect(find.text('Yangi versiya chiqdi'), findsNothing);
  });

  testWidgets('the start check failing (offline) does not block the app', (tester) async {
    final (_, c, _) = await pumpApp(tester, version: TransportFailure(DioExceptionType.connectionError));
    expect(path(c), AtlasRoutes.home);
  });

  testWidgets('a minimum raised while the app is open: the next refused request opens the screen, and back stays', (
    tester,
  ) async {
    final (h, c, _) = await pumpApp(
      tester,
      versions: [
        JsonReply(200, {'minimumVersion': null}),
        JsonReply(200, {'minimumVersion': '1.3.0'}),
      ],
    );
    expect(path(c), AtlasRoutes.home);
    // The Profile tab reads the profile when it opens.
    h.backend.script(P.profile, [JsonReply(426, _tooOld())]);
    c.read(routerProvider).go(AtlasRoutes.profile);
    await settle(tester);
    expect(h.backend.calls(P.profile), 1);
    expect(path(c), AtlasRoutes.update);
    // The gate asked again for the version to show.
    expect(find.text('Versiya 0.1.0 → 1.3.0'), findsOneWidget);

    c.read(routerProvider).go(AtlasRoutes.wardrobe);
    await settle(tester);
    expect(path(c), AtlasRoutes.update, reason: 'the screen cannot be left');
  });

  testWidgets('the store does not open: the screen says so', (tester) async {
    final (_, _, launched) = await pumpApp(
      tester,
      version: JsonReply(200, {'minimumVersion': '1.2.0'}),
      launches: false,
    );
    await tester.tap(find.byKey(const Key('update.store')));
    await settle(tester);
    expect(launched, hasLength(1));
    expect(find.byKey(const Key('update.error')), findsOneWidget);
  });

  testWidgets('iPhone: no App Store link yet, so the screen says where to update and shows no button', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final (_, c, _) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': '1.2.0'}));
      expect(path(c), AtlasRoutes.update);
      expect(find.byKey(const Key('update.store')), findsNothing);
      expect(find.textContaining('App Store'), findsOneWidget);
      expect(find.text('Versiya 0.1.0 → 1.2.0'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('iPhone with the App Store link from the server: the button opens it; a failure names the App Store', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      const apple = 'https://apps.apple.com/app/id123456789';
      final (_, c, launched) = await pumpApp(
        tester,
        version: JsonReply(200, {'minimumVersion': '1.2.0', 'storeUrl': apple}),
        launches: false,
      );
      expect(path(c), AtlasRoutes.update);
      expect(
        find.text('Lookly’dan foydalanishda davom etish uchun ilovani yangilang. Bu bir daqiqa vaqt oladi.'),
        findsOneWidget,
      );
      final button = find.byKey(const Key('update.store'));
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await settle(tester);
      expect(launched, [Uri.parse(apple)]);
      expect(find.text('App Store ochilmadi. Uni o‘zingiz oching va Lookly’ni yangilang.'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Android with the Play link from the server: the button opens the server\'s link', (tester) async {
    const play = 'https://play.google.com/store/apps/details?id=uz.lookly.app&hl=uz';
    final (_, _, launched) = await pumpApp(
      tester,
      version: JsonReply(200, {'minimumVersion': '1.2.0', 'storeUrl': play}),
    );
    final button = find.byKey(const Key('update.store'));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settle(tester);
    expect(launched, [Uri.parse(play)]);
  });

  testWidgets('a small phone at the largest text size: everything fits and the button can be pressed', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (_, c, launched) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': '1.2.0'}));
    expect(path(c), AtlasRoutes.update);
    expect(tester.takeException(), isNull); // no overflow
    final button = find.byKey(const Key('update.store'));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settle(tester);
    expect(launched, [Uri.parse(_playLink)]);
  });

  test('the Play link names the app id the Android build has', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final id = RegExp(r'applicationId = "([^"]+)"').firstMatch(gradle)?.group(1);
    expect(id, androidApplicationId);
    expect(storeLinkFor(TargetPlatform.android), Uri.parse('https://play.google.com/store/apps/details?id=$id'));
    expect(storeLinkFor(TargetPlatform.iOS), isNull);
  });

  test('the store link the server names wins over the built-in one; only an https link is used', () {
    final apple = Uri.parse('https://apps.apple.com/app/id123456789');
    expect(storeLinkFor(TargetPlatform.iOS, server: apple), apple);
    final play = Uri.parse('https://play.google.com/store/apps/details?id=uz.lookly.app&hl=uz');
    expect(storeLinkFor(TargetPlatform.android, server: play), play);
    expect(
      storeLinkFor(TargetPlatform.android, server: Uri.parse('http://play.google.com/store/apps/details?id=x')),
      Uri.parse(_playLink),
      reason: 'not https: the built-in link',
    );
    expect(storeLinkFor(TargetPlatform.iOS, server: Uri.parse('market://details?id=x')), isNull);
    // Each platform's link leads only to its own store, without a user, password or port.
    for (final other in [
      'https://apps.apple.com/app/id1',
      'https://play.google.com.evil.example/x',
      'https://user@play.google.com/x',
      'https://play.google.com:8443/x',
      'https://evil.example/play.google.com/x',
    ]) {
      expect(storeLinkFor(TargetPlatform.android, server: Uri.parse(other)), Uri.parse(_playLink), reason: other);
    }
    expect(storeLinkFor(TargetPlatform.iOS, server: Uri.parse(_playLink)), isNull);
  });

  testWidgets(
    'signed out, a minimum raised after start: signing in opens the update screen, not an error under the form',
    (tester) async {
      final (h, c, _) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': null}), signedIn: false);
      expect(path(c), AtlasRoutes.login);
      h.backend.script(P.login, [JsonReply(426, _tooOld())]);
      await tester.enterText(find.byKey(const Key('login.email')), 'a@test.local');
      await tester.enterText(find.byKey(const Key('login.password')), 'parol-1234');
      await tester.ensureVisible(find.byKey(const Key('login.submit')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('login.submit')));
      await settle(tester);
      expect(h.backend.calls(P.login), 1);
      expect(path(c), AtlasRoutes.update);
    },
  );

  testWidgets('refused while the version check cannot answer: the screen shows only this app\'s version', (
    tester,
  ) async {
    final (h, c, _) = await pumpApp(
      tester,
      versions: [
        JsonReply(200, {'minimumVersion': null}),
        TransportFailure(DioExceptionType.connectionError),
      ],
    );
    h.backend.script(P.profile, [JsonReply(426, _tooOld())]);
    c.read(routerProvider).go(AtlasRoutes.profile);
    await settle(tester);
    expect(path(c), AtlasRoutes.update);
    expect(find.text('Versiya 0.1.0'), findsOneWidget);
  });
}
