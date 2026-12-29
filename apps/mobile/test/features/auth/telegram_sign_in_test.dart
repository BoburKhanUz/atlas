import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:atlas_mobile/core/widgets/lookly_block_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart';

/// Signing in through the Lookly Telegram bot (docs/plan/TG-telegram-bot.md,
/// TG2) on the real app with a fake backend.

const _stored = 'atlas.telegram.signin.v1';
const _proofLine = 'Bu raqamda hisob bor: u sizniki ekanini faqat bir marta SMS kod bilan tekshiramiz.';
const _telegramOff = 'Telegram orqali kirish hozir ishlamayapti.';
const _notOpened =
    'Telegram ochilmadi. U telefoningizda borligini tekshirib, «Telegramni ochish» tugmasini qayta bosing.';

final _url = Uri.parse('https://t.me/lookly_bot?start=attempt-id-1');

Finder _key(String k) => find.byKey(Key(k));

String? _attempt(SignInApp app) => app.h.kv.values[_stored];
Map<String, Object?> _attemptJson(SignInApp app) => (jsonDecode(_attempt(app)!) as Map).cast<String, Object?>();
Map<String, Object?> _body(SentRequest r) => (jsonDecode(r.bodyText) as Map).cast<String, Object?>();

/// Presses "Telegram orqali kirish", answered with attempt [n].
Future<void> _press(SignInApp app, {FakeReply? reply, int n = 1}) async {
  app.h.backend.script(P.telegramStart, [reply ?? JsonReply(200, telegramStartJson(n))]);
  await app.tapAndGo(_key('telegram.start'));
}

/// Types [code] on the step shown and sends it to [path].
Future<void> _submit(SignInApp app, String code, FakeReply reply, {String path = P.telegramVerify}) async {
  app.h.backend.script(path, [reply]);
  await app.tester.enterText(_key('code.field'), code);
  await app.tapAndGo(_key('code.submit'));
}

/// The app with an attempt started, on the code step.
Future<SignInApp> _onCode(WidgetTester tester, {bool smsOn = true, bool emailOn = true}) async {
  final app = SignInApp(tester);
  await app.start(smsOn: smsOn, emailOn: emailOn, telegramOn: true);
  await _press(app);
  expect(app.path, AtlasRoutes.telegramSignInCode);
  return app;
}

/// On the explanation: the number shared has an account.
Future<SignInApp> _onProof(WidgetTester tester) async {
  final app = await _onCode(tester);
  await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_PROOF_REQUIRED')));
  expect(find.text(_proofLine), findsOneWidget);
  return app;
}

Future<void> _askSms(SignInApp app, {FakeReply? reply}) async {
  app.h.backend.script(P.telegramSmsCode, [reply ?? JsonReply(200, phoneCodeJson())]);
  await app.tapAndGo(_key('telegram.smsCode'));
}

/// The phone ended the app; it is started again [after] a while with what the
/// secure storage holds.
Future<SignInApp> _restart(
  SignInApp old, {
  Duration after = const Duration(minutes: 1),
  bool smsOn = true,
  bool emailOn = true,
  bool telegramOn = true,
  required String expectAt,
}) async {
  await old.tester.pumpWidget(const SizedBox());
  final app = SignInApp(old.tester)..clock = old.clock.add(after);
  app.h.kv.values.addAll(old.h.kv.values);
  await app.start(smsOn: smsOn, emailOn: emailOn, telegramOn: telegramOn, expectAt: expectAt);
  await app.transition();
  return app;
}

void main() {
  group('the button on the first screen', () {
    testWidgets('under the number\'s "Kod olish", above the e-mail; outlined, with the paper plane', (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      final button = tester.widget<LooklyBlockButton>(_key('telegram.start'));
      expect(button.label, 'Telegram orqali kirish');
      expect(button.outlined, isTrue);
      expect(button.glyph, LucideGlyph.send);
      double top(String k) => tester.getTopLeft(_key(k)).dy;
      expect(top('telegram.start'), greaterThan(top('phone.submit')));
      expect(top('phone.toEmail'), greaterThan(top('telegram.start')));
      expect(find.text('yoki'), findsOneWidget);
      // The address is not the first screen then.
      await app.open(ContactChannel.email);
      expect(_key('telegram.start'), findsNothing);
    });

    testWidgets('SMS off: on the address', (tester) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false, telegramOn: true);
      expect(app.path, AtlasRoutes.emailSignIn);
      expect(_key('telegram.start'), findsOneWidget);
      expect(find.text('yoki'), findsOneWidget);
      expect(_key('email.toPhone'), findsNothing);
    });

    testWidgets('not while the server does not say it is on', (tester) async {
      final app = SignInApp(tester);
      await app.start();
      expect(_key('telegram.start'), findsNothing);
    });

    testWidgets('Telegram alone: a screen with nothing but it, not the closed one; back leaves the app', (
      tester,
    ) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false, emailOn: false, telegramOn: true, expectAt: AtlasRoutes.telegramSignIn);
      expect(find.text('Lookly’ga kirish'), findsOneWidget);
      expect(find.text('Telegram botimiz sizga kod yuboradi.'), findsOneWidget);
      final button = tester.widget<LooklyBlockButton>(_key('telegram.start'));
      expect(button.outlined, isFalse, reason: 'the main action here');
      expect(button.glyph, LucideGlyph.send);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('yoki'), findsNothing);
      expect(_key('telegram.legal'), findsOneWidget);
      final calls = app.recordSystemCalls();
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(calls, contains('SystemNavigator.pop'));

      await _press(app);
      expect(app.path, AtlasRoutes.telegramSignInCode);
      await app.tapAndGo(_key('auth.back'));
      expect(app.path, AtlasRoutes.telegramSignIn);
    });

    testWidgets('Telegram alone, and SMS comes back: offered under "yoki"', (tester) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false, emailOn: false, telegramOn: true, expectAt: AtlasRoutes.telegramSignIn);
      app.h.backend.handlers[versionPath] = (_) => JsonReply(200, versionJson(telegramOn: true));
      app.clock = app.clock.add(const Duration(minutes: 1));
      unawaited(app.container.read(featureSwitchesProvider.notifier).recheck(signIn: true));
      await app.transition();
      expect(app.path, AtlasRoutes.telegramSignIn);
      await app.tapAndGo(_key('telegram.toPhone'));
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('nothing on: closed; Telegram comes on: its screen opens by itself', (tester) async {
      final app = SignInApp(tester);
      app.h.backend.script(supportPath, [
        JsonReply(200, {'email': null, 'telegram': null, 'faqUrl': null}),
      ]);
      await app.start(smsOn: false, emailOn: false, expectAt: AtlasRoutes.signInClosed);
      app.h.backend.script(versionPath, [JsonReply(200, versionJson(smsOn: false, emailOn: false, telegramOn: true))]);
      await app.tapAndGo(_key('signInClosed.retry'));
      expect(app.path, AtlasRoutes.telegramSignIn);
    });
  });

  group('starting', () {
    testWidgets('asked for in the app\'s language, unsigned; the link opens and the code step shows the way', (
      tester,
    ) async {
      final app = await _onCode(tester);
      final sent = app.h.backend.to(P.telegramStart).single;
      expect(_body(sent), {'language': 'uz'});
      expect(sent.header('Authorization'), isNull);
      expect(app.opened, [_url]);
      expect(find.text('Telegramdagi kodni kiriting'), findsOneWidget);
      expect(find.text('Lookly botini oching va «Start» («Boshlash») tugmasini bosing.'), findsOneWidget);
      expect(find.text('Bot so‘rasa, «Raqamni ulashish» tugmasini bosing.'), findsOneWidget);
      expect(find.text('Bot yuborgan 6 xonali kodni yozing.'), findsOneWidget);
      expect(find.byType(CodeBoxes), findsOneWidget);
      expect(
        tester.widget<TextField>(_key('code.field')).autofocus,
        isFalse,
        reason: 'the keyboard would hide the steps',
      );

      // The same link again: no second attempt.
      await app.tapAndGo(_key('telegram.open'));
      expect(app.opened, [_url, _url]);
      expect(app.h.backend.to(P.telegramStart), hasLength(1));
    });

    testWidgets('kept in the secure storage before Telegram opens', (tester) async {
      final app = await _onCode(tester);
      expect(_attemptJson(app), {
        'attemptId': 'attempt-id-1',
        'secret': 'attempt-secret-1',
        'url': '$_url',
        'step': 'code',
        'deadline': app.clock.add(const Duration(seconds: 900)).toIso8601String(),
      });
    });

    testWidgets('the storage does not work: the sign-in goes on without it', (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      app.h.kv.failWrites = true;
      await _press(app);
      expect(app.path, AtlasRoutes.telegramSignInCode);
      expect(app.opened, [_url]);
      app.h.kv.failWrites = false;
      await _submit(app, '123456', JsonReply(200, pairJson(1)));
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('nothing can open the link: said so, and the way to open it stays', (tester) async {
      final app = SignInApp(tester)..linksOpen = false;
      await app.start(telegramOn: true);
      await _press(app);
      expect(app.path, AtlasRoutes.telegramSignInCode);
      expect(find.text(_notOpened), findsOneWidget);
      app.linksOpen = true;
      await app.tapAndGo(_key('telegram.open'));
      expect(app.opened, [_url, _url]);
      expect(find.text(_notOpened), findsNothing);
    });

    for (final url in ['http://t.me/lookly_bot?start=x', 'https://example.com/lookly_bot', 'tg://resolve?domain=x']) {
      testWidgets('an answer that is no https link to Telegram ($url) is never opened', (tester) async {
        final app = SignInApp(tester);
        await app.start(telegramOn: true);
        await _press(app, reply: JsonReply(200, {...telegramStartJson(), 'url': url}));
        expect(app.opened, isEmpty);
        expect(app.path, AtlasRoutes.phoneSignIn);
        expect(find.text(UserMessages.unexpected), findsOneWidget);
        expect(_attempt(app), isNull);
      });
    }

    testWidgets('while it is asked for: progress, and nothing else can be pressed', (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      final gate = Gate();
      app.h.backend.handlers[P.telegramStart] = (_) async {
        await gate.future;
        return JsonReply(200, telegramStartJson());
      };
      await tester.ensureVisible(_key('telegram.start'));
      await tester.tap(_key('telegram.start'));
      await tester.pump(const Duration(milliseconds: 50));
      LooklyBlockButton button(String k) => tester.widget<LooklyBlockButton>(_key(k));
      expect(button('telegram.start').loading, isTrue);
      expect(button('phone.submit').onPressed, isNull);
      expect(button('phone.toEmail').onPressed, isNull);
      gate.open();
      await app.transition();
      expect(app.path, AtlasRoutes.telegramSignInCode);
      expect(app.h.backend.to(P.telegramStart), hasLength(1));
    });

    testWidgets('no network, too many tries: said by the button, which works again', (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      await _press(app, reply: TransportFailure(DioExceptionType.connectionError));
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(_key('telegram.error'), findsOneWidget);
      expect(
        tester.getBottomLeft(_key('telegram.error')).dy,
        lessThanOrEqualTo(tester.getTopLeft(_key('telegram.start')).dy),
      );
      await _press(app, reply: JsonReply(429, errorBody('RATE_LIMITED'), headers: {'retry-after': '45'}));
      expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      await _press(app);
      expect(app.path, AtlasRoutes.telegramSignInCode);
    });

    testWidgets('FEATURE_DISABLED: told so, the button goes', (tester) async {
      final app = SignInApp(tester);
      await app.start(telegramOn: true);
      await _press(app, reply: JsonReply(403, errorBody('FEATURE_DISABLED')));
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text(_telegramOff), findsOneWidget);
      expect(_key('telegram.start'), findsNothing);
    });

    testWidgets('FEATURE_DISABLED where Telegram is the only way: the closed screen, told once', (tester) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false, emailOn: false, telegramOn: true, expectAt: AtlasRoutes.telegramSignIn);
      app.h.backend.handlers[versionPath] = (_) => JsonReply(200, versionJson(smsOn: false, emailOn: false));
      app.h.backend.script(supportPath, [
        JsonReply(200, {'email': null, 'telegram': null, 'faqUrl': null}),
      ]);
      await _press(app, reply: JsonReply(403, errorBody('FEATURE_DISABLED')));
      expect(app.path, AtlasRoutes.signInClosed);
      expect(find.text(_telegramOff), findsOneWidget);
    });
  });

  group('the bot\'s code', () {
    testWidgets('right (200): signed in through the session, home; nothing stays in the storage', (tester) async {
      final app = await _onCode(tester);
      await _submit(app, '123456', JsonReply(200, pairJson(1)));
      final sent = app.h.backend.to(P.telegramVerify).single;
      expect(_body(sent), {
        'attemptId': 'attempt-id-1',
        'secret': 'attempt-secret-1',
        'code': '123456',
        'deviceName': 'Test device',
      });
      expect(sent.header('X-Atlas-Client'), 'mobile');
      expect(app.path, AtlasRoutes.home);
      expect(_attempt(app), isNull);
    });

    testWidgets('right, a new account (201): "Yana bir qadam" next', (tester) async {
      final app = SignInApp(tester);
      app.h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true, ageStatus: 'missing'))]);
      await app.start(telegramOn: true, consentRequired: null);
      await _press(app);
      await _submit(app, '123456', JsonReply(201, pairJson(1)));
      expect(app.path, AtlasRoutes.consent);
      expect(find.text('Yana bir qadam'), findsOneWidget);
      expect(_key('consent.birthDate'), findsOneWidget);
      expect(_attempt(app), isNull);
    });

    testWidgets('wrong: the server\'s words with the tries left under red boxes; typing clears them', (tester) async {
      final app = await _onCode(tester);
      const text = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
      await _submit(app, '000000', JsonReply(400, errorBody('PHONE_CODE_INVALID', error: text)));
      expect(app.path, AtlasRoutes.telegramSignInCode);
      expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).rejected, isTrue);
      expect(find.text(text), findsOneWidget);
      await tester.enterText(_key('code.field'), '1');
      await tester.pump();
      expect(tester.widget<CodeBoxes>(find.byType(CodeBoxes)).rejected, isFalse);
      expect(find.text(text), findsNothing);
      expect(_attempt(app), isNotNull);
    });

    testWidgets('fewer than six digits: said, nothing sent', (tester) async {
      final app = await _onCode(tester);
      await tester.enterText(_key('code.field'), '123');
      await app.tapAndGo(_key('code.submit'));
      expect(find.text('Kod 6 ta raqamdan iborat bo‘lishi kerak.'), findsOneWidget);
      expect(app.h.backend.to(P.telegramVerify), isEmpty);
    });

    testWidgets('expired or used up: over; "Yangi kod olish" starts a new one and opens Telegram', (tester) async {
      final app = await _onCode(tester);
      await _submit(app, '123456', JsonReply(400, errorBody('TELEGRAM_SIGN_IN_EXPIRED')));
      expect(find.text('Qaytadan boshlang'), findsOneWidget);
      expect(find.byType(CodeBoxes), findsNothing);
      expect(_attempt(app), isNull);

      await _press(app, reply: TransportFailure(DioExceptionType.connectionError));
      expect(_key('telegram.error'), findsOneWidget);
      await _press(app, n: 2);
      expect(find.byType(CodeBoxes), findsOneWidget);
      expect(app.opened.last, Uri.parse('https://t.me/lookly_bot?start=attempt-id-2'));
      expect(_attemptJson(app)['attemptId'], 'attempt-id-2');
      await _submit(app, '654321', JsonReply(200, pairJson(1)));
      expect(_body(app.h.backend.to(P.telegramVerify).last)['secret'], 'attempt-secret-2');
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('no answer in time, a busy server, too many tries: said, the code still typed, sent again', (
      tester,
    ) async {
      final app = await _onCode(tester);
      for (final reply in [
        TransportFailure(DioExceptionType.receiveTimeout),
        JsonReply(503, errorBody('SESSION_BUSY')),
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'retry-after': '30'}),
      ]) {
        await _submit(app, '123456', reply);
        expect(_key('code.error'), findsOneWidget);
        expect(tester.widget<TextField>(_key('code.field')).controller!.text, '123456');
        expect(_attempt(app), isNotNull);
      }
      expect(find.text('Juda ko‘p urinish. 30 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      app.h.backend.script(P.telegramVerify, [JsonReply(200, pairJson(1))]);
      await app.tapAndGo(_key('code.submit'));
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('of a blocked account: told so, with the support contacts; the attempt is gone', (tester) async {
      final app = await _onCode(tester);
      app.h.backend.script(supportPath, [
        JsonReply(200, {'email': 'support@lookly.uz', 'telegram': null, 'faqUrl': null}),
      ]);
      await _submit(app, '123456', JsonReply(403, errorBody('ACCOUNT_BLOCKED')));
      expect(find.text(UserMessages.accountBlocked), findsOneWidget);
      expect(_key('code.support.email'), findsOneWidget);
      expect(_attempt(app), isNull);
      expect(app.path, AtlasRoutes.telegramSignInCode);
      await app.tapAndGo(_key('auth.back'));
      expect(app.path, AtlasRoutes.phoneSignIn);
    });

    testWidgets('FEATURE_DISABLED: the attempt is left, on the first screen, told so', (tester) async {
      final app = await _onCode(tester);
      await _submit(app, '123456', JsonReply(403, errorBody('FEATURE_DISABLED')));
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(find.text(_telegramOff), findsOneWidget);
      expect(_key('telegram.start'), findsNothing);
      expect(_attempt(app), isNull);
    });

    testWidgets('back, by the chevron and by the system: the first screen, the attempt gone', (tester) async {
      final app = await _onCode(tester);
      await app.tapAndGo(_key('auth.back'));
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(_attempt(app), isNull);
      await _press(app, n: 2);
      expect(app.path, AtlasRoutes.telegramSignInCode);
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(_attempt(app), isNull);
    });

    testWidgets('its time passes on the screen: over', (tester) async {
      final app = await _onCode(tester);
      app.clock = app.clock.add(const Duration(minutes: 15));
      await tester.pump(const Duration(minutes: 15));
      await app.transition();
      expect(find.text('Qaytadan boshlang'), findsOneWidget);
      expect(_attempt(app), isNull);
    });
  });

  group('the one-time SMS proof', () {
    testWidgets('why, a code by SMS, and signed in; ten new minutes from the refusal', (tester) async {
      final app = await _onCode(tester);
      app.clock = app.clock.add(const Duration(minutes: 9));
      await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_PROOF_REQUIRED')));
      expect(find.text(_proofLine), findsOneWidget);
      expect(app.h.backend.to(P.telegramSmsCode), isEmpty, reason: 'an SMS only when the user asks');
      expect(_attemptJson(app)['step'], 'proof');
      expect(_attemptJson(app)['deadline'], app.clock.add(const Duration(minutes: 10)).toIso8601String());

      await _askSms(app);
      final asked = app.h.backend.to(P.telegramSmsCode).single;
      expect(_body(asked), {'attemptId': 'attempt-id-1', 'secret': 'attempt-secret-1'});
      expect(find.textContaining('+998 90 123 45 67', findRichText: true), findsOneWidget);
      expect(_key('code.changeContact'), findsNothing, reason: 'the number is the one shared');
      expect(_attemptJson(app), containsPair('phone', '+998901234567'));
      expect(_attemptJson(app), containsPair('step', 'smsCode'));

      await _submit(app, '654321', JsonReply(200, pairJson(1)), path: P.telegramSmsVerify);
      final sent = app.h.backend.to(P.telegramSmsVerify).single;
      expect(_body(sent), {
        'attemptId': 'attempt-id-1',
        'secret': 'attempt-secret-1',
        'code': '654321',
        'deviceName': 'Test device',
      });
      expect(sent.header('X-Atlas-Client'), 'mobile');
      expect(app.path, AtlasRoutes.home);
      expect(_attempt(app), isNull);
    });

    testWidgets('the refusal lost on its way: the same code sent again leads to the SMS step', (tester) async {
      final app = await _onCode(tester);
      await _submit(app, '123456', TransportFailure(DioExceptionType.receiveTimeout));
      expect(find.text(_proofLine), findsNothing);
      await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_PROOF_REQUIRED')));
      expect(find.text(_proofLine), findsOneWidget);
      expect(_attemptJson(app)['step'], 'proof');
      await _askSms(app);
      await _submit(app, '654321', JsonReply(200, pairJson(1)), path: P.telegramSmsVerify);
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('the number proven by SMS for the first time (200): "Yana bir qadam" again', (tester) async {
      final app = SignInApp(tester);
      app.h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true, ageStatus: 'missing'))]);
      await app.start(telegramOn: true, consentRequired: null);
      await _press(app);
      await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_PROOF_REQUIRED')));
      await _askSms(app);
      await _submit(app, '654321', JsonReply(200, pairJson(1)), path: P.telegramSmsVerify);
      expect(app.path, AtlasRoutes.consent);
      expect(_key('consent.birthDate'), findsOneWidget);
      expect(_attempt(app), isNull);
    });

    testWidgets('a wrong SMS code, then a new one once the countdown ends', (tester) async {
      final app = await _onProof(tester);
      await _askSms(app);
      const text = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
      await _submit(
        app,
        '000000',
        JsonReply(400, errorBody('PHONE_CODE_INVALID', error: text)),
        path: P.telegramSmsVerify,
      );
      expect(find.text(text), findsOneWidget);
      app.clock = app.clock.add(const Duration(seconds: 61));
      await tester.pump(const Duration(seconds: 61));
      await app.tapAndGo(_key('code.resend'));
      expect(app.h.backend.to(P.telegramSmsCode), hasLength(2));
      expect(_attemptJson(app)['resendAt'], app.clock.add(const Duration(seconds: 60)).toIso8601String());
    });

    testWidgets('back from the SMS code: the reason again; the code still counts down, so no second SMS', (
      tester,
    ) async {
      final app = await _onProof(tester);
      await _askSms(app);
      await app.tapAndGo(_key('auth.back'));
      expect(find.text(_proofLine), findsOneWidget);
      expect(_attempt(app), isNotNull);
      await app.tapAndGo(_key('telegram.smsCode'));
      expect(app.h.backend.to(P.telegramSmsCode), hasLength(1));
      expect(find.byType(CodeBoxes), findsOneWidget);
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(find.text(_proofLine), findsOneWidget);
      await tester.binding.handlePopRoute();
      await app.transition();
      expect(app.path, AtlasRoutes.phoneSignIn);
      expect(_attempt(app), isNull);
    });

    testWidgets('it is not known whether the SMS left: the code step, without a number it does not know', (
      tester,
    ) async {
      final app = await _onProof(tester);
      await _askSms(app, reply: JsonReply(503, errorBody('SMS_UNAVAILABLE')));
      expect(find.text('Raqamingizga SMS kod so‘raldi.'), findsOneWidget);
      expect(find.textContaining('SMS yuborishda muammo bo‘ldi.'), findsOneWidget);
      await _submit(app, '654321', JsonReply(200, pairJson(1)), path: P.telegramSmsVerify);
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('too many SMS, no network: said on the explanation, which can ask again', (tester) async {
      final app = await _onProof(tester);
      await _askSms(app, reply: JsonReply(429, errorBody('RATE_LIMITED'), headers: {'retry-after': '45'}));
      expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      expect(find.text(_proofLine), findsOneWidget);
      await _askSms(app, reply: JsonReply(503, errorBody('SESSION_BUSY')));
      expect(find.byKey(const Key('telegram.smsCode')), findsOneWidget, reason: 'nothing was sent');
      expect(find.text('Server band. Bir necha soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      expect(find.byType(CodeBoxes), findsNothing);
      expect(_attempt(app), isNotNull);
      await _askSms(app);
      expect(find.byType(CodeBoxes), findsOneWidget);
    });

    for (final (what, ask) in [('asking for the SMS', true), ('checking its code', false)]) {
      testWidgets('the attempt is over when $what: start again', (tester) async {
        final app = await _onProof(tester);
        final over = JsonReply(400, errorBody('TELEGRAM_SIGN_IN_EXPIRED'));
        await _askSms(app, reply: ask ? over : null);
        if (!ask) await _submit(app, '654321', over, path: P.telegramSmsVerify);
        expect(find.text('Qaytadan boshlang'), findsOneWidget);
        expect(_attempt(app), isNull);
      });

      testWidgets('FEATURE_DISABLED when $what, SMS is off: told plainly, with the e-mail', (tester) async {
        final app = await _onProof(tester);
        final off = JsonReply(403, errorBody('FEATURE_DISABLED'));
        if (!ask) await _askSms(app);
        app.h.backend.handlers[versionPath] = (_) => JsonReply(200, versionJson(smsOn: false, telegramOn: true));
        ask ? await _askSms(app, reply: off) : await _submit(app, '654321', off, path: P.telegramSmsVerify);
        expect(find.text('SMS hozir ishlamayapti'), findsOneWidget);
        expect(app.path, AtlasRoutes.telegramSignInCode);
        expect(_attempt(app), isNull);
        await app.tapAndGo(_key('telegram.toEmail'));
        expect(app.path, AtlasRoutes.emailSignIn);
      });

      testWidgets('FEATURE_DISABLED when $what, Telegram is off: the first screen, told so', (tester) async {
        final app = await _onProof(tester);
        final off = JsonReply(403, errorBody('FEATURE_DISABLED'));
        if (!ask) await _askSms(app);
        app.h.backend.handlers[versionPath] = (_) => JsonReply(200, versionJson());
        ask ? await _askSms(app, reply: off) : await _submit(app, '654321', off, path: P.telegramSmsVerify);
        expect(app.path, AtlasRoutes.phoneSignIn);
        expect(find.text(_telegramOff), findsOneWidget);
        expect(_attempt(app), isNull);
      });
    }

    testWidgets('a blocked account found by the SMS code: the contacts, the attempt gone', (tester) async {
      final app = await _onProof(tester);
      await _askSms(app);
      app.h.backend.script(supportPath, [
        JsonReply(200, {'email': 'support@lookly.uz', 'telegram': null, 'faqUrl': null}),
      ]);
      await _submit(app, '654321', JsonReply(403, errorBody('ACCOUNT_BLOCKED')), path: P.telegramSmsVerify);
      expect(_key('code.support.email'), findsOneWidget);
      expect(_attempt(app), isNull);
      await app.tapAndGo(_key('auth.back'));
      expect(app.path, AtlasRoutes.phoneSignIn);
    });
  });

  group('the number has an account and SMS is off (TELEGRAM_NOT_LINKED)', () {
    testWidgets('e-mail sign-in on: said plainly, with a way to it', (tester) async {
      final app = await _onCode(tester, smsOn: false);
      await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_NOT_LINKED')));
      expect(find.text('SMS hozir ishlamayapti'), findsOneWidget);
      expect(find.textContaining('Hisobingizga email ulangan bo‘lsa, email bilan kiring.'), findsOneWidget);
      expect(_attempt(app), isNull);
      await app.tapAndGo(_key('telegram.toEmail'));
      expect(app.path, AtlasRoutes.emailSignIn);
    });

    testWidgets('no e-mail either: to try later, back to the first screen', (tester) async {
      final app = SignInApp(tester);
      await app.start(smsOn: false, emailOn: false, telegramOn: true, expectAt: AtlasRoutes.telegramSignIn);
      await _press(app);
      await _submit(app, '123456', JsonReply(409, errorBody('TELEGRAM_NOT_LINKED')));
      expect(_key('telegram.toEmail'), findsNothing);
      expect(find.textContaining('Birozdan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
      await app.tapAndGo(_key('telegram.leave'));
      expect(app.path, AtlasRoutes.telegramSignIn);
    });
  });

  group('the phone ended the app while Telegram was in front', () {
    testWidgets('the code step again, with the same link; the code signs in', (tester) async {
      final app = await _restart(await _onCode(tester), expectAt: AtlasRoutes.telegramSignInCode);
      expect(find.byType(CodeBoxes), findsOneWidget);
      expect(app.opened, isEmpty, reason: 'Telegram opens only when asked');
      await app.tapAndGo(_key('telegram.open'));
      expect(app.opened, [_url]);
      await _submit(app, '123456', JsonReply(200, pairJson(1)));
      expect(_body(app.h.backend.to(P.telegramVerify).single)['secret'], 'attempt-secret-1');
      expect(app.path, AtlasRoutes.home);
      expect(_attempt(app), isNull);
    });

    testWidgets('before the SMS was asked for: its explanation', (tester) async {
      await _restart(await _onProof(tester), expectAt: AtlasRoutes.telegramSignInCode);
      expect(find.text(_proofLine), findsOneWidget);
    });

    testWidgets('on the SMS code: the number and the rest of the countdown', (tester) async {
      final old = await _onProof(tester);
      await _askSms(old);
      final app = await _restart(old, after: const Duration(seconds: 20), expectAt: AtlasRoutes.telegramSignInCode);
      expect(find.textContaining('+998 90 123 45 67', findRichText: true), findsOneWidget);
      expect(app.container.read(telegramProofFlowProvider.notifier).resendWait(), const Duration(seconds: 40));
      expect(app.h.backend.to(P.telegramSmsCode), isEmpty);
      await _submit(app, '654321', JsonReply(200, pairJson(1)), path: P.telegramSmsVerify);
      expect(app.path, AtlasRoutes.home);
    });

    testWidgets('its time has passed: the first screen, nothing kept', (tester) async {
      final app = await _restart(
        await _onCode(tester),
        after: const Duration(minutes: 15),
        expectAt: AtlasRoutes.phoneSignIn,
      );
      expect(_attempt(app), isNull);
    });

    testWidgets('Telegram is off now: the first screen; signing in by SMS removes the attempt', (tester) async {
      final app = await _restart(await _onCode(tester), telegramOn: false, expectAt: AtlasRoutes.phoneSignIn);
      await app.askCode(ContactChannel.phone);
      await app.submitCode(ContactChannel.phone, '123456', JsonReply(200, pairJson(1)));
      expect(app.path, AtlasRoutes.home);
      expect(_attempt(app), isNull);
    });

    for (final (what, stored) in [
      ('no JSON', 'not json'),
      ('half of it', '{"attemptId":"a"}'),
      (
        'a deadline far ahead (the phone\'s clock was set back)',
        jsonEncode({...telegramStartJson(), 'step': 'code', 'deadline': '2027-12-08T10:00:00.000Z'}),
      ),
      (
        'a link that is not Telegram\'s',
        jsonEncode({
          ...telegramStartJson(),
          'url': 'https://example.com',
          'step': 'code',
          'deadline': '2026-12-08T10:05:00.000Z',
        }),
      ),
    ]) {
      testWidgets('$what in the storage: the first screen, removed', (tester) async {
        final app = SignInApp(tester);
        app.h.kv.values[_stored] = stored;
        await app.start(telegramOn: true);
        expect(_attempt(app), isNull);
      });
    }

    testWidgets('someone is signed in at the start: it is removed', (tester) async {
      final app = SignInApp(tester, stored: livePair(1));
      app.h.kv.values[_stored] = jsonEncode({
        ...telegramStartJson(),
        'step': 'code',
        'deadline': '2026-12-08T10:05:00.000Z',
      });
      await app.start(telegramOn: true, expectAt: AtlasRoutes.home);
      expect(_attempt(app), isNull);
    });
  });

  testWidgets('neither the secret, the link nor a code is ever logged', (tester) async {
    final lines = <String>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    try {
      final app = SignInApp(tester)..linksOpen = false;
      await app.start(telegramOn: true);
      await _press(app);
      lines.add('${app.container.read(telegramSignInProvider)}');
      lines.add('${app.container.read(telegramSignInProvider).attempt}');
      await _submit(app, '111222', JsonReply(400, errorBody('PHONE_CODE_INVALID')));
      await _submit(app, '333444', JsonReply(409, errorBody('TELEGRAM_PROOF_REQUIRED')));
      await _askSms(app);
      await _submit(app, '555666', JsonReply(400, errorBody('TELEGRAM_SIGN_IN_EXPIRED')), path: P.telegramSmsVerify);
    } finally {
      debugPrint = print;
    }
    expect(lines.where((l) => l.contains('telegram/verify')), isNotEmpty, reason: 'the log was read');
    for (final secret in ['attempt-secret', 'attempt-id', 't.me', '111222', '333444', '555666', '90123']) {
      expect(lines.where((l) => l.contains(secret)), isEmpty, reason: secret);
    }
  });
}
