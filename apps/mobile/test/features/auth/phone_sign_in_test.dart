import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/legal/legal_document_kind.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:atlas_mobile/core/phone/code_boxes.dart';
import 'package:atlas_mobile/core/phone/phone_code_flow.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/phone_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/phone_sign_in_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/register_screen.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'forgot_password_test.dart' show settle;

const _version = '/api/v1/app/version';
const _support = '/api/v1/app/support';
const _codeSentTo = '+998 90 123 45 67 raqamiga 6 xonali kod yubordik.';

Finder _key(String k) => find.byKey(Key(k));

Map<String, Object?> _codeSent({int resendAfterSeconds = 60}) => {
  'phone': '+998901234567',
  'expiresInSeconds': 300,
  'resendAfterSeconds': resendAfterSeconds,
};

/// The real app on a fake backend, signed out, with the real start check
/// (GET /api/v1/app/version) answering `features.smsSignIn: [smsOn]`.
class PhoneSignInApp {
  PhoneSignInApp(this.tester);

  final WidgetTester tester;
  final h = SessionHarness();
  late final ProviderContainer container;
  DateTime clock = DateTime.utc(2026, 12, 8, 10);
  final opened = <Uri>[];

  Future<void> start({bool smsOn = true, bool? consentRequired = false}) async {
    h.backend.script(_version, [
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': smsOn},
      }),
    ]);
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h, realUpdateCheck: true, consentRequired: consentRequired),
        phoneCodeClockProvider.overrideWithValue(() => clock),
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          return true;
        }),
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle(tester);
    expect(path, AtlasRoutes.login);
  }

  String get path => container.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  /// Taps [f] and lets the page transition finish.
  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await transition();
  }

  /// Lets a page transition (and the requests around it) finish.
  Future<void> transition() async {
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  Future<void> openPhone() async {
    await tap(_key('login.phone'));
    expect(find.byType(PhoneSignInScreen), findsOneWidget);
  }

  /// From the sign-in screen to the code screen for +998 90 123 45 67.
  /// [onPhoneScreen] runs once the phone screen shows.
  Future<void> openCode({FakeReply? reply, void Function()? onPhoneScreen}) async {
    h.backend.script(P.phoneCode, [reply ?? JsonReply(200, _codeSent())]);
    await openPhone();
    onPhoneScreen?.call();
    await tester.enterText(_key('phone.number'), '90 123 45 67');
    await tap(_key('phone.submit'));
  }

  Future<void> submitCode(String code, FakeReply reply) async {
    h.backend.script(P.phoneVerify, [reply]);
    await tester.enterText(_key('code.field'), code);
    await tap(_key('code.submit'));
  }
}

void main() {
  group('the sign-in screen', () {
    testWidgets('SMS sign-in off: no phone option, the screen as before', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start(smsOn: false);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(_key('login.phone'), findsNothing);
      expect(find.text('Telefon raqam bilan kirish'), findsNothing);
      expect(find.text('yoki'), findsNothing);
    });

    testWidgets('SMS sign-in on: "yoki" and the phone pill under "Kirish" open the phone screen', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      final pill = _key('login.phone');
      expect(pill, findsOneWidget);
      expect(find.text('yoki'), findsOneWidget);
      expect(tester.widget<LooklyPillButton>(pill).glyph, LucideGlyph.smartphone);
      expect(tester.getTopLeft(pill).dy, greaterThan(tester.getBottomLeft(_key('login.submit')).dy));
      await app.openPhone();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text('Telefon raqam bilan kirish'), findsOneWidget);
      expect(find.text('Raqamingizga SMS kod yuboramiz.'), findsOneWidget);
    });

    testWidgets('the phone screen leads back to the e-mail sign-in: the back button and "Email bilan kirish"', (
      tester,
    ) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openPhone();
      await app.tap(_key('auth.back'));
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(app.path, AtlasRoutes.login);
      await app.openPhone();
      expect(tester.widget<LooklyPillButton>(_key('phone.toEmail')).glyph, LucideGlyph.mail);
      await app.tap(_key('phone.toEmail'));
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.login);
    });

    testWidgets('the legal line opens the terms and the privacy policy', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openPhone();
      expect(
        find.text('Davom etib, Foydalanish shartlari va Maxfiylik siyosatiga rozilik bildirasiz.', findRichText: true),
        findsOneWidget,
      );
      await tester.ensureVisible(_key('phone.legal'));
      LegalDocumentKind? shown() =>
          tester.widgetList<LegalDocumentScreen>(find.byType(LegalDocumentScreen)).singleOrNull?.kind;
      await tester.tapOnText(find.textRange.ofSubstring('Foydalanish shartlari'));
      await app.transition();
      expect(shown(), LegalDocumentKind.terms);
      await app.tap(_key('legal.back'));
      expect(shown(), isNull);
      expect(find.byType(PhoneSignInScreen), findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('Maxfiylik siyosatiga'));
      await app.transition();
      expect(shown(), LegalDocumentKind.privacy);
    });
  });

  group('the registration screen (design/m8-register-short.jpg)', () {
    Future<void> openRegister(PhoneSignInApp app) async {
      await app.tap(_key('login.toRegister'));
      expect(find.byType(RegisterScreen), findsOneWidget);
    }

    testWidgets('SMS sign-in off: no "yoki" and no phone button', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start(smsOn: false);
      await openRegister(app);
      expect(_key('register.phone'), findsNothing);
      expect(find.text('Telefon raqam bilan'), findsNothing);
      expect(find.text('yoki'), findsNothing);
    });

    testWidgets('SMS sign-in on: "yoki" and "Telefon raqam bilan" under "Davom etish" open the phone screen', (
      tester,
    ) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await openRegister(app);
      final button = _key('register.phone');
      expect(button, findsOneWidget);
      expect(find.descendant(of: button, matching: find.text('Telefon raqam bilan')), findsOneWidget);
      expect(tester.widget<LooklyPillButton>(button).glyph, LucideGlyph.smartphone);
      expect(find.text('yoki'), findsOneWidget);
      expect(tester.getTopLeft(button).dy, greaterThan(tester.getBottomLeft(_key('register.submit')).dy));
      expect(
        tester.getTopLeft(_key('register.toLogin')).dy,
        greaterThan(tester.getBottomLeft(button).dy),
        reason: '"Hisobingiz bormi? Kirish" last',
      );
      await app.tap(button);
      expect(find.byType(PhoneSignInScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignIn);
    });
  });

  group('asking for a code', () {
    testWidgets('the number goes as +998 and nine digits, unsigned; the code screen names it', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      final sent = app.h.backend.to(P.phoneCode).single;
      expect(jsonDecode(sent.bodyText), {'phone': '+998901234567'});
      expect(sent.header('Authorization'), isNull);
      expect(find.byType(PhoneCodeScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignInCode);
      expect(find.text(_codeSentTo), findsOneWidget);
      expect(find.text('Kirish'), findsOneWidget);
    });

    testWidgets('RATE_LIMITED: how long to wait, on the phone screen', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode(reply: JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '45'}));
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
    });

    testWidgets('SMS_UNAVAILABLE: the code screen opens all the same, with the note', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode(reply: JsonReply(503, errorBody('SMS_UNAVAILABLE')));
      expect(find.byType(PhoneCodeScreen), findsOneWidget);
      expect(find.text(PhoneCodeFlow.smsMayArrive), findsOneWidget);
      expect(tester.widget<TextField>(_key('code.field')).enabled, isTrue);
    });

    testWidgets('a number the server refuses: its message for the field, on the phone screen', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      const message = 'Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.';
      await app.openCode(
        reply: JsonReply(
          400,
          errorBody(
            'VALIDATION_ERROR',
            details: [
              {'path': 'phone', 'message': message},
            ],
          ),
        ),
      );
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(find.text(message), findsOneWidget);
    });

    testWidgets('no network: the message, and the button usable again', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      app.h.network.online = false;
      await app.openCode(reply: TransportFailure(DioExceptionType.connectionError));
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(find.text(UserMessages.noNetwork), findsOneWidget);
      final button = tester.widget<LooklyPillButton>(_key('phone.submit'));
      expect(button.onPressed, isNotNull);
      expect(button.loading, isFalse);
    });
  });

  group('the code', () {
    testWidgets('right code, an existing account (200): signed in, home', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      await app.submitCode('275093', JsonReply(200, pairJson(1)));
      final sent = jsonDecode(app.h.backend.to(P.phoneVerify).single.bodyText) as Map<String, Object?>;
      expect(sent['phone'], '+998901234567');
      expect(sent['code'], '275093');
      expect(app.path, AtlasRoutes.home);
      expect(find.byType(PhoneCodeScreen), findsNothing);
    });

    testWidgets('right code, a new account (201): the consent screen next', (tester) async {
      final app = PhoneSignInApp(tester);
      app.h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true))]);
      await app.start(consentRequired: null);
      await app.openCode();
      await app.submitCode('275093', JsonReply(201, pairJson(1)));
      expect(app.path, AtlasRoutes.consent);
    });

    testWidgets('wrong code: the boxes red with the server\'s message; the user stays on the code screen', (
      tester,
    ) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      const message = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
      await app.submitCode('000000', JsonReply(400, errorBody('PHONE_CODE_INVALID', error: message)));
      expect(find.text(message), findsOneWidget);
      final redBoxes = find.descendant(
        of: find.byType(CodeBoxes),
        matching: find.byWidgetPredicate(
          (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
        ),
      );
      expect(redBoxes, findsNWidgets(6));
      expect(app.path, AtlasRoutes.phoneSignInCode);
    });

    testWidgets('expired code: the boxes emptied, told to ask for a new one', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      await app.submitCode('123456', JsonReply(400, errorBody('PHONE_CODE_EXPIRED')));
      expect(tester.widget<TextField>(_key('code.field')).controller!.text, isEmpty);
      expect(find.text('Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.'), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignInCode);
    });

    testWidgets('a blocked account: told so, with the support contacts; not signed in', (tester) async {
      final app = PhoneSignInApp(tester);
      app.h.backend.handlers[_support] = (_) =>
          JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
      await app.start();
      await app.openCode();
      await app.submitCode('275093', JsonReply(403, errorBody('ACCOUNT_BLOCKED', error: 'Hisobingiz bloklangan')));
      expect(find.text(UserMessages.accountBlocked), findsOneWidget);
      expect(_key('code.support.telegram'), findsOneWidget);
      expect(_key('code.support.email'), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignInCode);
      expect(app.h.session.state.hasSession, isFalse);
    });

    testWidgets('after a wrong code, back to the phone screen: the code\'s message does not follow', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      const message = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
      await app.submitCode('000000', JsonReply(400, errorBody('PHONE_CODE_INVALID', error: message)));
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text(message), findsNothing);
      expect(_key('phone.error'), findsNothing);
    });

    testWidgets('"Raqamni o‘zgartirish": back on the phone screen with the number still typed', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      await app.tap(_key('code.changeNumber'));
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(
        tester
            .widget<TextField>(find.descendant(of: _key('phone.number'), matching: find.byType(TextField)))
            .controller!
            .text,
        '90 123 45 67',
      );
    });
  });

  test(
    'an e-mail sign-in already running: the code is not sent and no failure is shown; that sign-in decides',
    () async {
      final h = SessionHarness();
      final c = ProviderContainer(overrides: appOverrides(h));
      addTearDown(c.dispose);
      await h.session.restore();
      c.listen(phoneSignInFlowProvider, (_, _) {});
      final flow = c.read(phoneSignInFlowProvider.notifier);
      h.backend.script(P.phoneCode, [JsonReply(200, _codeSent())]);
      await flow.request('901234567');
      final gate = h.backend.gates[P.login] = Gate();
      h.backend.script(P.login, [JsonReply(200, pairJson(1))]);
      final login = h.session.login(email: 'a@test.local', password: 'secret-pw');
      await flow.verify('275093');
      expect(h.backend.calls(P.phoneVerify), 0);
      expect(c.read(phoneSignInFlowProvider).error, isNull);
      gate.open();
      await login;
      expect(h.session.state.hasSession, isTrue);
    },
  );

  group('the owner switched SMS sign-in off meanwhile (FEATURE_DISABLED)', () {
    testWidgets('asking for a code: back on the e-mail sign-in, told so, the phone option gone', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode(reply: JsonReply(503, errorBody('FEATURE_DISABLED')));
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.login);
      expect(find.text(PhoneCodeFlow.switchedOffMessage), findsOneWidget);
      expect(_key('login.phone'), findsNothing);
    });

    testWidgets('checking the code: back on the e-mail sign-in, told so, the phone option gone', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      await app.submitCode('275093', JsonReply(503, errorBody('FEATURE_DISABLED')));
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(app.path, AtlasRoutes.login);
      expect(find.text(PhoneCodeFlow.switchedOffMessage), findsOneWidget);
      expect(_key('login.phone'), findsNothing);
      expect(app.h.session.state.hasSession, isFalse);
    });
  });

  group('the phone screen while a code is asked for', () {
    testWidgets('back does nothing until the answer comes; then the code screen', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openPhone();
      final gate = app.h.backend.gates[P.phoneCode] = Gate();
      app.h.backend.script(P.phoneCode, [JsonReply(200, _codeSent())]);
      await tester.enterText(_key('phone.number'), '90 123 45 67');
      await tester.tap(_key('phone.submit'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PhoneSignInScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignIn);
      gate.open();
      await app.transition();
      expect(find.byType(PhoneCodeScreen), findsOneWidget);
    });
  });

  testWidgets('MAINTENANCE when asking for a code: the maintenance screen, not a message on the phone screen', (
    tester,
  ) async {
    final app = PhoneSignInApp(tester);
    await app.start();
    app.h.backend.script(_version, [
      JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': true},
        'maintenance': {'active': true, 'message': null, 'startsAt': null, 'endsAt': null},
      }),
    ]);
    app.h.backend.script(_support, [
      JsonReply(200, {'email': null, 'telegram': null, 'faqUrl': null}),
    ]);
    await app.openCode(
      reply: JsonReply(
        503,
        errorBody('MAINTENANCE', error: 'Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.'),
        headers: {'retry-after': '300'},
      ),
    );
    expect(app.path, AtlasRoutes.maintenance);
    expect(find.text('Texnik tanaffus'), findsOneWidget);
    expect(app.h.session.state.hasSession, isFalse);
  });

  group('the owner switched SMS sign-in off and the version check told the app', () {
    Future<void> switchOff(PhoneSignInApp app) async {
      app.h.backend.script(_version, [
        JsonReply(200, {
          'minimumVersion': null,
          'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': false},
        }),
      ]);
      unawaited(app.container.read(appPolicyRepositoryProvider).get());
      await app.transition();
    }

    testWidgets('on the phone screen: back on the e-mail sign-in, told so', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openPhone();
      await switchOff(app);
      expect(app.path, AtlasRoutes.login);
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(find.text(PhoneCodeFlow.switchedOffMessage), findsOneWidget);
      expect(_key('login.phone'), findsNothing);
    });

    testWidgets('on the code screen: back on the e-mail sign-in, told once', (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      await app.openCode();
      expect(find.byType(PhoneCodeScreen), findsOneWidget);
      await switchOff(app);
      expect(app.path, AtlasRoutes.login);
      expect(find.byType(PhoneCodeScreen), findsNothing);
      expect(find.byType(PhoneSignInScreen), findsNothing);
      expect(find.text(PhoneCodeFlow.switchedOffMessage), findsOneWidget);
    });
  });
}
