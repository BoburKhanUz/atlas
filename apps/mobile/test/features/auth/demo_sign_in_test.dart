import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/features/auth/presentation/demo_sign_in_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart';

/// The store reviewers' sign-in to a demo account
/// (docs/plan/RV-store-reviewers.md).

Finder _key(String k) => find.byKey(Key(k));

const _line = 'Demo hisob bilan kirish';
const _email = 'reviewer@demo.test.local';
const _password = 'store-reviewer-pass-1';

Future<SignInApp> _opened(WidgetTester tester) async {
  final app = SignInApp(tester);
  await app.start(demoOn: true);
  await app.tapAndGo(_key('demo.open'));
  expect(find.byType(DemoSignInScreen), findsOneWidget);
  return app;
}

Future<void> _send(SignInApp app, FakeReply reply) async {
  app.h.backend.script(P.demoLogin, [reply]);
  await app.tester.enterText(_key('email.address').last, ' $_email ');
  await app.tester.enterText(_key('demo.password'), _password);
  await app.tapAndGo(_key('demo.submit'));
}

void main() {
  group('the line on the sign-in screens', () {
    testWidgets('is not there unless the server says so', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      expect(find.text(_line), findsNothing);
    });

    for (final (name, sms, mail, telegram, at) in const [
      ('the number', true, true, false, AtlasRoutes.phoneSignIn),
      ('the address', false, true, false, AtlasRoutes.emailSignIn),
      ('Telegram alone', false, false, true, AtlasRoutes.telegramSignIn),
      ('the closed screen', false, false, false, AtlasRoutes.signInClosed),
    ]) {
      testWidgets('is under $name while it is on, and opens the form', (tester) async {
        final app = SignInApp(tester);
        await app.start(smsOn: sms, emailOn: mail, telegramOn: telegram, demoOn: true, expectAt: at);
        expect(find.text(_line), findsOneWidget);
        await app.tapAndGo(_key('demo.open'));
        expect(find.byType(DemoSignInScreen), findsOneWidget);
        // Back to where it was opened.
        await app.tapAndGo(_key('auth.back'));
        expect(find.byType(DemoSignInScreen), findsNothing);
        expect(app.path, at);
      });
    }
  });

  testWidgets('signs in with the address and the password, and the app opens', (tester) async {
    final app = await _opened(tester);
    expect(find.text('Demo hisob'), findsOneWidget);
    await _send(app, JsonReply(200, pairJson(1)));
    final sent = app.h.backend.to(P.demoLogin).single;
    expect(sent.header('X-Atlas-Client'), 'mobile');
    final body = jsonDecode(sent.bodyText) as Map<String, Object?>;
    expect(body['email'], _email, reason: 'without the spaces');
    expect(body['password'], _password);
    expect(app.h.session.state, isA<Authenticated>());
    expect(app.path, AtlasRoutes.home);
  });

  testWidgets('nothing is sent without both; the keyboard goes from the address to the password', (tester) async {
    final app = await _opened(tester);
    await app.tapAndGo(_key('demo.submit'));
    expect(find.text('Emailni kiriting'), findsOneWidget);
    expect(find.text('Parolni yozing'), findsOneWidget);
    await tester.showKeyboard(_key('email.address').last);
    await tester.enterText(_key('email.address').last, _email);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    final password = tester.widget<EditableText>(
      find.descendant(of: _key('demo.password'), matching: find.byType(EditableText)),
    );
    expect(password.focusNode.hasFocus, isTrue);
    expect(app.h.backend.calls(P.demoLogin), 0);
  });

  testWidgets('the password is hidden until asked for', (tester) async {
    await _opened(tester);
    bool hidden() => tester
        .widget<EditableText>(find.descendant(of: _key('demo.password'), matching: find.byType(EditableText)))
        .obscureText;
    expect(hidden(), isTrue);
    await tap(tester, find.byTooltip('Parolni ko‘rsatish'));
    expect(hidden(), isFalse);
    await tap(tester, find.byTooltip('Parolni yashirish'));
    expect(hidden(), isTrue);
  });

  for (final (name, status, code, text) in const [
    ('a wrong address or password', 401, 'UNAUTHORIZED', 'Email yoki parol noto‘g‘ri.'),
    ('too many tries', 429, 'RATE_LIMITED', null),
    ('a blocked account', 403, 'ACCOUNT_BLOCKED', null),
    ('a server error', 500, 'INTERNAL', null),
  ]) {
    testWidgets('$name is said on the form, which keeps what was typed', (tester) async {
      final app = await _opened(tester);
      await _send(app, JsonReply(status, errorBody(code)));
      expect(_key('demo.error'), findsOneWidget);
      if (text != null) expect(find.text(text), findsOneWidget);
      expect(find.textContaining('Sessiya'), findsNothing, reason: 'nobody was signed in');
      expect(find.byType(DemoSignInScreen), findsOneWidget);
      expect(app.h.session.state, isA<Unauthenticated>());
      expect(find.text(' $_email '), findsOneWidget);
      // And it can be sent again.
      app.h.backend.script(P.demoLogin, [JsonReply(200, pairJson(1))]);
      await app.tapAndGo(_key('demo.submit'));
      expect(app.h.session.state, isA<Authenticated>());
    });
  }

  testWidgets('switched off meanwhile: told so and back at the first screen, without the line', (tester) async {
    final app = await _opened(tester);
    await _send(app, JsonReply(503, errorBody('FEATURE_DISABLED')));
    expect(find.byType(DemoSignInScreen), findsNothing);
    expect(app.path, AtlasRoutes.phoneSignIn);
    expect(find.text('Demo hisob bilan kirish hozir yopiq.'), findsOneWidget);
    expect(find.text(_line), findsNothing);
    expect(app.container.read(featureSwitchesProvider).demoSignIn, isFalse);
  });

  testWidgets('while it is being sent: one request, and no leaving', (tester) async {
    final app = await _opened(tester);
    final gate = app.h.backend.gates[P.demoLogin] = Gate();
    app.h.backend.script(P.demoLogin, [JsonReply(200, pairJson(1))]);
    await tester.enterText(_key('email.address').last, _email);
    await tester.enterText(_key('demo.password'), _password);
    await app.tapAndGo(_key('demo.submit'));
    expect(tester.widget<LooklyPillButton>(_key('demo.submit')).loading, isTrue);
    await tester.binding.handlePopRoute();
    await app.transition();
    expect(find.byType(DemoSignInScreen), findsOneWidget);
    gate.open();
    await app.transition();
    expect(app.h.backend.calls(P.demoLogin), 1);
    expect(app.h.session.state, isA<Authenticated>());
  });
}
