import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:atlas_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/password_reset_code_screen.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'phone_sign_in_test.dart' show PhoneSignInApp;

/// The e-mail code's countdown clock of the app [pumpSignedOut] started.
DateTime emailCodeNow = DateTime.utc(2026, 12, 22, 10);

/// The real app on a fake backend, signed out (the sign-in screen); the
/// e-mail code's countdown runs on [emailCodeNow].
Future<SessionHarness> pumpSignedOut(WidgetTester tester) async {
  emailCodeNow = DateTime.utc(2026, 12, 22, 10);
  final h = SessionHarness();
  final container = ProviderContainer(
    overrides: [...appOverrides(h), emailCodeClockProvider.overrideWithValue(() => emailCodeNow)],
  );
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

/// Taps [f] and lets the page transition finish.
Future<void> go(WidgetTester tester, Finder f) async {
  await tap(tester, f);
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

Finder _key(String key) => find.byKey(Key(key));

/// Signed out, on the reset's code screen for ali@test.local (the code
/// asked for, its countdown 60 s).
Future<SessionHarness> openResetCode(WidgetTester tester) async {
  final h = await pumpSignedOut(tester);
  h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
  await go(tester, _key('login.forgot'));
  await tester.enterText(_key('forgot.email'), 'ali@test.local');
  await go(tester, _key('forgot.submit'));
  expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
  return h;
}

/// Types the code and the new password twice.
Future<void> fillResetCode(WidgetTester tester, {String code = '619204', String password = 'new-password-9'}) async {
  await tester.enterText(_key('emailCode.field'), code);
  await tester.enterText(_key('resetCode.password'), password);
  await tester.enterText(_key('resetCode.repeat'), password);
  await tester.pump();
}

Finder get _redBoxes => find.descendant(
  of: find.byType(CodeBoxes),
  matching: find.byWidgetPredicate(
    (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
  ),
);

void main() {
  testWidgets('sign-in → forgot password → a code for the trimmed address → the code screen', (tester) async {
    final h = await pumpSignedOut(tester);
    h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);

    await go(tester, _key('login.forgot'));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    expect(find.textContaining('6 xonali kod yuboramiz'), findsOneWidget);

    await tap(tester, _key('forgot.submit'));
    expect(find.text('Emailni kiriting'), findsOneWidget);
    expect(h.backend.calls(P.passwordCode), 0);

    await tester.enterText(_key('forgot.email'), ' ali@test.local ');
    await go(tester, _key('forgot.submit'));
    final sent = h.backend.to(P.passwordCode).single;
    expect(jsonDecode(sent.bodyText), {'email': 'ali@test.local'});
    expect(sent.header('Authorization'), isNull);
    expect(h.backend.calls(P.forgotPasswordLink), 0, reason: 'the app no longer asks for the link');
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    expect(
      tester
          .widget<RichText>(find.descendant(of: _key('resetCode.sentTo'), matching: find.byType(RichText)))
          .text
          .toPlainText()
          .replaceAll('\u200B', ''),
      'ali@test.local manziliga kod yubordik. Kodni va yangi parolni kiriting.',
    );
  });

  testWidgets('the right code and a new password: back to the e-mail sign-in, which says the password changed', (
    tester,
  ) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [
      JsonReply(200, {'ok': true}),
    ]);
    await fillResetCode(tester);
    await go(tester, _key('resetCode.submit'));
    final body = jsonDecode(h.backend.to(P.passwordResetCode).single.bodyText);
    expect(body, {'email': 'ali@test.local', 'code': '619204', 'password': 'new-password-9'});
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(PasswordResetCodeScreen), findsNothing);
    expect(find.text('Parol yangilandi. Yangi parol bilan kiring.'), findsOneWidget);
    // Done, not a warning: the green success tone.
    final box = tester.widget<Container>(
      find.descendant(of: _key('auth.signedOutNotice'), matching: find.byType(Container)).first,
    );
    expect((box.decoration! as BoxDecoration).color, AtlasColors.successSoft);
    expect(h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
  });

  testWidgets('empty: the new password and its repeat are checked before anything is sent', (tester) async {
    final h = await openResetCode(tester);
    await tap(tester, _key('resetCode.submit'));
    expect(find.text('Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.'), findsOneWidget);
    await tester.enterText(_key('resetCode.password'), 'new-password-9');
    await tester.enterText(_key('resetCode.repeat'), 'new-password-8');
    await tap(tester, _key('resetCode.submit'));
    expect(find.text('Parollar bir xil emas.'), findsOneWidget);
    // The passwords right, the code short: said, nothing sent.
    await tester.enterText(_key('resetCode.repeat'), 'new-password-9');
    await tester.enterText(_key('emailCode.field'), '6192');
    await tap(tester, _key('resetCode.submit'));
    expect(find.text('Kod 6 ta raqamdan iborat bo‘lishi kerak.'), findsOneWidget);
    expect(h.backend.calls(P.passwordResetCode), 0);
  });

  testWidgets('busy: the pill spins, the chevron and the fields are off until the answer', (tester) async {
    final h = await openResetCode(tester);
    final gate = h.backend.gates[P.passwordResetCode] = Gate();
    h.backend.script(P.passwordResetCode, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
    await fillResetCode(tester);
    await tester.ensureVisible(_key('resetCode.submit'));
    await tester.pump();
    await tester.tap(_key('resetCode.submit'));
    await tester.pump();
    final back = _key('auth.back');
    expect(tester.widget<IconButton>(back).onPressed, isNull);
    expect(tester.widget<TextField>(_key('emailCode.field')).enabled, isFalse);
    expect(find.bySemanticsLabel(RegExp('Parolni saqlash')), findsWidgets);
    await tester.tap(back, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget, reason: 'still on the code screen');
    gate.open();
    await settle(tester);
    expect(tester.widget<IconButton>(back).onPressed, isNotNull);
  });

  testWidgets('a wrong code: the boxes red, the server\'s words with the tries left under them; typing clears it', (
    tester,
  ) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [
      JsonReply(400, errorBody('EMAIL_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.')),
    ]);
    await fillResetCode(tester, code: '000000');
    await tap(tester, _key('resetCode.submit'));
    expect(
      tester.widget<Text>(_key('emailCode.rejected')).data,
      'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.',
    );
    expect(_redBoxes, findsNWidgets(6));
    expect(_key('resetCode.error'), findsNothing, reason: 'under the boxes, not above');
    await tester.enterText(_key('emailCode.field'), '00000');
    await tester.pump();
    expect(_key('emailCode.rejected'), findsNothing);
    expect(_redBoxes, findsNothing);
  });

  testWidgets('an expired code: the boxes emptied, "ask for a new one" above them', (tester) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
    await fillResetCode(tester);
    await tap(tester, _key('resetCode.submit'));
    expect(tester.widget<TextField>(_key('emailCode.field')).controller!.text, isEmpty);
    expect(
      find.descendant(
        of: _key('resetCode.error'),
        matching: find.text('Kod eskirgan yoki ishlatilgan. Email manzilini tekshirib, yangi kod so‘rang.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('too many wrong codes: how long to wait', (tester) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [
      JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '600'}),
    ]);
    await fillResetCode(tester);
    await tap(tester, _key('resetCode.submit'));
    expect(find.text('Juda ko‘p urinish. 10 daqiqadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
  });

  testWidgets('no network: said above the boxes; "Parolni saqlash" tries again', (tester) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [
      TransportFailure(DioExceptionType.connectionError),
      JsonReply(200, {'ok': true}),
    ]);
    await fillResetCode(tester);
    await tap(tester, _key('resetCode.submit'));
    expect(_key('resetCode.error'), findsOneWidget);
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    await go(tester, _key('resetCode.submit'));
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('the new password refused by the server: under its field', (tester) async {
    final h = await openResetCode(tester);
    h.backend.script(P.passwordResetCode, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'password', 'message': 'Parol juda uzun.'},
          ],
        ),
      ),
    ]);
    await fillResetCode(tester);
    await tap(tester, _key('resetCode.submit'));
    expect(find.descendant(of: _key('resetCode.password'), matching: find.text('Parol juda uzun.')), findsOneWidget);
  });

  testWidgets('resend counts down from the server\'s wait, then asks for a new code and empties the boxes', (
    tester,
  ) async {
    final h = await openResetCode(tester);
    expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
    emailCodeNow = emailCodeNow.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kodni qayta yuborish 0:45'), findsOneWidget);
    await tester.enterText(_key('emailCode.field'), '123');
    emailCodeNow = emailCodeNow.add(const Duration(seconds: 45));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kodni qayta yuborish'), findsOneWidget);
    await tap(tester, _key('emailCode.resend'));
    expect(h.backend.calls(P.passwordCode), 2);
    expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
    expect(tester.widget<TextField>(_key('emailCode.field')).controller!.text, isEmpty);
  });

  testWidgets('back from the code screen keeps the address; on again within the countdown asks nothing', (
    tester,
  ) async {
    final h = await openResetCode(tester);
    await go(tester, _key('auth.back'));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.descendant(of: _key('forgot.email'), matching: find.byType(TextField)))
          .controller!
          .text,
      'ali@test.local',
    );
    await go(tester, _key('forgot.submit'));
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    expect(h.backend.calls(P.passwordCode), 1);
  });

  testWidgets('the back chevron is switched off and dimmed while the code is asked for', (tester) async {
    final h = await pumpSignedOut(tester);
    h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
    await go(tester, _key('login.forgot'));
    final back = _key('auth.back');
    expect(tester.widget<IconButton>(back).onPressed, isNotNull);

    final gate = h.backend.gates[P.passwordCode] = Gate();
    await tester.enterText(_key('forgot.email'), 'ali@test.local');
    await tester.ensureVisible(_key('forgot.submit'));
    await tester.pump();
    await tester.tap(_key('forgot.submit'));
    await tester.pump();
    expect(tester.widget<IconButton>(back).onPressed, isNull);
    expect(tester.widget<Opacity>(find.ancestor(of: back, matching: find.byType(Opacity)).first).opacity, 0.5);
    await tester.tap(back, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget, reason: 'still on the reset screen');

    gate.open();
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
  });

  testWidgets(
    'the reset screen looks like registration: the chevron and the Lookly logo on one row, the envelope picture',
    (tester) async {
      useRoomyPhone(tester);
      await pumpSignedOut(tester);
      await go(tester, _key('login.forgot'));
      final back = _key('auth.back');
      final logo = _key('forgot.logo');
      final picture = _key('forgot.illustration');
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

  testWidgets(
    'the code screen to its mockup: the chevron and the title on one row, the envelope, the address in bold',
    (tester) async {
      useRoomyPhone(tester);
      await openResetCode(tester);
      final screen = find.byType(PasswordResetCodeScreen);
      final back = find.descendant(of: screen, matching: _key('auth.back'));
      final title = find.descendant(of: screen, matching: _key('resetCode.title'));
      expect((tester.getCenter(back).dy - tester.getCenter(title).dy).abs(), lessThan(1), reason: 'one row');
      expect(tester.getCenter(title).dx, closeTo(tester.getCenter(screen).dx, 1), reason: 'the title centred');
      final picture = find.descendant(of: screen, matching: _key('resetCode.illustration'));
      final image = tester.widget<Image>(picture);
      expect((image.image as AssetImage).assetName, 'assets/illustrations/reset_envelope.webp');
      expect(image.excludeFromSemantics, isTrue);
      expect(tester.getRect(title).bottom, lessThan(tester.getRect(picture).top));
      final line = tester.widget<RichText>(
        find.descendant(of: _key('resetCode.sentTo'), matching: find.byType(RichText)),
      );
      final spans = <TextSpan>[];
      line.text.visitChildren((s) {
        if (s is TextSpan && s.text != null) spans.add(s);
        return true;
      });
      expect(spans.first.text!.replaceAll('\u200B', ''), 'ali@test.local');
      expect(spans.first.style?.fontWeight, FontWeight.w700);
      // The boxes, the countdown, the two fields and the pill, top to bottom.
      final order = [
        'emailCode.field',
        'emailCode.resend',
        'resetCode.password',
        'resetCode.repeat',
        'resetCode.submit',
      ];
      for (var i = 1; i < order.length; i++) {
        expect(tester.getRect(_key(order[i - 1])).bottom, lessThanOrEqualTo(tester.getRect(_key(order[i])).top));
      }
      expect(tester.getSize(_key('resetCode.submit')).height, greaterThanOrEqualTo(56), reason: 'the 56 pt pill');
    },
  );

  testWidgets('with the phone sign-in first, the reset still ends on the e-mail sign-in, which says it changed', (
    tester,
  ) async {
    final app = PhoneSignInApp(tester);
    await app.start(); // SMS sign-in on: the phone screen first
    app.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
    app.h.backend.script(P.passwordResetCode, [
      JsonReply(200, {'ok': true}),
    ]);
    await app.tap(_key('phone.toEmail'));
    await app.tap(_key('login.forgot'));
    await tester.enterText(_key('forgot.email'), 'ali@test.local');
    await app.tap(_key('forgot.submit'));
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    await fillResetCode(tester);
    await app.tap(_key('resetCode.submit'));
    expect(app.path, AtlasRoutes.login);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Parol yangilandi. Yangi parol bilan kiring.'), findsOneWidget);
  });

  testWidgets('two quick taps on "Kod yuborish" with a counting-down code open the code screen once', (tester) async {
    final h = await openResetCode(tester);
    await go(tester, _key('auth.back'));
    await tester.ensureVisible(_key('forgot.submit'));
    await tester.pump();
    await tester.tap(_key('forgot.submit'));
    await tester.tap(_key('forgot.submit'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    await go(tester, find.descendant(of: find.byType(PasswordResetCodeScreen), matching: _key('auth.back')));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget, reason: 'one code screen was on top, not two');
    expect(find.byType(PasswordResetCodeScreen), findsNothing);
    expect(h.backend.calls(P.passwordCode), 1);
  });
}
