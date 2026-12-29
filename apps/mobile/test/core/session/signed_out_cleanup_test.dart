import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/signed_out_cleanup.dart';
import 'package:atlas_mobile/core/share/share_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

void main() {
  late SessionHarness h;
  late ProviderContainer container;
  late int clears;
  late int sharedClears;

  setUp(() async {
    h = SessionHarness();
    await h.session.restore();
    clears = 0;
    sharedClears = 0;
    container = ProviderContainer(
      overrides: [
        sessionControllerProvider.overrideWithValue(h.session),
        clearDecodedPicturesProvider.overrideWithValue(() => clears++),
        clearSharedPicturesProvider.overrideWithValue(() async => sharedClears++),
      ],
    );
    addTearDown(container.dispose);
    container.read(signedOutCleanupProvider);
  });

  Future<void> signIn() async {
    h.backend.script(P.emailVerify, [JsonReply(200, pairJson(1))]);
    await h.session.signInWithEmail(email: 'a@test.local', code: '123456');
    expect(h.session.state, isA<Authenticated>());
  }

  test('signing in keeps the pictures; signing out drops them once', () async {
    await signIn();
    expect(clears, 0);
    expect(sharedClears, 0);
    h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await h.session.logout();
    expect(h.session.state, const Unauthenticated(SignedOutReason.loggedOut));
    expect(clears, 1);
    // A shared outfit picture still on the phone is deleted too.
    expect(sharedClears, 1);
  });

  test('every sign-out of the same run drops the pictures of that account', () async {
    for (var i = 1; i <= 2; i++) {
      await signIn();
      h.backend.script(P.logout, [
        JsonReply(200, {'ok': true}),
      ]);
      await h.session.logout();
      expect(clears, i);
    }
  });

  test('a session that expires drops the pictures too', () async {
    await signIn();
    h.advance(const Duration(days: 1));
    h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_EXPIRED'))]);
    await h.session.ensureAccess();
    expect(h.session.state, const SessionExpired(SignedOutReason.expired));
    expect(clears, 1);
    expect(sharedClears, 1);
  });

  testWidgets('the app itself drops the pictures when the session ends', (tester) async {
    final app = SessionHarness(stored: pair(1));
    var appClears = 0;
    final appContainer = ProviderContainer(
      overrides: [...appOverrides(app), clearDecodedPicturesProvider.overrideWithValue(() => appClears++)],
    );
    addTearDown(appContainer.dispose);
    await tester.runAsync(app.session.restore);
    await tester.pumpWidget(UncontrolledProviderScope(container: appContainer, child: const AtlasApp()));
    await tester.pumpAndSettle();
    expect(app.session.state, isA<Authenticated>());
    expect(appClears, 0);
    app.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await tester.runAsync(app.session.logout);
    await tester.pumpAndSettle();
    expect(app.session.state, const Unauthenticated(SignedOutReason.loggedOut));
    expect(appClears, 1);
  });

  test('the real clean-up empties the picture cache', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cache = PaintingBinding.instance.imageCache;
    cache.putIfAbsent('a picture', () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future));
    expect(cache.containsKey('a picture'), isTrue);
    clearDecodedPictures();
    expect(cache.containsKey('a picture'), isFalse);
  });
}
