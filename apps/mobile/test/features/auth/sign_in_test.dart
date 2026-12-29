import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/legal/legal_document_kind.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:atlas_mobile/core/session/account_maybe_deleted.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/core/widgets/atlas_brand.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:atlas_mobile/core/widgets/lookly_block_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/presentation/phone_sign_in_art.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/splash_screen.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart';

const _codeSentTo = '+998 90 123 45 67 raqamiga 6 xonali kod yubordik.';
const _phoneOff = 'Telefon raqam bilan kirish hozir ishlamayapti.';
const _emailOff = 'Email bilan kirish hozir ishlamayapti.';
const _phone = ContactChannel.phone;
const _email = ContactChannel.email;

Finder _key(String k) => find.byKey(Key(k));

/// The app goes to the background and comes back to the front.
Future<void> _comeBack(SignInApp app) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    app.tester.binding.handleAppLifecycleStateChanged(s);
  }
  await app.transition();
}

/// What differs between the two ways to sign in; the tests of the shared
/// behaviour run for both.
typedef _Way = ({
  ContactChannel channel,
  String first,
  String code,
  String ask,
  String verify,
  Map<String, String> sent,
  String invalid,
  String expired,
  String endedText,
  String change,
  String offText,
  String fallback,
});

const _ways = <_Way>[
  (
    channel: ContactChannel.phone,
    first: AtlasRoutes.phoneSignIn,
    code: AtlasRoutes.phoneSignInCode,
    ask: P.phoneCode,
    verify: P.phoneVerify,
    sent: {'phone': '+998901234567'},
    invalid: 'PHONE_CODE_INVALID',
    expired: 'PHONE_CODE_EXPIRED',
    endedText: 'Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.',
    change: 'Raqamni o‘zgartirish',
    offText: _phoneOff,
    fallback: AtlasRoutes.emailSignIn,
  ),
  (
    channel: ContactChannel.email,
    first: AtlasRoutes.emailSignIn,
    code: AtlasRoutes.emailSignInCode,
    ask: P.emailCode,
    verify: P.emailVerify,
    sent: {'email': 'ali@test.local'},
    invalid: 'EMAIL_CODE_INVALID',
    expired: 'EMAIL_CODE_EXPIRED',
    endedText: 'Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.',
    change: 'Emailni o‘zgartirish',
    offText: _emailOff,
    fallback: AtlasRoutes.phoneSignIn,
  ),
];

void main() {
  group('the sign-in screen', () {
    testWidgets(
      'SMS sign-in on: the phone screen first, as the mockup: the logo, the picture, a fixed +998; no back, no password and nothing about registration',
      (tester) async {
        final app = SignInApp(tester);
        await app.start();
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.text('Lookly’ga kirish'), findsOneWidget);
        expect(find.text('Telefon raqam bilan kirish'), findsNothing);
        expect(find.text('Raqamingizga SMS kod yuboramiz.'), findsOneWidget);
        final screen = find.byType(SignInScreen);
        expect(find.descendant(of: screen, matching: find.byType(AtlasLogo)), findsOneWidget);
        expect(find.descendant(of: screen, matching: find.byType(PhoneSignInArt)), findsOneWidget);
        expect(
          tester.getTopLeft(find.descendant(of: screen, matching: find.byType(AtlasLogo))).dy,
          lessThan(tester.getTopLeft(find.byType(PhoneSignInArt)).dy),
          reason: 'the logo above the picture',
        );
        // +998 shows before anything is typed, in front of the number.
        final code = find.descendant(of: _key('phone.countryCode'), matching: find.text('+998'));
        expect(code, findsOneWidget);
        expect(find.text('90 123 45 67'), findsOneWidget, reason: 'the example number as the hint');
        await tester.enterText(_key('phone.number'), '93 555 12 34');
        await tester.pump();
        expect(
          tester.getTopRight(code).dx,
          lessThan(tester.getTopLeft(find.byType(EditableText)).dx),
          reason: '+998 in front of the typed number',
        );
        // Without a visible label the field still says what it is to a screen reader.
        final semantics = tester.ensureSemantics();
        await tester.pump();
        // The field and the country button are two things to a screen reader,
        // their labels not run together.
        final field = tester.getSemantics(_key('phone.number')).label;
        expect(field, contains('Telefon raqami'));
        expect(field, isNot(contains('Davlat kodi')));
        expect(find.bySemanticsLabel('Davlat kodi: +998, O‘zbekiston'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Telefon raqami.*Davlat kodi|Davlat kodi.*Telefon raqami')), findsNothing);
        semantics.dispose();
        expect(_key('auth.back'), findsNothing);
        expect(find.textContaining('Ro‘yxatdan', findRichText: true), findsNothing);
        expect(find.textContaining('arol', findRichText: true), findsNothing);
      },
    );

    testWidgets(
      'the mockup\'s order: logo, picture, title, field, "Kod olish", "yoki", "Email bilan kirish", legal line',
      (tester) async {
        final app = SignInApp(tester);
        await app.start();
        final screen = find.byType(SignInScreen);
        final order = [
          find.descendant(of: screen, matching: find.byType(AtlasLogo)),
          find.byType(PhoneSignInArt),
          find.text('Lookly’ga kirish'),
          _key('phone.number'),
          _key('phone.submit'),
          find.text('yoki'),
          _key('phone.toEmail'),
          _key('phone.legal'),
        ];
        for (var i = 1; i < order.length; i++) {
          expect(
            tester.getTopLeft(order[i]).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(order[i - 1]).dy),
            reason: '${order[i]} below ${order[i - 1]}',
          );
        }
        expect(find.text('Kod olish'), findsOneWidget);
        expect(find.text('Email bilan kirish'), findsOneWidget);
        // The number starts a clear gap after the line, as in the mockup.
        await tester.enterText(_key('phone.number'), '93 555 12 34');
        await tester.pump();
        final line = find.descendant(of: _key('phone.number'), matching: find.byType(VerticalDivider));
        expect(
          tester.getTopLeft(find.byType(EditableText)).dx - tester.getTopRight(line).dx,
          greaterThanOrEqualTo(AtlasSpacing.md),
        );
      },
    );

    testWidgets('on a tall phone the backdrop still fills the screen below the page', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 1100 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final app = SignInApp(tester);
      await app.start();
      expect(tester.getSize(_key('phone.backdrop')), const Size(390, 1100));
    });

    testWidgets('the +998 chevron opens the country sheet: Uzbekistan only, chosen; a tap closes it', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(tester.getSemantics(_key('phone.countryCode')).label, 'Davlat kodi: +998, O‘zbekiston');
      semantics.dispose();
      await app.tapAndGo(_key('phone.countryCode'));
      final sheet = _key('phone.countrySheet');
      expect(sheet, findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('Davlat kodi')), findsOneWidget);
      final row = _key('phone.country.uz');
      expect(find.descendant(of: row, matching: find.text('O‘zbekiston')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('+998')), findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Hozircha faqat O‘zbekiston raqamlari qabul qilinadi.')),
        findsOneWidget,
      );
      await app.tapAndGo(row);
      expect(sheet, findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('system back on the phone screen leaves the app', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      final system = app.recordSystemCalls();
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(system, contains('SystemNavigator.pop'));
    });

    testWidgets('"Email bilan kirish": the address with its envelope, "Kod olish", "yoki" and the way back', (
      tester,
    ) async {
      final app = SignInApp(tester);
      await app.start();
      final toEmail = tester.widget<LooklyBlockButton>(_key('phone.toEmail'));
      expect(toEmail.glyph, LucideGlyph.mail);
      expect(toEmail.outlined, isTrue, reason: 'the mockup\'s white button with a lavender border');
      await app.open(_email);
      expect(find.byType(PhoneSignInArt), findsNothing, reason: 'the picture suits e-mail');
      final order = [
        find.byType(AtlasLogo),
        _key('email.illustration'),
        find.text('Email bilan kirish'),
        find.text('Emailingizga 6 xonali kod yuboramiz.'),
        _key('email.address'),
        _key('email.submit'),
        find.text('yoki'),
        _key('email.toPhone'),
        _key('email.legal'),
      ];
      for (var i = 1; i < order.length; i++) {
        expect(
          tester.getTopLeft(order[i]).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(order[i - 1]).dy),
          reason: '${order[i]} below ${order[i - 1]}',
        );
      }
      expect(find.text('Kod olish'), findsOneWidget);
      final toPhone = tester.widget<LooklyBlockButton>(_key('email.toPhone'));
      expect((toPhone.label, toPhone.glyph), ('Telefon raqam bilan kirish', LucideGlyph.phone));
      await app.tapAndGo(_key('email.toPhone'));
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('system back on the address returns to the number, not out of the app', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      final system = app.recordSystemCalls();
      await app.open(_email);
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(system, isNot(contains('SystemNavigator.pop')));
    });

    testWidgets('SMS off: the address first, no phone button and no "yoki"; system back leaves the app', (
      tester,
    ) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false);
      expect(app.path, AtlasRoutes.emailSignIn);
      expect(_key('email.toPhone'), findsNothing);
      expect(find.text('yoki'), findsNothing);
      final system = app.recordSystemCalls();
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(system, contains('SystemNavigator.pop'));
    });

    for (final (emailOn, what) in [(false, 'off'), (null, 'missing (an older server)')]) {
      testWidgets('e-mail sign-in $what: the number alone, no e-mail button and no "yoki"', (tester) async {
        final app = SignInApp(tester);
        await app.start(emailOn: emailOn);
        expect(app.path, AtlasRoutes.phoneSignIn);
        expect(_key('phone.toEmail'), findsNothing);
        expect(find.text('yoki'), findsNothing);
      });
    }

    testWidgets('the legal line opens the terms and the privacy policy', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      await app.open(_phone);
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
      await app.tapAndGo(_key('legal.back'));
      expect(shown(), isNull);
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('Maxfiylik siyosatiga'));
      await app.transition();
      expect(shown(), LegalDocumentKind.privacy);
    });
  });

  testWidgets(
    'a way switched off for a while: the other one\'s screen asks again when the app comes back, at most every '
    '30 s, and offers it once it is on',
    (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      await app.askCode(_phone, reply: JsonReply(503, errorBody('FEATURE_DISABLED')));
      await app.transition();
      expect(app.path, AtlasRoutes.emailSignIn);
      expect(_key('email.toPhone'), findsNothing);
      final before = app.h.backend.calls(versionPath);
      await _comeBack(app);
      expect(app.h.backend.calls(versionPath), before);
      app.clock = app.clock.add(const Duration(seconds: 31));
      await _comeBack(app);
      await _comeBack(app);
      expect(app.h.backend.calls(versionPath), before + 1);
      expect(app.path, AtlasRoutes.emailSignIn, reason: 'the user is not moved');
      await app.tapAndGo(_key('email.toPhone'));
      expect(app.path, AtlasRoutes.phoneSignIn);
      app.clock = app.clock.add(const Duration(minutes: 1));
      await _comeBack(app);
      expect(app.h.backend.calls(versionPath), before + 1, reason: 'every way is on');
    },
  );

  for (final w in _ways) {
    group('by ${w.channel.name}: asking for a code', () {
      testWidgets('while it is asked for the legal links do nothing, so the answer cannot close what is being read; '
          'they work again after a refusal', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.open(w.channel);
        final gate = app.h.backend.gates[w.ask] = Gate();
        app.h.backend.script(w.ask, [JsonReply(500, errorBody('INTERNAL'))]);
        await tester.enterText(
          _key(w.channel == _phone ? 'phone.number' : 'email.address'),
          w.channel == _phone ? '901234567' : 'ali@test.local',
        );
        await tester.tap(_key('${w.channel.name}.submit'));
        await tester.pump();
        await tester.ensureVisible(_key('${w.channel.name}.legal'));
        await tester.tapOnText(find.textRange.ofSubstring('Foydalanish shartlari'));
        await app.transition();
        expect(find.byType(LegalDocumentScreen), findsNothing);
        gate.open();
        await app.transition();
        await tester.ensureVisible(_key('${w.channel.name}.legal'));
        await tester.tapOnText(find.textRange.ofSubstring('Foydalanish shartlari'));
        await app.transition();
        expect(find.byType(LegalDocumentScreen), findsOneWidget);
      });

      testWidgets('it is asked for in its one form, unsigned; the code screen opens', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        final sent = app.h.backend.to(w.ask).single;
        expect(jsonDecode(sent.bodyText), w.sent);
        expect(sent.header('Authorization'), isNull);
        expect(find.byType(SignInCodeScreen), findsOneWidget);
        expect(app.path, w.code);
        expect(find.text('Kirish'), findsOneWidget);
        expect(find.text(w.change), findsOneWidget);
      });

      testWidgets('RATE_LIMITED: how long to wait, on the first step', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel, reply: JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '45'}));
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(app.path, w.first);
        expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      });

      testWidgets('no answer in time: the code screen opens all the same, with the note', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel, reply: TransportFailure(DioExceptionType.receiveTimeout));
        expect(find.byType(SignInCodeScreen), findsOneWidget);
        expect(find.textContaining('Javob kelmadi.'), findsOneWidget);
        expect(find.textContaining('kod so‘raldi.', findRichText: true), findsOneWidget);
        expect(tester.widget<TextField>(_key('code.field')).enabled, isTrue);
        expect(app.h.backend.calls(w.ask), 1, reason: 'never asked again by itself');
      });

      testWidgets('refused by the server: its message for the field, on the first step', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        const message = 'Server aytgan sabab.';
        await app.askCode(
          w.channel,
          reply: JsonReply(
            400,
            errorBody(
              'VALIDATION_ERROR',
              details: [
                {'path': w.channel.name, 'message': message},
              ],
            ),
          ),
        );
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(find.text(message), findsOneWidget);
      });

      testWidgets('no network: the message, and the button usable again', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        app.h.network.online = false;
        await app.askCode(w.channel, reply: TransportFailure(DioExceptionType.connectionError));
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(find.text(UserMessages.noNetwork), findsOneWidget);
        final button = tester.widget<LooklyBlockButton>(_key('${w.channel.name}.submit'));
        expect(button.onPressed, isNotNull);
        expect(button.loading, isFalse);
      });
    });

    group('by ${w.channel.name}: the code', () {
      testWidgets('right, an existing account (200): signed in, home', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await app.submitCode(w.channel, '275093', JsonReply(200, pairJson(1)));
        final request = app.h.backend.to(w.verify).single;
        final sent = jsonDecode(request.bodyText) as Map<String, Object?>;
        expect(sent[w.channel.name], w.sent[w.channel.name]);
        expect(sent['code'], '275093');
        expect(sent['deviceName'], 'Test device');
        expect(sent['language'], 'uz');
        expect(request.header('X-Atlas-Client'), 'mobile');
        expect(app.path, AtlasRoutes.home);
        expect(find.byType(SignInCodeScreen), findsNothing);
      });

      testWidgets('right, a new account (201): the consent screen next, with nothing else asked', (tester) async {
        final app = SignInApp(tester);
        app.h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true, ageStatus: 'missing'))]);
        await app.start(consentRequired: null);
        await app.askCode(w.channel);
        await app.submitCode(w.channel, '275093', JsonReply(201, pairJson(1)));
        expect(app.path, AtlasRoutes.consent);
        expect(find.text('Yana bir qadam'), findsOneWidget);
        expect(_key('consent.birthDate'), findsOneWidget);
        expect(find.byType(Checkbox), findsOneWidget);
      });

      testWidgets('wrong: the boxes red with the server\'s message; the user stays on the code screen', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        const message = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
        await app.submitCode(w.channel, '000000', JsonReply(400, errorBody(w.invalid, error: message)));
        expect(find.text(message), findsOneWidget);
        final redBoxes = find.descendant(
          of: find.byType(CodeBoxes),
          matching: find.byWidgetPredicate(
            (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
          ),
        );
        expect(redBoxes, findsNWidgets(6));
        expect(app.path, w.code);
      });

      testWidgets('expired: the boxes emptied, told to ask for a new one', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await app.submitCode(w.channel, '123456', JsonReply(400, errorBody(w.expired)));
        expect(tester.widget<TextField>(_key('code.field')).controller!.text, isEmpty);
        expect(find.text(w.endedText), findsOneWidget);
        expect(app.path, w.code);
      });

      testWidgets('no network, then a busy server: said, the code still typed, and it can be sent again', (
        tester,
      ) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await app.submitCode(w.channel, '275093', TransportFailure(DioExceptionType.connectionError));
        expect(_key('code.error'), findsOneWidget);
        expect(tester.widget<TextField>(_key('code.field')).controller!.text, '275093');
        await app.submitCode(w.channel, '275093', JsonReply(503, errorBody('SESSION_BUSY')));
        expect(_key('code.error'), findsOneWidget);
        await app.submitCode(w.channel, '275093', JsonReply(200, pairJson(1)));
        expect(app.path, AtlasRoutes.home);
      });

      testWidgets('of a blocked account: told so, with the support contacts; not signed in', (tester) async {
        final app = SignInApp(tester);
        app.h.backend.handlers[supportPath] = (_) =>
            JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
        await app.start();
        await app.askCode(w.channel);
        await app.submitCode(
          w.channel,
          '275093',
          JsonReply(403, errorBody('ACCOUNT_BLOCKED', error: 'Hisobingiz bloklangan')),
        );
        expect(find.text(UserMessages.accountBlocked), findsOneWidget);
        expect(_key('code.support.telegram'), findsOneWidget);
        expect(_key('code.support.email'), findsOneWidget);
        expect(app.path, w.code);
        expect(app.h.session.state.hasSession, isFalse);
      });

      testWidgets('after a wrong one, back to the first step: the code\'s message does not follow', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        const message = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
        await app.submitCode(w.channel, '000000', JsonReply(400, errorBody(w.invalid, error: message)));
        await tester.binding.handlePopRoute();
        await app.transition();
        expect(app.path, w.first);
        expect(find.text(message), findsNothing);
        expect(_key('${w.channel.name}.error'), findsNothing);
      });

      testWidgets('"${w.change}": back on the first step with what was typed', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await app.tapAndGo(_key('code.changeContact'));
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(app.path, w.first);
        final (field, typed) = switch (w.channel) {
          ContactChannel.phone => ('phone.number', '90 123 45 67'),
          ContactChannel.email => ('email.address', 'ali@test.local'),
        };
        expect(
          tester.widget<TextField>(find.descendant(of: _key(field), matching: find.byType(TextField))).controller!.text,
          typed,
        );
      });

      test('another sign-in already running: this one is not sent and no failure is shown', () async {
        final h = SessionHarness();
        final c = ProviderContainer(overrides: appOverrides(h));
        addTearDown(c.dispose);
        await h.session.restore();
        final provider = signInFlowProvider(w.channel);
        c.listen(provider, (_, _) {});
        h.backend.script(P.phoneCode, [JsonReply(200, phoneCodeJson())]);
        h.backend.script(P.emailCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
        await c.read(provider.notifier).request(w.channel == _phone ? '901234567' : 'ali@test.local');
        final other = w.channel == _phone ? P.emailVerify : P.phoneVerify;
        final gate = h.backend.gates[other] = Gate();
        h.backend.script(other, [JsonReply(200, pairJson(1))]);
        final running = w.channel == _phone
            ? h.session.signInWithEmail(email: 'a@test.local', code: '111111')
            : h.session.signInWithPhone(phone: '+998901234567', code: '111111');
        await c.read(provider.notifier).verify('275093');
        expect(h.backend.calls(w.verify), 0);
        expect(c.read(provider).error, isNull);
        gate.open();
        await running;
        expect(h.session.state.hasSession, isTrue);
      });
    });

    group('by ${w.channel.name}: switched off meanwhile', () {
      Future<void> switchOff(SignInApp app, {bool bothOff = false}) async {
        app.h.backend.script(versionPath, [
          JsonReply(200, versionJson(smsOn: !bothOff && w.channel == _email, emailOn: !bothOff && w.channel == _phone)),
        ]);
        unawaited(app.container.read(appPolicyRepositoryProvider).get());
        await app.transition();
      }

      testWidgets('asking for a code (FEATURE_DISABLED): on the other way, told so, this one no longer offered', (
        tester,
      ) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel, reply: JsonReply(503, errorBody('FEATURE_DISABLED')));
        expect(app.path, w.fallback);
        expect(find.text(w.offText), findsOneWidget);
        expect(find.text('yoki'), findsNothing);
      });

      testWidgets('checking the code (FEATURE_DISABLED): the same, not signed in', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await app.submitCode(w.channel, '275093', JsonReply(503, errorBody('FEATURE_DISABLED')));
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(app.path, w.fallback);
        expect(find.text(w.offText), findsOneWidget);
        expect(find.text('yoki'), findsNothing);
        expect(app.h.session.state.hasSession, isFalse);
      });

      testWidgets('the version check says so on the first step: on the other way, told so', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.open(w.channel);
        await switchOff(app);
        expect(app.path, w.fallback);
        expect(find.text(w.offText), findsOneWidget);
      });

      testWidgets('the version check says so on the code step: on the other way, told once', (tester) async {
        final app = SignInApp(tester);
        await app.start();
        await app.askCode(w.channel);
        await switchOff(app);
        expect(app.path, w.fallback);
        expect(find.byType(SignInCodeScreen), findsNothing);
        expect(find.text(w.offText), findsOneWidget);
      });

      testWidgets('with the other way off too: the closed screen, told so', (tester) async {
        final app = SignInApp(tester);
        app.h.backend.handlers[supportPath] = (_) =>
            JsonReply(200, {'email': null, 'telegram': 'lookly_uz', 'faqUrl': null});
        await app.start();
        await app.askCode(w.channel);
        await switchOff(app, bothOff: true);
        expect(app.path, AtlasRoutes.signInClosed);
        expect(find.text(w.offText), findsOneWidget);
      });
    });
  }

  group('by phone only', () {
    testWidgets('the code screen names the number', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      await app.askCode(_phone);
      expect(find.text(_codeSentTo), findsOneWidget);
    });

    testWidgets('SMS_UNAVAILABLE: the code screen opens all the same, with the note', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      await app.askCode(_phone, reply: JsonReply(503, errorBody('SMS_UNAVAILABLE')));
      expect(find.byType(SignInCodeScreen), findsOneWidget);
      expect(find.textContaining('SMS yuborishda muammo bo‘ldi.'), findsOneWidget);
      expect(tester.widget<TextField>(_key('code.field')).enabled, isTrue);
    });
  });

  testWidgets('changing the way to sign in keeps no code of the other: each has its own', (tester) async {
    final app = SignInApp(tester);
    await app.start();
    await app.askCode(_phone);
    await app.tapAndGo(_key('code.changeContact'));
    await app.askCode(_email);
    expect(app.path, AtlasRoutes.emailSignInCode);
    expect(find.textContaining('+998', findRichText: true), findsNothing);
  });

  group('the phone screen while a code is asked for', () {
    testWidgets('back does nothing until the answer comes (the app stays open); then the code screen', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      await app.open(_phone);
      final system = app.recordSystemCalls();
      final gate = app.h.backend.gates[P.phoneCode] = Gate();
      app.h.backend.script(P.phoneCode, [JsonReply(200, phoneCodeJson())]);
      await tester.enterText(_key('phone.number'), '90 123 45 67');
      await tester.pump();
      final typed = find.descendant(of: _key('phone.number'), matching: find.byType(EditableText));
      final code = find.descendant(of: _key('phone.countryCode'), matching: find.text('+998'));
      expect(tester.widget<EditableText>(typed).style.color, AtlasColors.textPrimary);
      expect(tester.widget<Text>(code).style?.color, AtlasColors.textPrimary);
      await tester.tap(_key('phone.submit'));
      await tester.pump();
      // While the request runs the field is off and looks it: the number and
      // "+998" turn grey.
      expect(tester.widget<EditableText>(typed).style.color, AtlasColors.textSecondary);
      expect(tester.widget<Text>(code).style?.color, AtlasColors.textSecondary);
      // "+998 ⌄" is off too: no country sheet over a running request.
      await tester.tap(_key('phone.countryCode'), warnIfMissed: false);
      await tester.pump();
      expect(_key('phone.countrySheet'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(system, isNot(contains('SystemNavigator.pop')));
      gate.open();
      await app.transition();
      expect(find.byType(SignInCodeScreen), findsOneWidget);
    });
  });

  testWidgets('MAINTENANCE when asking for a code: the maintenance screen, not a message on the phone screen', (
    tester,
  ) async {
    final app = SignInApp(tester);
    await app.start();
    app.h.backend.script(versionPath, [
      JsonReply(200, {
        ...versionJson(),
        'maintenance': {'active': true, 'message': null, 'startsAt': null, 'endsAt': null},
      }),
    ]);
    app.h.backend.script(supportPath, [
      JsonReply(200, {'email': null, 'telegram': null, 'faqUrl': null}),
    ]);
    await app.askCode(
      _phone,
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

  group('why the user is signed out, on the phone screen (R3)', () {
    testWidgets('a block found at startup: the text and the support contacts', (tester) async {
      final app = SignInApp(tester, stored: pair(1, accessTtl: Duration.zero));
      app.h.backend.script(P.refresh, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
      app.h.backend.handlers[supportPath] = (_) =>
          JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
      await app.start();
      expect(find.text(UserMessages.accountBlocked), findsOneWidget);
      expect(_key('phone.support.telegram'), findsOneWidget);
      expect(_key('phone.support.email'), findsOneWidget);
      expect(_key('phone.support.faq'), findsNothing, reason: 'a way not set is not shown');
      await app.tapAndGo(_key('phone.support.telegram'));
      expect(app.opened.single.host, 't.me');
      await tester.pump(app.h.startupWait);
    });

    testWidgets('an expired session: the text, no contacts; a failed request replaces it', (tester) async {
      final app = SignInApp(tester, stored: pair(1, accessTtl: Duration.zero));
      app.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_EXPIRED'))]);
      await app.start();
      const expired = 'Sessiya muddati tugadi. Iltimos, qayta kiring.';
      expect(find.text(expired), findsOneWidget);
      expect(_key('phone.support.telegram'), findsNothing);
      expect(app.h.backend.calls(supportPath), 0);
      await app.askCode(_phone, reply: JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '45'}));
      expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      expect(find.text(expired), findsNothing);
      await tester.pump(app.h.startupWait);
    });

    testWidgets('a block found while signed in: from Home to the phone screen with the text and the contacts', (
      tester,
    ) async {
      final app = SignInApp(tester, stored: pair(1));
      app.h.backend.script(P.me, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
      app.h.backend.handlers[supportPath] = (_) =>
          JsonReply(200, {'email': null, 'telegram': 'lookly_uz', 'faqUrl': null});
      await app.start(expectAt: AtlasRoutes.home);
      await tester.runAsync(app.h.tryMe);
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text(UserMessages.accountBlocked), findsOneWidget);
      expect(_key('phone.support.telegram'), findsOneWidget);
      expect(app.h.session.state.hasSession, isFalse);
    });

    testWidgets('an account that may have been deleted: told so', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      app.container.read(accountMaybeDeletedProvider.notifier).mark();
      await tester.pump();
      expect(find.text('Hisobingiz o‘chirilgan bo‘lishi mumkin. Kira olmasangiz, u o‘chirilgan.'), findsOneWidget);
    });
  });

  group('the first screen waits for the version check (R3)', () {
    testWidgets('an answer within 3 s: the splash, then the phone screen', (tester) async {
      final app = SignInApp(tester);
      final gate = app.h.backend.gates[versionPath] = Gate();
      await app.start(expectAt: AtlasRoutes.splash);
      await tester.pump(const Duration(seconds: 2));
      expect(app.path, AtlasRoutes.splash);
      expect(find.byType(SplashScreen), findsOneWidget);
      gate.open();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('no answer in 3 s: the closed screen, connecting; a late answer opens the sign-in by itself', (
      tester,
    ) async {
      final app = SignInApp(tester);
      final gate = app.h.backend.gates[versionPath] = Gate();
      await app.start(expectAt: AtlasRoutes.splash);
      await tester.pump(const Duration(milliseconds: 2500));
      expect(app.path, AtlasRoutes.splash);
      await tester.pump(const Duration(milliseconds: 600));
      await settle(tester);
      expect(app.path, AtlasRoutes.signInClosed);
      expect(find.text('Ulanmoqda…'), findsOneWidget);
      gate.open();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('no network: said so; "Qayta urinish" with the network back opens the sign-in', (tester) async {
      final app = SignInApp(tester);
      app.h.network.online = false;
      await app.start(version: TransportFailure(DioExceptionType.connectionError), expectAt: AtlasRoutes.signInClosed);
      expect(find.text('Ulanib bo‘lmadi'), findsOneWidget);
      expect(find.text(UserMessages.noNetwork), findsOneWidget);
      app.h.network.online = true;
      app.h.backend.script(versionPath, [JsonReply(200, versionJson(smsOn: false))]);
      await app.tapAndGo(_key('signInClosed.retry'));
      expect(app.path, AtlasRoutes.emailSignIn);
    });
  });

  group('neither way is on', () {
    SignInApp closedApp(WidgetTester tester, {SessionTokens? stored}) {
      final app = SignInApp(tester, stored: stored);
      app.h.backend.handlers[supportPath] = (_) =>
          JsonReply(200, {'email': null, 'telegram': 'lookly_uz', 'faqUrl': null});
      return app;
    }

    testWidgets('closed for now, with the support contacts and no form; opened again, the sign-in shows', (
      tester,
    ) async {
      final app = closedApp(tester);
      await app.start(smsOn: false, emailOn: null, expectAt: AtlasRoutes.signInClosed);
      expect(find.text('Kirish hozircha yopiq'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await app.tapAndGo(_key('signInClosed.support.telegram'));
      expect(app.opened.single.host, 't.me');
      await app.tapAndGo(_key('signInClosed.retry'));
      expect(app.path, AtlasRoutes.signInClosed);
      app.h.backend.script(versionPath, [JsonReply(200, versionJson(smsOn: false))]);
      await app.tapAndGo(_key('signInClosed.retry'));
      expect(app.path, AtlasRoutes.emailSignIn);
    });

    testWidgets('coming back to the app asks again', (tester) async {
      final app = closedApp(tester);
      await app.start(smsOn: false, emailOn: false, expectAt: AtlasRoutes.signInClosed);
      app.h.backend.script(versionPath, [JsonReply(200, versionJson())]);
      await _comeBack(app);
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('it still says why the user is signed out', (tester) async {
      final app = closedApp(tester, stored: pair(1, accessTtl: Duration.zero));
      app.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_EXPIRED'))]);
      await app.start(smsOn: false, emailOn: false, expectAt: AtlasRoutes.signInClosed);
      expect(find.text('Sessiya muddati tugadi. Iltimos, qayta kiring.'), findsOneWidget);
      await tester.pump(app.h.startupWait);
    });
  });
}
