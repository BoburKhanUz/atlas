import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/features/auth/data/email_code_repository.dart';
import 'package:atlas_mobile/features/auth/domain/email_code_sent.dart';
import 'package:atlas_mobile/features/auth/presentation/forgot_password_controller.dart';
import 'package:atlas_mobile/features/auth/presentation/register_controller.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// An e-mail code repository whose requests fail with something that is
/// not an API failure (a bug in the app, not a refusal of the server).
class _BrokenCodeRepository implements EmailCodeRepository {
  @override
  Future<EmailCodeSent> requestRegisterCode(String email) async => throw StateError('broken');

  @override
  Future<EmailCodeSent> requestPasswordResetCode(String email) async => throw StateError('broken');

  @override
  Future<void> resetPassword({required String email, required String code, required String password}) async =>
      throw StateError('broken');
}

/// The app's providers on a fake backend, signed out (or signed in with
/// [stored]); the e-mail code's countdown runs on [now].
class _Auth {
  _Auth({List<Override> extra = const [], SessionTokens? stored}) : h = SessionHarness(stored: stored) {
    c = ProviderContainer(
      overrides: [...appOverrides(h), emailCodeClockProvider.overrideWithValue(() => now), ...extra],
    );
    addTearDown(c.dispose);
    // The controllers are auto-disposed: keep them alive as a screen would.
    _screens = [
      c.listen(loginControllerProvider, (_, _) {}),
      c.listen(registerControllerProvider, (_, _) {}),
      c.listen(forgotPasswordControllerProvider, (_, _) {}),
      // The register screen keeps the documents loaded while it is open.
      c.listen(legalDocumentsProvider, (_, _) {}),
    ];
  }

  late final List<ProviderSubscription<Object?>> _screens;

  /// The screens close: the auto-disposed controllers go away (the
  /// documents stay loaded, so a pending load can still finish).
  Future<void> leave() async {
    for (final s in _screens.take(3)) {
      s.close();
    }
    await pumpEventQueue();
  }

  final SessionHarness h;
  late final ProviderContainer c;
  DateTime now = DateTime.utc(2026, 12, 22, 10);

  Future<void> start() => h.session.restore();

  /// The owner's e-mail code switch as the server last said it.
  void emailCode({required bool on}) =>
      c.read(featureSwitchesProvider.notifier).apply(AppFeatures(emailVerification: on));

  RegisterController get register => c.read(registerControllerProvider.notifier);
  RegisterState get registerState => c.read(registerControllerProvider);
  ForgotPasswordController get reset => c.read(forgotPasswordControllerProvider.notifier);
  ForgotPasswordState get resetState => c.read(forgotPasswordControllerProvider);

  Map<String, Object?> body(String path, [int i = 0]) =>
      jsonDecode(h.backend.to(path)[i].bodyText) as Map<String, Object?>;
}

const _legalChanged = 'Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang.';

final _adult = DateTime(1998, 3, 15);

void main() {
  group('LoginController', () {
    test('signs in with the e-mail trimmed; no error', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.login, [JsonReply(200, pairJson(1))]);
      await a.c.read(loginControllerProvider.notifier).submit(email: '  a@test.local ', password: 'pw-1');
      expect(jsonDecode(a.h.backend.to(P.login).single.bodyText), containsPair('email', 'a@test.local'));
      expect(a.h.session.state, isA<Authenticated>());
      expect(a.c.read(loginControllerProvider).error, isNull);
    });

    test('wrong credentials: the sign-in message, not blocked', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.login, [JsonReply(401, errorBody('UNAUTHORIZED'))]);
      await a.c.read(loginControllerProvider.notifier).submit(email: 'a@test.local', password: 'bad');
      final s = a.c.read(loginControllerProvider);
      expect(s.error, 'Email yoki parol noto‘g‘ri.');
      expect(s.blocked, isFalse);
    });

    test('a blocked account is marked so the screen shows the support contacts', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.login, [JsonReply(403, errorBody('ACCOUNT_BLOCKED', error: 'Hisobingiz bloklangan.'))]);
      await a.c.read(loginControllerProvider.notifier).submit(email: 'a@test.local', password: 'pw-1');
      final s = a.c.read(loginControllerProvider);
      expect(s.blocked, isTrue);
      expect(s.error, isNotNull);
    });

    test('a new attempt clears the previous error', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.login, [JsonReply(401, errorBody('UNAUTHORIZED')), JsonReply(200, pairJson(1))]);
      final login = a.c.read(loginControllerProvider.notifier);
      await login.submit(email: 'a@test.local', password: 'bad');
      expect(a.c.read(loginControllerProvider).error, isNotNull);
      await login.submit(email: 'a@test.local', password: 'pw-1');
      expect(a.c.read(loginControllerProvider).error, isNull);
    });

    test('a failure that is not from the server still ends in an error', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.handlers[P.login] = (_) => throw StateError('a bug');
      await a.c.read(loginControllerProvider.notifier).submit(email: 'a@test.local', password: 'pw-1');
      expect(a.c.read(loginControllerProvider).error, isNotNull);
      expect(a.h.session.state, isNot(isA<Authenticated>()));
    });

    test('a second tap while signing in sends nothing more and shows no error', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.login, [JsonReply(200, pairJson(1))]);
      final login = a.c.read(loginControllerProvider.notifier);
      final first = login.submit(email: 'a@test.local', password: 'pw-1');
      await login.submit(email: 'a@test.local', password: 'pw-1');
      await first;
      expect(a.h.backend.calls(P.login), 1);
      expect(a.c.read(loginControllerProvider).error, isNull);
      expect(a.h.session.state, isA<Authenticated>());
    });
  });

  group('screen closed while a request runs', () {
    test('sign-in: the late answer touches no disposed state', () async {
      final a = _Auth();
      await a.start();
      final answer = Completer<FakeReply>();
      a.h.backend.handlers[P.login] = (_) => answer.future;
      final running = a.c.read(loginControllerProvider.notifier).submit(email: 'a@test.local', password: 'bad');
      await pumpEventQueue();
      await a.leave();
      answer.complete(JsonReply(401, errorBody('UNAUTHORIZED')));
      await running; // throws if the disposed notifier's state is set
    });

    test('registration: closing during the documents load sends nothing', () async {
      final a = _Auth();
      await a.start();
      final documents = Completer<FakeReply>();
      a.h.backend.handlers[P.legal] = (_) => documents.future;
      a.c.invalidate(legalDocumentsProvider);
      final running = a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      await pumpEventQueue();
      await a.leave();
      documents.complete(JsonReply(200, legalJson()));
      await running;
      expect(a.h.backend.calls(P.register), 0);
    });

    test('registration: closing during the documents load says nothing was sent', () async {
      final a = _Auth();
      await a.start();
      final documents = Completer<FakeReply>();
      a.h.backend.handlers[P.legal] = (_) => documents.future;
      a.c.invalidate(legalDocumentsProvider);
      final running = a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      await pumpEventQueue();
      await a.leave();
      documents.complete(JsonReply(200, legalJson()));
      expect(await running, RegisterSubmit.notSent);
      expect(a.h.backend.calls(P.register), 0);
    });

    test('reset code: the late answer touches no disposed state', () async {
      final a = _Auth();
      await a.start();
      final answer = Completer<FakeReply>();
      a.h.backend.handlers[P.passwordCode] = (_) => answer.future;
      final running = a.reset.requestCode('ali@test.local');
      await pumpEventQueue();
      await a.leave();
      answer.complete(JsonReply(200, emailCodeJson('ali@test.local')));
      expect(await running, isFalse); // throws if the disposed notifier's state is set
    });

    test('registration code: the late answer touches no disposed state', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      final answer = Completer<FakeReply>();
      a.h.backend.handlers[P.registerCode] = (_) => answer.future;
      final running = a.register.submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      await pumpEventQueue();
      await pumpEventQueue();
      await a.leave();
      answer.complete(JsonReply(200, emailCodeJson('n@test.local')));
      expect(await running, RegisterSubmit.notSent);
      expect(a.h.backend.calls(P.register), 0);
    });
  });

  group('RegisterController', () {
    test('under 18: asked about first; confirmed, nothing is loaded or sent', () async {
      final a = _Auth(extra: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4))]);
      await a.start();
      final legalLoads = a.h.backend.calls(P.legal);
      Future<RegisterSubmit> submit(DateTime birthDate, {bool confirmed = false}) => a.register.submit(
        email: 'n@test.local',
        password: 'long-enough-pw1',
        birthDate: birthDate,
        ageConfirmed: confirmed,
      );
      expect(await submit(DateTime(2008, 12, 4)), RegisterSubmit.confirmAge);
      expect(await submit(DateTime(2008, 12, 4), confirmed: true), RegisterSubmit.tooYoung);
      expect(await submit(DateTime(1990)), RegisterSubmit.tooYoung, reason: 'an older date right after does not pass');
      expect(a.h.backend.calls(P.register), 0);
      expect(a.h.backend.calls(P.legal), legalLoads);
      expect(a.h.kv.values.toString(), isNot(contains('2008')), reason: 'the date typed is not kept');
    });

    test('18 today: registers with the loaded version and the date, no name (the form asks none)', () async {
      final a = _Auth(extra: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4))]);
      await a.start();
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      final outcome = await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: ' n@test.local', password: 'long-enough-pw1', birthDate: DateTime(2008, 12, 3));
      expect(outcome, RegisterSubmit.sent);
      final body = jsonDecode(a.h.backend.to(P.register).single.bodyText) as Map<String, Object?>;
      expect(body['email'], 'n@test.local');
      expect(body.containsKey('name'), isFalse);
      expect(body['birthDate'], '2008-12-03');
      expect(body['acceptedLegalVersion'], '2026-10-17-draft');
      expect(a.h.session.state, isA<Authenticated>());
      final s = a.c.read(registerControllerProvider);
      expect(s.error, isNull);
      expect(s.loadingLegal, isFalse);
    });

    test('documents changed since loading: the error, a consent reset, the documents reloaded', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [
        JsonReply(
          400,
          errorBody(
            'VALIDATION_ERROR',
            details: [
              {'path': 'acceptedLegalVersion', 'message': _legalChanged},
            ],
          ),
        ),
      ]);
      await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      final legalLoads = a.h.backend.calls(P.legal);
      final s = a.c.read(registerControllerProvider);
      expect(s.error, _legalChanged);
      expect(s.consentResets, 1);
      // The documents were dropped: reading them asks the server again.
      await a.c.read(legalDocumentsProvider.future);
      expect(a.h.backend.calls(P.legal), greaterThan(legalLoads));
    });

    test('an e-mail already registered: its message; the consent stays ticked', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [JsonReply(409, errorBody('CONFLICT'))]);
      await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      final s = a.c.read(registerControllerProvider);
      expect(s.error, 'Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.');
      expect(s.consentResets, 0);
    });
  });

  group('RegisterController failures', () {
    test('a failure that is not from the server still ends in an error, the documents loaded', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.handlers[P.register] = (_) => throw StateError('a bug');
      await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      final s = a.c.read(registerControllerProvider);
      expect(s.error, isNotNull);
      expect(s.loadingLegal, isFalse);
    });

    test('documents that cannot be loaded end in an error, nothing registered', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.handlers[P.legal] = (_) => throw StateError('a bug');
      await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      final s = a.c.read(registerControllerProvider);
      expect(s.error, isNotNull);
      expect(s.loadingLegal, isFalse);
      expect(a.h.backend.calls(P.register), 0);
    });
  });

  group('RegisterController outcome', () {
    test('sent and refused: sent, the refusal in the state', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [JsonReply(409, errorBody('CONFLICT'))]);
      final outcome = await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      expect(outcome, RegisterSubmit.sent);
      expect(a.h.backend.calls(P.register), 1);
    });

    test('a second tap while registering: nothing more was sent', () async {
      final a = _Auth();
      await a.start();
      final gate = a.h.backend.gates[P.register] = Gate();
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      final ctl = a.c.read(registerControllerProvider.notifier);
      final first = ctl.submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      await pumpEventQueue();
      expect(
        await ctl.submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult),
        RegisterSubmit.notSent,
      );
      gate.open();
      expect(await first, RegisterSubmit.sent);
      expect(a.h.backend.calls(P.register), 1);
    });

    test('documents that cannot be loaded: nothing was sent, the state says why', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.handlers[P.legal] = (_) => throw StateError('a bug');
      final outcome = await a.c
          .read(registerControllerProvider.notifier)
          .submit(email: 'n@test.local', password: 'long-enough-pw1', birthDate: _adult);
      expect(outcome, RegisterSubmit.notSent);
      expect(a.c.read(registerControllerProvider).error, isNotNull);
      expect(a.h.backend.calls(P.register), 0);
    });
  });

  group('RegisterController with the e-mail code (B9)', () {
    const ok = 'long-enough-pw1';

    test('switch off: registration is sent at once, without a code, as before', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.sent);
      expect(a.h.backend.calls(P.registerCode), 0);
      expect(a.body(P.register).containsKey('emailCode'), isFalse);
      expect(a.h.session.state, isA<Authenticated>());
    });

    test('switch on: a code is asked for the trimmed address; nothing is registered yet', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local', resendAfterSeconds: 45))]);
      expect(
        await a.register.submit(email: '  N@test.local ', password: ok, birthDate: _adult),
        RegisterSubmit.codeSent,
      );
      expect(a.body(P.registerCode), {'email': 'N@test.local'});
      expect(a.h.backend.calls(P.register), 0);
      final step = a.registerState.code!;
      expect(step.email, 'n@test.local', reason: 'as the server stores it');
      expect(step.resendWait(a.now), const Duration(seconds: 45));
      expect(a.registerState.requestingCode, isFalse);
      expect(a.registerState.error, isNull);
    });

    test('the right code registers with the form and the code; the session signs in', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: DateTime(2000, 5, 6));
      await a.register.verify('123456');
      expect(a.body(P.register), {
        'email': 'n@test.local',
        'password': ok,
        'deviceName': 'Test device',
        'acceptedLegalVersion': '2026-10-17-draft',
        'ageConfirmed': true,
        'aiProcessingConsent': false,
        'crossBorderConsent': false,
        'birthDate': '2000-05-06',
        'emailCode': '123456',
        // The app's language, kept with the new account (M3).
        'language': 'uz',
      });
      expect(a.h.session.state, isA<Authenticated>());
    });

    test('fewer than six digits: said under the boxes, nothing sent', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.verify('12345');
      expect(a.registerState.code!.error, 'Kod 6 ta raqamdan iborat bo‘lishi kerak.');
      expect(a.h.backend.calls(P.register), 0);
    });

    test('a wrong code: the boxes marked with the server\'s words (the tries left); typing clears it', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [
        JsonReply(
          400,
          errorBody('EMAIL_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.'),
        ),
      ]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.verify('000000');
      final step = a.registerState.code!;
      expect(step.codeRejected, isTrue);
      expect(step.error, 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.');
      expect(step.busy, isFalse);
      expect(a.h.session.state, isNot(isA<Authenticated>()));
      a.register.codeEdited();
      expect(a.registerState.code!.codeRejected, isFalse);
      expect(a.registerState.code!.error, isNull);
    });

    test('an expired code empties the boxes and says to ask for a new one', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      final resets = a.registerState.code!.codeResets;
      await a.register.verify('123456');
      final step = a.registerState.code!;
      expect(step.codeResets, resets + 1);
      expect(step.codeRejected, isFalse);
      expect(step.error, 'Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.');
    });

    test('too many wrong codes: how long to wait, from Retry-After', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '120'}),
      ]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.verify('123456');
      expect(a.registerState.code!.error, 'Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.');
    });

    test('no network at the code check: said, and "Tasdiqlash" tries again', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [TransportFailure(DioExceptionType.connectionError), JsonReply(201, pairJson(1))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.verify('123456');
      expect(a.registerState.code!.error, isNotNull);
      expect(a.registerState.code!.busy, isFalse);
      await a.register.verify('123456');
      expect(a.h.session.state, isA<Authenticated>());
    });

    test('an address with an account: the form\'s "email taken" message, no code screen', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(409, errorBody('CONFLICT'))]);
      expect(await a.register.submit(email: 'a@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.registerState.error, 'Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.');
      expect(a.registerState.code, isNull);
    });

    test('codes asked too often: how long to wait; no network: said, and the form can try again', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '45'}),
        TransportFailure(DioExceptionType.connectionError),
        JsonReply(200, emailCodeJson('n@test.local')),
      ]);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.registerState.error, 'Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.');
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.registerState.error, isNotNull);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.codeSent);
      expect(a.registerState.error, isNull);
    });

    test('a failure that is not from the server still ends in an error, never stuck busy', () async {
      final a = _Auth(extra: [emailCodeRepositoryProvider.overrideWithValue(_BrokenCodeRepository())]);
      await a.start();
      a.emailCode(on: true);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.registerState.requestingCode, isFalse);
      expect(a.registerState.error, isNotNull);
    });

    test('back to the form and on again with the same address while the countdown runs: no new code', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      a.register.changeEmail();
      a.now = a.now.add(const Duration(seconds: 20));
      expect(
        await a.register.submit(email: 'N@test.local', password: 'another-pw2', birthDate: _adult),
        RegisterSubmit.codeSent,
      );
      expect(a.h.backend.calls(P.registerCode), 1);
      // Another address asks again.
      a.register.changeEmail();
      expect(await a.register.submit(email: 'm@test.local', password: ok, birthDate: _adult), RegisterSubmit.codeSent);
      expect(a.h.backend.calls(P.registerCode), 2);
    });

    test('the form as changed on the way back is what registers', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      a.register.changeEmail();
      await a.register.submit(email: 'n@test.local', password: 'another-pw2', birthDate: _adult);
      await a.register.verify('123456');
      expect(a.body(P.register)['password'], 'another-pw2');
    });

    test('resend: only after the countdown; a new code empties the boxes and restarts it', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.resend();
      expect(a.h.backend.calls(P.registerCode), 1, reason: 'still counting down');
      final resets = a.registerState.code!.codeResets;
      a.now = a.now.add(const Duration(seconds: 60));
      await a.register.resend();
      expect(a.h.backend.calls(P.registerCode), 2);
      expect(a.registerState.code!.codeResets, resets + 1);
      expect(a.registerState.code!.resendWait(a.now), const Duration(seconds: 60));
    });

    test('the server says the code is off (FEATURE_DISABLED): the app learns it and registers without', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.sent);
      expect(a.c.read(featureSwitchesProvider).emailVerification, isFalse);
      expect(a.body(P.register).containsKey('emailCode'), isFalse);
      expect(a.h.session.state, isA<Authenticated>());
    });

    test(
      'the server asks for a code the app did not know of: the switches are read again and a code asked for',
      () async {
        final a = _Auth();
        await a.start();
        a.h.backend.script(P.register, [
          JsonReply(
            400,
            errorBody(
              'VALIDATION_ERROR',
              details: [
                {'path': 'emailCode', 'message': 'Emailga yuborilgan kodni kiriting.'},
              ],
            ),
          ),
        ]);
        a.h.backend.script('/api/v1/app/version', [
          JsonReply(200, {
            'minimumVersion': null,
            'features': {'stylist': true, 'colorProfile': true, 'emailVerification': true},
          }),
        ]);
        a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
        expect(
          await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult),
          RegisterSubmit.codeSent,
        );
        expect(a.c.read(featureSwitchesProvider).emailVerification, isTrue);
        expect(a.registerState.code?.email, 'n@test.local');
      },
    );

    test('the documents changed after they were accepted: back to the form, the box unticked', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      a.h.backend.script(P.register, [
        JsonReply(
          400,
          errorBody(
            'VALIDATION_ERROR',
            details: [
              {'path': 'acceptedLegalVersion', 'message': _legalChanged},
            ],
          ),
        ),
      ]);
      await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await a.register.verify('123456');
      final s = a.registerState;
      expect(s.backToForm, 1);
      expect(s.consentResets, 1);
      expect(s.error, _legalChanged);
      expect(s.code!.error, isNull);
    });

    Map<String, Object?> versionWith({required bool emailCode}) => {
      'minimumVersion': null,
      'features': {'stylist': true, 'colorProfile': true, 'emailVerification': emailCode},
    };

    JsonReply missingCode() => JsonReply(
      400,
      errorBody(
        'VALIDATION_ERROR',
        details: [
          {'path': 'emailCode', 'message': 'Emailga yuborilgan kodni kiriting.'},
        ],
      ),
    );

    Future<_Auth> onCodeScreen() async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.codeSent);
      return a;
    }

    for (final (what, reply, words) in [
      (
        'the address taken meanwhile (CONFLICT)',
        JsonReply(409, errorBody('CONFLICT')),
        'Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.',
      ),
      ('no network', TransportFailure(DioExceptionType.connectionError), null),
    ]) {
      test('resend finds the code switched off, and the registration without it is refused ($what): '
          'back to the form with the reason, never stuck busy', () async {
        final a = await onCodeScreen();
        a.now = a.now.add(const Duration(seconds: 60));
        a.h.backend.script(P.registerCode, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
        a.h.backend.script(P.register, [reply]);
        await a.register.resend();
        final s = a.registerState;
        expect(s.code!.busy, isFalse);
        expect(s.backToForm, 1, reason: 'the code screen closes');
        expect(s.error, words ?? isNotNull);
        expect(a.body(P.register).containsKey('emailCode'), isFalse);
        expect(a.c.read(featureSwitchesProvider).emailVerification, isFalse);
        a.register.changeEmail(); // the screen's pop
        a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
        expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.sent);
        expect(a.h.session.state, isA<Authenticated>());
      });
    }

    test('a second tap while the first submit runs sends nothing', () async {
      final a = _Auth();
      await a.start();
      a.emailCode(on: true);
      final answer = Completer<FakeReply>();
      a.h.backend.handlers[P.registerCode] = (_) => answer.future;
      final first = a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      await pumpEventQueue();
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      answer.complete(JsonReply(200, emailCodeJson('n@test.local')));
      expect(await first, RegisterSubmit.codeSent);
      expect(a.h.backend.calls(P.registerCode), 1);
    });

    test('two quick taps with the same address while its code counts down open the code screen once', () async {
      final a = await onCodeScreen();
      a.register.changeEmail();
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.codeSent);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.h.backend.calls(P.registerCode), 1);
    });

    test('while the switches are read again the form is busy and a second tap sends nothing', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [missingCode()]);
      final policy = Completer<FakeReply>();
      a.h.backend.handlers['/api/v1/app/version'] = (_) => policy.future;
      a.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('n@test.local'))]);
      final first = a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult);
      for (var i = 0; i < 5; i++) {
        await pumpEventQueue();
      }
      expect(a.registerState.requestingCode, isTrue, reason: 'the button shows busy');
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      policy.complete(JsonReply(200, versionWith(emailCode: true)));
      expect(await first, RegisterSubmit.codeSent);
      expect(a.h.backend.calls(P.register), 1);
    });

    for (final (what, policyReply) in [
      ('the switches cannot be read', JsonReply(500, errorBody('INTERNAL'))),
      ('the switches still say off', JsonReply(200, versionWith(emailCode: false))),
    ]) {
      test('the server wants a code but $what: the form says something went wrong, no code field asked for', () async {
        final a = _Auth();
        await a.start();
        a.h.backend.script(P.register, [missingCode()]);
        a.h.backend.script('/api/v1/app/version', [policyReply]);
        expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
        expect(a.registerState.error, 'Nimadir xato ketdi. Qayta urinib ko‘ring.');
        expect(a.registerState.requestingCode, isFalse);
        expect(a.registerState.code, isNull);
        expect(a.h.backend.calls(P.registerCode), 0);
      });
    }

    test('the server wants a code, the switches say on, but asking for it says off: an error, not "sent"', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.register, [missingCode()]);
      a.h.backend.script('/api/v1/app/version', [JsonReply(200, versionWith(emailCode: true))]);
      a.h.backend.script(P.registerCode, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.notSent);
      expect(a.registerState.error, 'Nimadir xato ketdi. Qayta urinib ko‘ring.');
      expect(a.registerState.requestingCode, isFalse);
      expect(a.h.backend.calls(P.register), 1, reason: 'no loop of registrations');
    });

    test('an ended code is never reopened: back to the form and on again asks for a new one', () async {
      final a = await onCodeScreen();
      a.h.backend.script(P.register, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
      await a.register.verify('123456');
      expect(a.registerState.code!.ended, isTrue);
      a.register.changeEmail();
      expect(await a.register.submit(email: 'n@test.local', password: ok, birthDate: _adult), RegisterSubmit.codeSent);
      expect(a.h.backend.calls(P.registerCode), 2);
      expect(a.registerState.code!.ended, isFalse);
    });

    test('"Tasdiqlash" for an address taken meanwhile (CONFLICT): said on the code step', () async {
      final a = await onCodeScreen();
      a.h.backend.script(P.register, [JsonReply(409, errorBody('CONFLICT'))]);
      await a.register.verify('123456');
      final step = a.registerState.code!;
      expect(step.busy, isFalse);
      expect(step.error, 'Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.');
      expect(a.h.session.state, isNot(isA<Authenticated>()));
    });

    test('"Tasdiqlash" while the server is busy (SESSION_BUSY): said on the code step, tried again', () async {
      final a = await onCodeScreen();
      a.h.backend.script(P.register, [JsonReply(503, errorBody('SESSION_BUSY')), JsonReply(201, pairJson(1))]);
      await a.register.verify('123456');
      expect(a.registerState.code!.error, 'Server band. Bir necha soniyadan so‘ng qayta urinib ko‘ring.');
      expect(a.registerState.code!.busy, isFalse);
      await a.register.verify('123456');
      expect(a.h.session.state, isA<Authenticated>());
    });
  });

  group('ForgotPasswordController (the reset by code, B9)', () {
    const newPassword = 'new-password-9';

    Future<_Auth> codeSent({SessionTokens? stored}) async {
      final a = _Auth(stored: stored);
      await a.start();
      a.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
      expect(await a.reset.requestCode(' ali@test.local '), isTrue);
      return a;
    }

    test('asks for a code for the trimmed address; the code step opens with its countdown', () async {
      final a = await codeSent();
      expect(a.body(P.passwordCode), {'email': 'ali@test.local'});
      final s = a.resetState;
      expect(s.busy, isFalse);
      expect(s.error, isNull);
      expect(s.code!.email, 'ali@test.local');
      expect(s.code!.resendWait(a.now), const Duration(seconds: 60));
    });

    test('a second tap while asking sends nothing more', () async {
      final a = _Auth();
      await a.start();
      final answer = Completer<FakeReply>();
      a.h.backend.handlers[P.passwordCode] = (_) => answer.future;
      final first = a.reset.requestCode('ali@test.local');
      await pumpEventQueue();
      expect(a.resetState.busy, isTrue);
      expect(await a.reset.requestCode('ali@test.local'), isFalse);
      answer.complete(JsonReply(200, emailCodeJson('ali@test.local')));
      expect(await first, isTrue);
      expect(a.h.backend.calls(P.passwordCode), 1);
    });

    test('mail switched off on the server: its message, the address screen stays', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.passwordCode, [JsonReply(503, errorBody('PASSWORD_RESET_UNAVAILABLE'))]);
      expect(await a.reset.requestCode('ali@test.local'), isFalse);
      expect(a.resetState.error, 'Parolni tiklash hozircha ishlamayapti. Keyinroq qayta urinib ko‘ring.');
      expect(a.resetState.code, isNull);
    });

    test('codes asked too often: how long to wait, from Retry-After', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.passwordCode, [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '30'}),
      ]);
      expect(await a.reset.requestCode('ali@test.local'), isFalse);
      expect(a.resetState.error, 'Juda ko‘p urinish. 30 soniyadan so‘ng qayta urinib ko‘ring.');
    });

    test('a failure that is not from the server still ends in an error, never stuck busy', () async {
      final a = _Auth(extra: [emailCodeRepositoryProvider.overrideWithValue(_BrokenCodeRepository())]);
      await a.start();
      expect(await a.reset.requestCode('ali@test.local'), isFalse);
      expect(a.resetState.busy, isFalse);
      expect(a.resetState.error, isNotNull);
    });

    test('the right code sets the new password; the sign-in then says the password changed', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(200, {'ok': true}),
      ]);
      await a.reset.reset(code: '619204', password: newPassword);
      expect(a.body(P.passwordResetCode), {'email': 'ali@test.local', 'code': '619204', 'password': newPassword});
      expect(a.h.backend.to(P.passwordResetCode).single.header('Authorization'), isNull);
      expect(a.resetState.done, isTrue);
      expect(a.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
    });

    test('signed in, the account\'s own reset ends this session too (the server signed it out)', () async {
      final a = _Auth(stored: livePair(1));
      await a.start();
      expect(a.h.session.state, isA<Authenticated>());
      a.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('a@test.local'))]);
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(200, {'ok': true}),
      ]);
      await a.reset.requestCode('a@test.local');
      await a.reset.reset(code: '619204', password: newPassword);
      expect(a.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
      expect(a.h.kv.stored, isNull, reason: 'the tokens deleted');
      expect(a.h.backend.calls(P.logout), 0, reason: 'the server already ended the session');
    });

    test('a wrong code: the server\'s words with the tries left, the boxes marked', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(
          400,
          errorBody('EMAIL_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 2 marta urinib ko‘rishingiz mumkin.'),
        ),
      ]);
      await a.reset.reset(code: '000000', password: newPassword);
      final step = a.resetState.code!;
      expect(step.codeRejected, isTrue);
      expect(step.error, 'Kod noto‘g‘ri. Yana 2 marta urinib ko‘rishingiz mumkin.');
      expect(a.resetState.done, isFalse);
      expect(a.h.session.state, const Unauthenticated());
    });

    test('an expired code: the boxes emptied, ask for a new one', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
      final resets = a.resetState.code!.codeResets;
      await a.reset.reset(code: '123456', password: newPassword);
      expect(a.resetState.code!.codeResets, resets + 1);
      // The server says the same for an address without an account.
      expect(a.resetState.code!.error, 'Kod eskirgan yoki ishlatilgan. Email manzilini tekshirib, yangi kod so‘rang.');
      expect(a.resetState.code!.ended, isTrue);
    });

    test('an ended code is never reopened: back and on again asks for a new one', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(400, errorBody('EMAIL_CODE_EXPIRED', error: 'Kod 5 marta noto‘g‘ri kiritildi. Yangi kod so‘rang.')),
      ]);
      await a.reset.reset(code: '123456', password: newPassword);
      a.reset.leaveCode();
      a.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
      expect(await a.reset.requestCode('ali@test.local'), isTrue);
      expect(a.h.backend.calls(P.passwordCode), 2, reason: 'within the countdown, but the old code is dead');
      expect(a.resetState.code!.ended, isFalse);
      expect(a.resetState.code!.error, isNull);
    });

    test('two quick taps with the same address open the code screen once', () async {
      final a = await codeSent();
      a.reset.leaveCode();
      expect(await a.reset.requestCode('ali@test.local'), isTrue);
      expect(await a.reset.requestCode('ali@test.local'), isFalse, reason: 'the screen is open already');
      // Without leaving, not even after a fresh request would be allowed.
      a.now = a.now.add(const Duration(minutes: 2));
      expect(await a.reset.requestCode('ali@test.local'), isFalse);
      expect(a.h.backend.calls(P.passwordCode), 1);
    });

    test('from the profile, the own account\'s reset ends this session whatever address the tokens hold', () async {
      final a = _Auth(stored: livePair(1)); // the tokens say a@test.local
      await a.start();
      a.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('renamed@test.local'))]);
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(200, {'ok': true}),
      ]);
      await a.reset.requestCode('renamed@test.local', ownAccount: true);
      await a.reset.reset(code: '619204', password: newPassword);
      expect(a.resetState.done, isTrue);
      expect(a.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
    });

    test('another account\'s reset leaves this session alone', () async {
      final a = _Auth(stored: livePair(1)); // signed in as a@test.local
      await a.start();
      a.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('other@test.local'))]);
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(200, {'ok': true}),
      ]);
      await a.reset.requestCode('other@test.local');
      await a.reset.reset(code: '619204', password: newPassword);
      expect(a.resetState.done, isTrue);
      expect(a.h.session.state, isA<Authenticated>());
      expect(a.h.kv.stored, isNotNull);
    });

    test('the new password refused by the server: under its field until it is typed again', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [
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
      await a.reset.reset(code: '123456', password: newPassword);
      expect(a.resetState.passwordError, 'Parol juda uzun.');
      expect(a.resetState.code!.error, isNull);
      a.reset.passwordEdited();
      expect(a.resetState.passwordError, isNull);
    });

    test('too many wrong codes, no network: said on the code step, never stuck busy', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordResetCode, [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '600'}),
        TransportFailure(DioExceptionType.connectionError),
      ]);
      await a.reset.reset(code: '123456', password: newPassword);
      expect(a.resetState.code!.error, 'Juda ko‘p urinish. 10 daqiqadan so‘ng qayta urinib ko‘ring.');
      await a.reset.reset(code: '123456', password: newPassword);
      expect(a.resetState.code!.error, isNotNull);
      expect(a.resetState.code!.busy, isFalse);
    });

    test('resend: only after the countdown; a limit says how long and restarts it', () async {
      final a = await codeSent();
      a.h.backend.script(P.passwordCode, [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '90'}),
      ]);
      await a.reset.resend();
      expect(a.h.backend.calls(P.passwordCode), 1, reason: 'still counting down');
      a.now = a.now.add(const Duration(seconds: 61));
      await a.reset.resend();
      expect(a.h.backend.calls(P.passwordCode), 2);
      expect(a.resetState.code!.error, 'Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.');
      expect(a.resetState.code!.resendWait(a.now), const Duration(seconds: 90));
    });

    test('back to the address and on again while the countdown runs: no new code', () async {
      final a = await codeSent();
      a.reset.leaveCode();
      expect(await a.reset.requestCode('Ali@test.local'), isTrue);
      expect(a.h.backend.calls(P.passwordCode), 1);
    });
  });
}
