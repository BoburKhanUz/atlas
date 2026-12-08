import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/phone/phone_code_flow.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ApiHttpFailure _http(ApiErrorCode code, {int status = 400, String? message, Duration? retryAfter}) =>
    ApiHttpFailure(statusCode: status, code: code, serverMessage: message, retryAfter: retryAfter);

/// A flow whose server calls are scripted by the test.
class _ScriptedFlow extends PhoneCodeFlow {
  static Future<PhoneCodeSent> Function(String phone) send = (p) async =>
      PhoneCodeSent(phone: p, resendAfter: const Duration(seconds: 60));
  static Future<bool> Function(String phone, String code) check = (_, _) async => true;
  static final sent = <String>[];
  static final checked = <String>[];

  @override
  Future<PhoneCodeSent> sendCode(String phone) {
    sent.add(phone);
    return send(phone);
  }

  @override
  Future<bool> checkCode(String phone, String code) {
    checked.add('$phone:$code');
    return check(phone, code);
  }
}

final _flow = NotifierProvider<_ScriptedFlow, PhoneCodeState>(_ScriptedFlow.new);

void main() {
  late DateTime now;
  late ProviderContainer c;
  PhoneCodeState state() => c.read(_flow);
  _ScriptedFlow flow() => c.read(_flow.notifier);

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 10);
    _ScriptedFlow.send = (p) async => PhoneCodeSent(phone: p, resendAfter: const Duration(seconds: 60));
    _ScriptedFlow.check = (_, _) async => true;
    _ScriptedFlow.sent.clear();
    _ScriptedFlow.checked.clear();
    c = ProviderContainer(
      overrides: [
        phoneCodeClockProvider.overrideWithValue(() => now),
        featureSwitchesClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    c.listen(_flow, (_, _) {});
  });

  group('asking for a code', () {
    test('a typed number is sent as +998 and nine digits; the code step starts with the countdown', () async {
      expect(await flow().request('90 123 45 67'), CodeRequestOutcome.sent);
      expect(_ScriptedFlow.sent, ['+998901234567']);
      expect(state().step, PhoneCodeStep.enterCode);
      expect(state().phone, '+998901234567');
      expect(state().error, isNull);
      expect(flow().resendWait(), const Duration(seconds: 60));
      now = now.add(const Duration(seconds: 45));
      expect(flow().resendWait(), const Duration(seconds: 15));
      now = now.add(const Duration(seconds: 20));
      expect(flow().resendWait(), Duration.zero);
    });

    test('an incomplete number sends nothing', () async {
      expect(await flow().request('90 123 45'), CodeRequestOutcome.refused);
      expect(_ScriptedFlow.sent, isEmpty);
      expect(state().error, PhoneCodeFlow.incompletePhone);
      expect(state().step, PhoneCodeStep.enterPhone);
    });

    test('busy while the request runs; a second tap sends nothing', () async {
      final answer = Completer<PhoneCodeSent>();
      _ScriptedFlow.send = (_) => answer.future;
      final first = flow().request('901234567');
      expect(state().busy, isTrue);
      expect(await flow().request('901234567'), CodeRequestOutcome.refused);
      answer.complete(const PhoneCodeSent(phone: '+998901234567', resendAfter: Duration(seconds: 60)));
      expect(await first, CodeRequestOutcome.sent);
      expect(_ScriptedFlow.sent, hasLength(1));
      expect(state().busy, isFalse);
    });

    test('SMS_UNAVAILABLE: the code step opens all the same (a late SMS still works), a new code in 60 s', () async {
      _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
      expect(await flow().request('901234567'), CodeRequestOutcome.mayArrive);
      expect(state().step, PhoneCodeStep.enterCode);
      expect(state().phone, '+998901234567');
      expect(state().note, PhoneCodeFlow.smsMayArrive);
      expect(state().error, isNull);
      expect(state().sendUncertain, isTrue);
      expect(flow().resendWait(), const Duration(seconds: 60));
    });

    test('after SMS_UNAVAILABLE a code sent on resend clears the note and the uncertainty', () async {
      _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
      await flow().request('901234567');
      now = now.add(const Duration(seconds: 60));
      _ScriptedFlow.send = (p) async => PhoneCodeSent(phone: p, resendAfter: const Duration(seconds: 60));
      await flow().resend();
      expect(state().sendUncertain, isFalse);
      expect(state().note, isNull);
      expect(state().error, isNull);
    });

    test('the same number again within the countdown reopens the code step without a new SMS', () async {
      await flow().request('901234567');
      now = now.add(const Duration(seconds: 20));
      expect(await flow().request('90 123 45 67'), CodeRequestOutcome.sent);
      expect(_ScriptedFlow.sent, ['+998901234567']);
      expect(state().step, PhoneCodeStep.enterCode);
      expect(flow().resendWait(), const Duration(seconds: 40));
    });

    test('the same number again after SMS_UNAVAILABLE keeps the late-SMS note', () async {
      _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
      await flow().request('901234567');
      flow().changeNumber();
      expect(await flow().request('901234567'), CodeRequestOutcome.sent);
      expect(_ScriptedFlow.sent, hasLength(1));
      expect(state().note, PhoneCodeFlow.smsMayArrive);
      expect(state().sendUncertain, isTrue);
    });

    test('the same number after the countdown asks for a new SMS', () async {
      await flow().request('901234567');
      now = now.add(const Duration(seconds: 60));
      expect(await flow().request('901234567'), CodeRequestOutcome.sent);
      expect(_ScriptedFlow.sent, ['+998901234567', '+998901234567']);
    });

    test('RATE_LIMITED with Retry-After: told how long to wait, and the countdown runs that long', () async {
      _ScriptedFlow.send = (_) async =>
          throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(seconds: 42));
      expect(await flow().request('901234567'), CodeRequestOutcome.refused);
      expect(state().error, 'Juda ko‘p urinish. 42 soniyadan so‘ng qayta urinib ko‘ring.');
      expect(flow().resendWait(), const Duration(seconds: 42));
      expect(state().step, PhoneCodeStep.enterPhone);
    });

    test('FEATURE_DISABLED: SMS sign-in is switched off at once', () async {
      c.read(featureSwitchesProvider.notifier).apply(const AppFeatures(smsSignIn: true));
      _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.featureDisabled, status: 503);
      expect(await flow().request('901234567'), CodeRequestOutcome.refused);
      expect(state().switchedOff, isTrue);
      expect(state().error, PhoneCodeFlow.switchedOffMessage);
      expect(c.read(featureSwitchesProvider).smsSignIn, isFalse);
    });

    test('no network and unexpected errors become a message, never an endless spinner', () async {
      _ScriptedFlow.send = (_) async => throw const NoNetworkFailure();
      expect(await flow().request('901234567'), CodeRequestOutcome.refused);
      expect(state().error, contains('Internet aloqasi yo‘q'));
      expect(state().busy, isFalse);
      _ScriptedFlow.send = (_) async => throw StateError('boom');
      expect(await flow().request('901234567'), CodeRequestOutcome.refused);
      expect(state().error, isNotNull);
      expect(state().busy, isFalse);
    });

    test('a different number starts afresh: the earlier countdown does not apply', () async {
      await flow().request('901234567');
      expect(flow().resendWait(), const Duration(seconds: 60));
      _ScriptedFlow.send = (p) async => PhoneCodeSent(phone: p, resendAfter: Duration.zero);
      await flow().request('911234567');
      expect(state().phone, '+998911234567');
      expect(flow().resendWait(), Duration.zero);
    });
  });

  group('resending', () {
    test('not before the countdown ends; then a new code, the boxes emptied and the countdown restarted', () async {
      await flow().request('901234567');
      final resets = state().codeResets;
      await flow().resend();
      expect(_ScriptedFlow.sent, hasLength(1));
      now = now.add(const Duration(seconds: 60));
      await flow().resend();
      expect(_ScriptedFlow.sent, ['+998901234567', '+998901234567']);
      expect(state().codeResets, resets + 1);
      expect(flow().resendWait(), const Duration(seconds: 60));
    });

    test('a daily cap on resend: the wait is told in hours', () async {
      await flow().request('901234567');
      now = now.add(const Duration(seconds: 61));
      _ScriptedFlow.send = (_) async =>
          throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(hours: 13, minutes: 5));
      await flow().resend();
      expect(state().error, 'Juda ko‘p urinish. 14 soatdan so‘ng qayta urinib ko‘ring.');
      expect(state().step, PhoneCodeStep.enterCode);
      expect(flow().resendWait(), const Duration(hours: 13, minutes: 5));
    });
  });

  group('checking the code', () {
    setUp(() async => flow().request('901234567'));

    test('six digits are checked for the number; accepted is done', () async {
      await flow().verify('123456');
      expect(_ScriptedFlow.checked, ['+998901234567:123456']);
      expect(state().step, PhoneCodeStep.done);
      expect(state().error, isNull);
    });

    test('fewer than six digits are not sent', () async {
      await flow().verify('12345');
      expect(_ScriptedFlow.checked, isEmpty);
      expect(state().error, PhoneCodeFlow.incompleteCode);
    });

    test('a wrong code: marked, with the server\'s message counting the tries; typing clears the mark', () async {
      _ScriptedFlow.check = (_, _) async => throw _http(
        ApiErrorCode.phoneCodeInvalid,
        message: 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.',
      );
      await flow().verify('000000');
      expect(state().codeRejected, isTrue);
      expect(state().error, 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.');
      expect(state().step, PhoneCodeStep.enterCode);
      flow().codeEdited();
      expect(state().codeRejected, isFalse);
      expect(state().error, isNull);
    });

    test('an expired or ended code: the boxes are emptied and a new code is asked for', () async {
      final resets = state().codeResets;
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.phoneCodeExpired);
      await flow().verify('123456');
      expect(state().codeResets, resets + 1);
      expect(state().error, 'Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.');
      expect(state().codeRejected, isFalse);
    });

    test('a blocked account is marked for the support contacts', () async {
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.accountBlocked, status: 403);
      await flow().verify('123456');
      expect(state().blocked, isTrue);
      expect(state().error, contains('bloklangan'));
      flow().codeEdited();
      expect(state().blocked, isTrue, reason: 'typing does not hide the support contacts');
      expect(state().error, contains('bloklangan'));
    });

    test('switched off while checking: typing keeps the message', () async {
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.featureDisabled, status: 503);
      await flow().verify('123456');
      expect(state().switchedOff, isTrue);
      flow().codeEdited();
      expect(state().switchedOff, isTrue);
      expect(state().error, PhoneCodeFlow.switchedOffMessage);
    });

    test('a check that returns not accepted stays on the code step', () async {
      _ScriptedFlow.check = (_, _) async => false;
      await flow().verify('123456');
      expect(state().step, PhoneCodeStep.enterCode);
      expect(state().busy, isFalse);
    });

    test('too many wrong codes from this address: told how long to wait; the resend countdown is its own', () async {
      _ScriptedFlow.check = (_, _) async =>
          throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(minutes: 20));
      now = now.add(const Duration(seconds: 15));
      await flow().verify('123456');
      expect(state().error, 'Juda ko‘p urinish. 20 daqiqadan so‘ng qayta urinib ko‘ring.');
      expect(flow().resendWait(), const Duration(seconds: 45));
    });

    test('"Raqamni o‘zgartirish" after a wrong code: the code\'s message stays behind', () async {
      _ScriptedFlow.check = (_, _) async => throw _http(
        ApiErrorCode.phoneCodeInvalid,
        message: 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.',
      );
      await flow().verify('000000');
      flow().changeNumber();
      expect(state().error, isNull);
      expect(state().codeRejected, isFalse);
      expect(state().phone, '+998901234567');
    });

    test('"Raqamni o‘zgartirish" keeps a blocked account\'s notice', () async {
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.accountBlocked, status: 403);
      await flow().verify('123456');
      flow().changeNumber();
      expect(state().blocked, isTrue);
      expect(state().error, contains('bloklangan'));
    });
  });

  test('waits are rounded up, never down', () {
    expect(PhoneCodeFlow.waitText(const Duration(milliseconds: 300)), '1 soniya');
    expect(PhoneCodeFlow.waitText(const Duration(seconds: 59, milliseconds: 1)), '1 daqiqa');
    expect(PhoneCodeFlow.waitText(const Duration(seconds: 61)), '2 daqiqa');
    expect(PhoneCodeFlow.waitText(const Duration(minutes: 60)), '1 soat');
    expect(PhoneCodeFlow.waitText(const Duration(minutes: 61)), '2 soat');
  });
}
