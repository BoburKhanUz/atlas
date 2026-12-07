import 'dart:convert';

import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/auth/data/password_reset_repository.dart';
import 'package:atlas_mobile/features/auth/presentation/register_controller.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// A password reset repository whose request fails with something that is
/// not an API failure (a bug in the app, not a refusal of the server).
class _BrokenResetRepository implements PasswordResetRepository {
  @override
  Future<void> requestLink(String email) async => throw StateError('broken');
}

/// The app's providers on a fake backend, signed out.
class _Auth {
  _Auth({List<Override> extra = const []}) {
    c = ProviderContainer(overrides: [...appOverrides(h), ...extra]);
    addTearDown(c.dispose);
    // The controllers are auto-disposed: keep them alive as a screen would.
    c.listen(loginControllerProvider, (_, _) {});
    c.listen(registerControllerProvider, (_, _) {});
    c.listen(forgotPasswordControllerProvider, (_, _) {});
  }

  final h = SessionHarness();
  late final ProviderContainer c;

  Future<void> start() => h.session.restore();
}

const _legalChanged = 'Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang.';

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
  });

  group('RegisterController', () {
    test('under 13: nothing is loaded or sent', () async {
      final a = _Auth(extra: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4))]);
      await a.start();
      final legalLoads = a.h.backend.calls(P.legal);
      final outcome = await a.c
          .read(registerControllerProvider.notifier)
          .submit(name: '', email: 'n@test.local', password: 'long-enough-pw1', birthDate: DateTime(2013, 12, 4));
      expect(outcome, RegisterSubmit.tooYoung);
      expect(a.h.backend.calls(P.register), 0);
      expect(a.h.backend.calls(P.legal), legalLoads);
    });

    test('13 today: registers with the loaded version, the trimmed name and the date', () async {
      final a = _Auth(extra: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4))]);
      await a.start();
      a.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
      final outcome = await a.c
          .read(registerControllerProvider.notifier)
          .submit(name: ' Ali ', email: ' n@test.local', password: 'long-enough-pw1', birthDate: DateTime(2013, 12, 3));
      expect(outcome, RegisterSubmit.sent);
      final body = jsonDecode(a.h.backend.to(P.register).single.bodyText) as Map<String, Object?>;
      expect(body['email'], 'n@test.local');
      expect(body['name'], 'Ali');
      expect(body['birthDate'], '2013-12-03');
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
      final legalLoads = a.h.backend.calls(P.legal);
      await a.c
          .read(registerControllerProvider.notifier)
          .submit(name: '', email: 'n@test.local', password: 'long-enough-pw1');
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
          .submit(name: '', email: 'n@test.local', password: 'long-enough-pw1');
      final s = a.c.read(registerControllerProvider);
      expect(s.error, 'Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.');
      expect(s.consentResets, 0);
    });
  });

  group('ForgotPasswordController', () {
    test('sends the trimmed e-mail, then says it was sent', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.forgotPassword, [
        JsonReply(200, {'ok': true}),
      ]);
      await a.c.read(forgotPasswordControllerProvider.notifier).submit(' ali@test.local ');
      expect(jsonDecode(a.h.backend.to(P.forgotPassword).single.bodyText), {'email': 'ali@test.local'});
      final s = a.c.read(forgotPasswordControllerProvider);
      expect(s.sent, isTrue);
      expect(s.busy, isFalse);
      expect(s.error, isNull);
    });

    test('a server refusal: its message, not sent, not busy', () async {
      final a = _Auth();
      await a.start();
      a.h.backend.script(P.forgotPassword, [
        JsonReply(429, errorBody('RATE_LIMITED', error: 'Juda ko‘p urinish. Keyinroq qayta urinib ko‘ring.')),
      ]);
      await a.c.read(forgotPasswordControllerProvider.notifier).submit('ali@test.local');
      final s = a.c.read(forgotPasswordControllerProvider);
      expect(s.sent, isFalse);
      expect(s.busy, isFalse);
      expect(s.error, isNotNull);
    });

    test('a failure that is not from the server still ends in an error, never stuck busy', () async {
      final a = _Auth(extra: [passwordResetRepositoryProvider.overrideWithValue(_BrokenResetRepository())]);
      await a.start();
      await a.c.read(forgotPasswordControllerProvider.notifier).submit('ali@test.local');
      final s = a.c.read(forgotPasswordControllerProvider);
      expect(s.busy, isFalse);
      expect(s.sent, isFalse);
      expect(s.error, isNotNull);
    });
  });
}
