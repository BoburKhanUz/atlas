import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The real app on a fake backend, signed out (the sign-in screen).
Future<SessionHarness> pumpSignedOut(WidgetTester tester) async {
  final h = SessionHarness();
  final container = ProviderContainer(overrides: appOverrides(h));
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await settle(tester);
  expect(container.read(routerProvider).routerDelegate.currentConfiguration.uri.path, AtlasRoutes.login);
  return h;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

void main() {
  testWidgets('sign-in → forgot password → the link is requested → back to sign-in', (tester) async {
    final h = await pumpSignedOut(tester);
    h.backend.script(P.forgotPassword, [
      JsonReply(200, {'ok': true}),
    ]);

    await tap(tester, find.byKey(const Key('login.forgot')));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);

    await tap(tester, find.byKey(const Key('forgot.submit')));
    expect(find.text('Emailni kiriting'), findsOneWidget);
    expect(h.backend.calls(P.forgotPassword), 0);

    await tester.enterText(find.byKey(const Key('forgot.email')), ' ali@test.local ');
    await tap(tester, find.byKey(const Key('forgot.submit')));
    expect(h.backend.calls(P.forgotPassword), 1);
    final sent = h.backend.to(P.forgotPassword).single;
    expect(jsonDecode(sent.bodyText), {'email': 'ali@test.local'});
    expect(sent.header('Authorization'), isNull);
    expect(find.byKey(const Key('forgot.sent')), findsOneWidget);
    expect(find.textContaining('havola yuborildi'), findsOneWidget);
    // Done, not a warning: the green success tone.
    final box = tester.widget<Container>(
      find.descendant(of: find.byKey(const Key('forgot.sent')), matching: find.byType(Container)).first,
    );
    expect((box.decoration! as BoxDecoration).color, AtlasColors.successSoft);

    await tap(tester, find.byKey(const Key('forgot.toLogin')));
    await tester.pump(const Duration(seconds: 1)); // the page transition
    expect(find.byType(ForgotPasswordScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('the back chevron is switched off and dimmed while the link is requested', (tester) async {
    final h = await pumpSignedOut(tester);
    h.backend.script(P.forgotPassword, [
      JsonReply(200, {'ok': true}),
    ]);
    await tap(tester, find.byKey(const Key('login.forgot')));
    final back = find.byKey(const Key('auth.back'));
    expect(tester.widget<IconButton>(back).onPressed, isNotNull);

    final gate = h.backend.gates[P.forgotPassword] = Gate();
    await tester.enterText(find.byKey(const Key('forgot.email')), 'ali@test.local');
    await tester.ensureVisible(find.byKey(const Key('forgot.submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('forgot.submit')));
    await tester.pump();
    expect(tester.widget<IconButton>(back).onPressed, isNull);
    expect(tester.widget<Opacity>(find.ancestor(of: back, matching: find.byType(Opacity)).first).opacity, 0.5);
    await tester.tap(back, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget, reason: 'still on the reset screen');

    gate.open();
    await settle(tester);
    expect(find.byKey(const Key('forgot.sent')), findsOneWidget);
    expect(tester.widget<IconButton>(back).onPressed, isNotNull);
  });

  testWidgets(
    'the reset screen looks like registration: the chevron and the Lookly logo on one row, the envelope picture',
    (tester) async {
      useRoomyPhone(tester);
      await pumpSignedOut(tester);
      await tap(tester, find.byKey(const Key('login.forgot')));
      final back = find.byKey(const Key('auth.back'));
      final logo = find.byKey(const Key('forgot.logo'));
      final picture = find.byKey(const Key('forgot.illustration'));
      expect(logo, findsOneWidget);
      expect(picture, findsOneWidget);
      expect((tester.getCenter(back).dy - tester.getCenter(logo).dy).abs(), lessThan(1), reason: 'one row');
      final image = tester.widget<Image>(picture);
      expect((image.image as AssetImage).assetName, 'assets/illustrations/reset_envelope.webp');
      expect(image.excludeFromSemantics, isTrue);
      expect(tester.getSize(picture), const Size(176, 176 * 264 / 384));
      expect(
        tester.getRect(picture).bottom,
        lessThan(tester.getRect(find.text('Parolni tiklash')).top),
        reason: 'the picture above the title',
      );
    },
  );

  testWidgets('mail switched off on the server: a clear message, the form stays', (tester) async {
    final h = await pumpSignedOut(tester);
    h.backend.script(P.forgotPassword, [JsonReply(503, errorBody('PASSWORD_RESET_UNAVAILABLE'))]);
    await tap(tester, find.byKey(const Key('login.forgot')));
    await tester.enterText(find.byKey(const Key('forgot.email')), 'ali@test.local');
    await tap(tester, find.byKey(const Key('forgot.submit')));
    expect(find.text('Parolni tiklash hozircha ishlamayapti. Keyinroq qayta urinib ko‘ring.'), findsOneWidget);
    expect(find.byKey(const Key('forgot.sent')), findsNothing);
    expect(find.byKey(const Key('forgot.submit')), findsOneWidget);
  });
}
