// Real-backend integration: signing in through the Lookly Telegram bot (TG2)
// against a running Lookly backend (apps/api) with its worker and a stand-in
// for Telegram, which calls no one. Skipped unless ATLAS_IT_TELEGRAM_URL is
// set beside what backend_session_test.dart needs (and says how to run).
//
//   TELEGRAM_PORT=3140 node apps/web/e2e/telegram-fake.mjs
//   lookly serve and lookly worker also with
//     LOOKLY_TELEGRAM_API_URL=http://127.0.0.1:3140 PUBLIC_BASE_URL=<ATLAS_IT_BASE_URL> \
//     LOOKLY_SMS_PROVIDER=fake LOOKLY_SMS_OUTBOX_DIR=<dir>
//   GO_BINARY=<lookly> DATABASE_URL=… BASE_URL=<ATLAS_IT_BASE_URL> node apps/web/e2e/telegram-connect.mjs
//   ATLAS_IT_TELEGRAM_URL=http://127.0.0.1:3140 ATLAS_IT_SMS_OUTBOX=<dir> … \
//   flutter test test/integration/backend_telegram_sign_in_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:atlas_mobile/core/app_policy/app_policy_repository.dart';

import 'package:atlas_mobile/core/legal/legal_repository.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/profile/profile_repository.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/auth/data/telegram_attempt.dart';
import 'package:atlas_mobile/features/auth/data/telegram_sign_in_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_session_test.dart';

final _telegram = Platform.environment['ATLAS_IT_TELEGRAM_URL'];
final _smsOutbox = Platform.environment['ATLAS_IT_SMS_OUTBOX'];

final _skip = backendSkip ?? (_telegram == null ? 'set ATLAS_IT_TELEGRAM_URL to run' : null);
final _smsSkip = databaseSkip ?? (_smsOutbox == null ? 'set ATLAS_IT_SMS_OUTBOX to run' : null);

Matcher _refused(ApiErrorCode why) => throwsA(isA<ApiHttpFailure>().having((f) => f.code, 'code', why));

Future<Map<String, Object?>> _json(String url, {Object? body, Map<String, String> headers = const {}}) async {
  final client = HttpClient();
  try {
    final req = await client.openUrl(body == null ? 'GET' : 'POST', Uri.parse(url));
    headers.forEach(req.headers.set);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    final text = await res.transform(utf8.decoder).join();
    expect(res.statusCode, 200, reason: text);
    return jsonDecode(text) as Map<String, Object?>;
  } finally {
    client.close();
  }
}

var _updates = DateTime.now().microsecondsSinceEpoch;

/// Someone with Telegram: what they send the bot goes to the backend's
/// webhook as Telegram sends it, and what the bot tells them is read from the
/// stand-in.
class _Person {
  _Person() : id = _updates++;
  final int id;
  var _read = 0;

  Future<void> says(Map<String, Object?> message) async {
    final hook = (await _json('$_telegram/state'))['webhook']! as Map<String, Object?>;
    final n = _updates++;
    await _json(
      hook['url']! as String,
      headers: {'X-Telegram-Bot-Api-Secret-Token': hook['secret_token']! as String},
      body: {
        'update_id': n,
        'message': {
          'message_id': n % 1000000,
          'date': DateTime.now().millisecondsSinceEpoch ~/ 1000,
          'chat': {'id': id, 'type': 'private'},
          'from': {'id': id, 'is_bot': false, 'first_name': 'Sinov', 'language_code': 'uz'},
          ...message,
        },
      },
    );
  }

  /// The bot's next message to them (the backend's worker sends it).
  Future<String> told() async {
    for (var i = 0; i < 300; i++) {
      final sent = [
        for (final m in (await _json('$_telegram/state'))['sent']! as List)
          if (m case {'chat_id': final Object to, 'text': final String text} when to == id) text,
      ];
      if (sent.length > _read) return sent[_read++];
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('the bot said nothing');
  }

  Future<String> code() async => RegExp(r'\b\d{6}\b').firstMatch(await told())![0]!;

  /// Opens the app's link and, unless their Telegram is linked already,
  /// shares [phone]; gives the code the bot sends.
  Future<String> codeFor(TelegramAttempt attempt, {String? phone}) async {
    await says({'text': '/start ${attempt.url.queryParameters['start']}'});
    if (phone == null) return code();
    await told(); // "Raqamni ulashish"
    await says({
      'contact': {'phone_number': phone.substring(1), 'first_name': 'Sinov', 'user_id': id},
    });
    return code();
  }
}

String _freshPhone() => '+99890${(_updates++ % 10000000).toString().padLeft(7, '0')}';
String _not(String code) => code == '000000' ? '111111' : '000000';

/// The newest code sent by SMS to [phone].
Future<String> _smsCode(String phone) async {
  final files = [
    for (final f in Directory(_smsOutbox!).listSync().whereType<File>())
      if (f.path.endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files.reversed) {
    final sms = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
    if ('${sms['phone']}'.endsWith(phone.substring(1))) return RegExp(r'\b\d{6}\b').firstMatch('${sms['text']}')![0]!;
  }
  throw StateError('no SMS');
}

/// Turns "SMS orqali kirish" and waits until the backend, which reads its
/// switches every 15 seconds, says so.
Future<void> _smsSignIn(Device d, {required bool on}) async {
  await inTestDatabase(
    'INSERT INTO "AppSetting" (key, value) VALUES (\'features.smsSignIn\', \'$on\') '
    'ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value',
  );
  for (var i = 0; i < 40; i++) {
    if ((await AppPolicyRepository(d.client).get()).features.smsSignIn == on) return;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  throw StateError('SMS sign-in did not turn ${on ? 'on' : 'off'}');
}

Future<(Device, TelegramAttempt)> _started() async {
  final d = Device();
  await d.session.restore();
  final attempt = await TelegramSignInRepository(d.client).start(language: 'uz', now: DateTime.now);
  return (d, attempt);
}

/// An account with a number, [proven] by SMS or not, made by e-mail.
Future<(String id, String phone)> _accountWithNumber({bool proven = true}) async {
  final d = await registered();
  final phone = _freshPhone();
  final id = d.stored!.user.id;
  await inTestDatabase('UPDATE "User" SET "phone" = \'$phone\', "phoneProven" = $proven WHERE "id" = \'$id\'');
  return (id, phone);
}

void main() {
  group('real backend: signing in through Telegram', skip: _skip, () {
    test('a new number: the bot\'s code makes the account; the same Telegram then signs in to it', () async {
      final person = _Person();
      final phone = _freshPhone();
      final (d, attempt) = await _started();
      expect(attempt.deadline.difference(DateTime.now()).inMinutes, inInclusiveRange(9, 15));
      final code = await person.codeFor(attempt, phone: phone);
      Future<void> enter(Device d, TelegramAttempt a, String code) =>
          d.session.signInWithTelegram(attemptId: a.id, secret: a.secret, code: code);
      await expectLater(enter(d, attempt, _not(code)), _refused(ApiErrorCode.phoneCodeInvalid));
      expect(d.stored, isNull);
      await enter(d, attempt, code);
      expect(d.session.state, isA<Authenticated>());
      final legal = LegalRepository(d.client);
      expect((await legal.standing()).consentRequired, isTrue);
      await legal.accept(version: (await legal.get()).version, birthDate: DateTime(1998, 3, 15));
      expect((await ProfileRepository(d.client).get()).phone, phone);

      final (other, again) = await _started();
      final second = await person.codeFor(again); // linked: no number asked for
      await enter(other, again, second);
      expect(other.stored!.user.id, d.stored!.user.id);

      // An attempt is used once.
      await expectLater(enter(Device(), again, second), _refused(ApiErrorCode.telegramSignInExpired));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test(
      'a number with an account: one SMS code signs in to it',
      () async {
        final (id, phone) = await _accountWithNumber();
        final (d, attempt) = await _started();
        await _smsSignIn(d, on: true);
        final code = await _Person().codeFor(attempt, phone: phone);
        // Asked again after a lost answer, whatever is typed: the same, more
        // often than a code has tries.
        for (final typed in [code, code, for (var i = 0; i < 6; i++) _not(code)]) {
          await expectLater(
            d.session.signInWithTelegram(attemptId: attempt.id, secret: attempt.secret, code: typed),
            _refused(ApiErrorCode.telegramProofRequired),
          );
        }
        final sent = await TelegramSignInRepository(d.client).requestSmsCode(attempt);
        expect(sent.contact, phone);
        expect(sent.resendAfter, const Duration(seconds: 60));
        final sms = await _smsCode(phone);
        Future<void> prove(String code) =>
            d.session.signInWithTelegramSms(attemptId: attempt.id, secret: attempt.secret, code: code);
        await expectLater(prove(_not(sms)), _refused(ApiErrorCode.phoneCodeInvalid));
        await prove(sms);
        expect(d.stored!.user.id, id);
        expect((await LegalRepository(d.client).standing()).consentRequired, isFalse);
      },
      skip: _smsSkip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'a number nobody proved by SMS before: its account asks for the consent step again',
      () async {
        final (id, phone) = await _accountWithNumber(proven: false);
        final (d, attempt) = await _started();
        await _smsSignIn(d, on: true);
        final code = await _Person().codeFor(attempt, phone: phone);
        await expectLater(
          d.session.signInWithTelegram(attemptId: attempt.id, secret: attempt.secret, code: code),
          _refused(ApiErrorCode.telegramProofRequired),
        );
        await TelegramSignInRepository(d.client).requestSmsCode(attempt);
        await d.session.signInWithTelegramSms(
          attemptId: attempt.id,
          secret: attempt.secret,
          code: await _smsCode(phone),
        );
        expect(d.stored!.user.id, id);
        expect((await LegalRepository(d.client).standing()).consentRequired, isTrue);
      },
      skip: _smsSkip,
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test(
      'a number with an account while SMS is off: TELEGRAM_NOT_LINKED, no proof offered',
      () async {
        final (_, phone) = await _accountWithNumber();
        final (d, attempt) = await _started();
        await _smsSignIn(d, on: false);
        final code = await _Person().codeFor(attempt, phone: phone);
        await expectLater(
          d.session.signInWithTelegram(attemptId: attempt.id, secret: attempt.secret, code: code),
          _refused(ApiErrorCode.telegramNotLinked),
        );
        expect(d.stored, isNull);
      },
      skip: _smsSkip,
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });
}
