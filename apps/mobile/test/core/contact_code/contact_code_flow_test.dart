import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/contact_code/contact_code_flow.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ApiHttpFailure _http(ApiErrorCode code, {int status = 400, String? message, Duration? retryAfter}) =>
    ApiHttpFailure(statusCode: status, code: code, serverMessage: message, retryAfter: retryAfter);

/// A flow whose server calls are scripted by the test.
class _ScriptedFlow extends ContactCodeFlow {
  _ScriptedFlow(this.channel);

  @override
  final ContactChannel channel;

  @override
  String get switchedOffText => _switchedOff;

  static Future<ContactCodeSent> Function(String contact) send = (p) async =>
      ContactCodeSent(contact: p, resendAfter: const Duration(seconds: 60));
  static Future<bool> Function(String contact, String code) check = (_, _) async => true;
  static final sent = <String>[];
  static final checked = <String>[];

  /// Failures the feature deals with itself.
  static bool Function(ApiFailure failure) taken = (_) => false;

  @override
  Future<bool> takes(ApiFailure failure) async => taken(failure);

  Future<CodeRequestOutcome> askShared() => requestShared();

  @override
  Future<ContactCodeSent> sendCode(String contact) {
    sent.add(contact);
    return send(contact);
  }

  @override
  Future<bool> checkCode(String contact, String code) {
    checked.add('$contact:$code');
    return check(contact, code);
  }
}

final _flows = NotifierProvider.family<_ScriptedFlow, ContactCodeState, ContactChannel>(_ScriptedFlow.new);

const _switchedOff = 'Hozir ishlamayapti.';
const _smsLate = 'SMS yuborishda muammo bo‘ldi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.';
const _late = 'Javob kelmadi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.';

/// The same rules hold for a number and an address: every test below runs
/// for both.
typedef _Case = ({
  ContactChannel channel,
  String typed,
  String typedLoosely,
  String sent,
  String short,
  String incomplete,
  String other,
  String otherSent,
  String ended,
});

const _cases = <_Case>[
  (
    channel: ContactChannel.phone,
    typed: '901234567',
    typedLoosely: '90 123 45 67',
    sent: '+998901234567',
    short: '90 123 45',
    incomplete: 'Telefon raqamini to‘liq kiriting: 9 ta raqam.',
    other: '911234567',
    otherSent: '+998911234567',
    ended: 'Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.',
  ),
  (
    channel: ContactChannel.email,
    typed: 'ali@test.local',
    typedLoosely: ' Ali@Test.local ',
    sent: 'ali@test.local',
    short: 'ali@test',
    incomplete: 'Email noto‘g‘ri ko‘rinishda',
    other: 'vali@test.local',
    otherSent: 'vali@test.local',
    ended: 'Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.',
  ),
];

void main() {
  for (final x in _cases) {
    group(x.channel.name, () {
      late DateTime now;
      late ProviderContainer c;
      ContactCodeState state() => c.read(_flows(x.channel));
      _ScriptedFlow flow() => c.read(_flows(x.channel).notifier);

      setUp(() {
        now = DateTime.utc(2026, 12, 8, 10);
        _ScriptedFlow.send = (p) async => ContactCodeSent(contact: p, resendAfter: const Duration(seconds: 60));
        _ScriptedFlow.check = (_, _) async => true;
        _ScriptedFlow.taken = (_) => false;
        _ScriptedFlow.sent.clear();
        _ScriptedFlow.checked.clear();
        c = ProviderContainer(
          overrides: [
            contactCodeClockProvider.overrideWithValue(() => now),
            featureSwitchesClockProvider.overrideWithValue(() => now),
          ],
        );
        addTearDown(c.dispose);
        c.listen(_flows(x.channel), (_, _) {});
      });

      group('asking for a code', () {
        test('what is typed is sent in its one form; the code step starts with the countdown', () async {
          expect(await flow().request(x.typedLoosely), CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, [x.sent]);
          expect(state().step, ContactCodeStep.enterCode);
          expect(state().contact, x.sent);
          expect(state().error, isNull);
          expect(flow().resendWait(), const Duration(seconds: 60));
          now = now.add(const Duration(seconds: 45));
          expect(flow().resendWait(), const Duration(seconds: 15));
          now = now.add(const Duration(seconds: 20));
          expect(flow().resendWait(), Duration.zero);
        });

        test('an incomplete number or address sends nothing, and says what is missing', () async {
          expect(await flow().request(x.short), CodeRequestOutcome.refused);
          expect(_ScriptedFlow.sent, isEmpty);
          expect(state().error, x.incomplete);
          expect(state().step, ContactCodeStep.enterContact);
        });

        test('busy while the request runs; a second tap sends nothing', () async {
          final answer = Completer<ContactCodeSent>();
          _ScriptedFlow.send = (_) => answer.future;
          final first = flow().request(x.typed);
          expect(state().busy, isTrue);
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          answer.complete(ContactCodeSent(contact: x.sent, resendAfter: const Duration(seconds: 60)));
          expect(await first, CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, hasLength(1));
          expect(state().busy, isFalse);
        });

        test(
          'the same number or address again within the countdown reopens the code step without a new code',
          () async {
            await flow().request(x.typed);
            now = now.add(const Duration(seconds: 20));
            expect(await flow().request(x.typedLoosely), CodeRequestOutcome.sent);
            expect(_ScriptedFlow.sent, [x.sent]);
            expect(state().step, ContactCodeStep.enterCode);
            expect(flow().resendWait(), const Duration(seconds: 40));
          },
        );

        test('the same number or address after the countdown asks for a new code', () async {
          await flow().request(x.typed);
          now = now.add(const Duration(seconds: 60));
          expect(await flow().request(x.typed), CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, [x.sent, x.sent]);
        });

        test('RATE_LIMITED with Retry-After: told how long to wait, and the countdown runs that long', () async {
          _ScriptedFlow.send = (_) async =>
              throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(seconds: 42));
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().error, 'Juda ko‘p urinish. 42 soniyadan so‘ng qayta urinib ko‘ring.');
          expect(flow().resendWait(), const Duration(seconds: 42));
          expect(state().step, ContactCodeStep.enterContact);
        });

        test('FEATURE_DISABLED: this way to get a code is switched off at once, the other stays', () async {
          c.read(featureSwitchesProvider.notifier).apply(const AppFeatures(smsSignIn: true, emailSignIn: true));
          _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.featureDisabled, status: 503);
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().switchedOff, isTrue);
          expect(state().error, _switchedOff);
          final features = c.read(featureSwitchesProvider);
          for (final channel in ContactChannel.values) {
            expect(features.isOn(channel.feature), channel != x.channel);
          }
        });

        test('no network and unexpected errors become a message, never an endless spinner', () async {
          _ScriptedFlow.send = (_) async => throw const NoNetworkFailure();
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().error, contains('Internet aloqasi yo‘q'));
          expect(state().busy, isFalse);
          _ScriptedFlow.send = (_) async => throw StateError('boom');
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().error, isNotNull);
          expect(state().busy, isFalse);
        });

        test('a different number or address starts afresh: the earlier countdown does not apply', () async {
          await flow().request(x.typed);
          expect(flow().resendWait(), const Duration(seconds: 60));
          _ScriptedFlow.send = (p) async => ContactCodeSent(contact: p, resendAfter: Duration.zero);
          await flow().request(x.other);
          expect(state().contact, x.otherSent);
          expect(flow().resendWait(), Duration.zero);
        });

        test(
          'no answer in time: a code may have left, so the code step opens with a note; a new one in 60 s',
          () async {
            _ScriptedFlow.send = (_) async => throw const TimeoutFailure('receive', mayHaveArrived: true);
            expect(await flow().request(x.typed), CodeRequestOutcome.mayArrive);
            expect(state().step, ContactCodeStep.enterCode);
            expect(state().contact, x.sent);
            expect(state().note, _late);
            expect(state().sendUncertain, isTrue);
            expect(flow().resendWait(), const Duration(seconds: 60));
            now = now.add(const Duration(seconds: 60));
            _ScriptedFlow.send = (p) async => ContactCodeSent(contact: p, resendAfter: const Duration(seconds: 60));
            await flow().resend();
            expect(state().sendUncertain, isFalse);
            expect(state().note, isNull);
          },
        );

        for (final f in const [
          NoNetworkFailure(mayHaveArrived: true),
          ApiUnreachableFailure(mayHaveArrived: true),
          TimeoutFailure('send', mayHaveArrived: true),
          UnexpectedResponseFailure(statusCode: 502, reason: 'html', mayHaveArrived: true),
        ]) {
          test('lost after it went out (${f.describe()}): the code step opens, a code may still arrive', () async {
            _ScriptedFlow.send = (_) async => throw f;
            expect(await flow().request(x.typed), CodeRequestOutcome.mayArrive);
            expect(state().step, ContactCodeStep.enterCode);
            expect(state().note, _late);
          });
        }

        test('no connection in time: nothing was sent, and the first step says so', () async {
          _ScriptedFlow.send = (_) async => throw const TimeoutFailure('connect');
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().step, ContactCodeStep.enterContact);
          expect(state().error, isNotNull);
        });

        test('a number or address the server refuses: the words of its own field', () async {
          _ScriptedFlow.send = (_) async => throw ApiHttpFailure(
            statusCode: 400,
            code: ApiErrorCode.validationError,
            fieldErrors: [
              const FieldError('other', 'Boshqa maydon.'),
              FieldError(x.channel.field, 'Server aytgan sabab.'),
            ],
          );
          expect(await flow().request(x.typed), CodeRequestOutcome.refused);
          expect(state().error, 'Server aytgan sabab.');
        });
      });

      test('the screens closed while a request runs: the late answer touches nothing', () async {
        final sent = Completer<ContactCodeSent>();
        _ScriptedFlow.send = (_) => sent.future;
        final asking = flow().request(x.typed);
        c.dispose();
        sent.complete(ContactCodeSent(contact: x.sent, resendAfter: const Duration(seconds: 60)));
        await asking;
      });

      group('resending', () {
        test('not before the countdown ends; then a new code, the boxes emptied and the countdown restarted', () async {
          await flow().request(x.typed);
          final resets = state().codeResets;
          await flow().resend();
          expect(_ScriptedFlow.sent, hasLength(1));
          now = now.add(const Duration(seconds: 60));
          await flow().resend();
          expect(_ScriptedFlow.sent, [x.sent, x.sent]);
          expect(state().codeResets, resets + 1);
          expect(flow().resendWait(), const Duration(seconds: 60));
        });

        test('a daily cap on resend: the wait is told in hours', () async {
          await flow().request(x.typed);
          now = now.add(const Duration(seconds: 61));
          _ScriptedFlow.send = (_) async =>
              throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(hours: 13, minutes: 5));
          await flow().resend();
          expect(state().error, 'Juda ko‘p urinish. 14 soatdan so‘ng qayta urinib ko‘ring.');
          expect(state().step, ContactCodeStep.enterCode);
          expect(flow().resendWait(), const Duration(hours: 13, minutes: 5));
        });
      });

      group('checking the code', () {
        setUp(() async => flow().request(x.typed));

        test('six digits are checked for the number or address; accepted is done', () async {
          await flow().verify('123456');
          expect(_ScriptedFlow.checked, ['${x.sent}:123456']);
          expect(state().step, ContactCodeStep.done);
          expect(state().error, isNull);
        });

        test('fewer than six digits are not sent', () async {
          await flow().verify('12345');
          expect(_ScriptedFlow.checked, isEmpty);
          expect(state().error, 'Kod 6 ta raqamdan iborat bo‘lishi kerak.');
        });

        test('a wrong code: marked, with the server\'s message counting the tries; typing clears the mark', () async {
          _ScriptedFlow.check = (_, _) async =>
              throw _http(x.channel.invalidCode, message: 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.');
          await flow().verify('000000');
          expect(state().codeRejected, isTrue);
          expect(state().error, 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.');
          expect(state().step, ContactCodeStep.enterCode);
          flow().codeEdited();
          expect(state().codeRejected, isFalse);
          expect(state().error, isNull);
        });

        test('an expired or ended code: the boxes are emptied and a new code is asked for', () async {
          final resets = state().codeResets;
          _ScriptedFlow.check = (_, _) async => throw _http(x.channel.expiredCode);
          await flow().verify('123456');
          expect(state().codeResets, resets + 1);
          expect(state().error, x.ended);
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
          expect(state().error, _switchedOff);
        });

        test(
          'a second tap while the code is checked sends nothing more; the screens closed meanwhile is fine',
          () async {
            final answer = Completer<bool>();
            _ScriptedFlow.check = (_, _) => answer.future;
            final first = flow().verify('123456');
            expect(state().busy, isTrue);
            await flow().verify('123456');
            expect(_ScriptedFlow.checked, hasLength(1));
            c.dispose();
            answer.complete(true);
            await first;
          },
        );

        test('a check that returns not accepted stays on the code step', () async {
          _ScriptedFlow.check = (_, _) async => false;
          await flow().verify('123456');
          expect(state().step, ContactCodeStep.enterCode);
          expect(state().busy, isFalse);
        });

        test(
          'too many wrong codes from this address: told how long to wait; the resend countdown is its own',
          () async {
            _ScriptedFlow.check = (_, _) async =>
                throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(minutes: 20));
            now = now.add(const Duration(seconds: 15));
            await flow().verify('123456');
            expect(state().error, 'Juda ko‘p urinish. 20 daqiqadan so‘ng qayta urinib ko‘ring.');
            expect(flow().resendWait(), const Duration(seconds: 45));
          },
        );

        test('changing the number or address after a wrong code: the code\'s message stays behind', () async {
          _ScriptedFlow.check = (_, _) async =>
              throw _http(x.channel.invalidCode, message: 'Kod noto‘g‘ri. Yana 3 marta urinib ko‘rishingiz mumkin.');
          await flow().verify('000000');
          flow().changeContact();
          expect(state().error, isNull);
          expect(state().codeRejected, isFalse);
          expect(state().contact, x.sent);
        });

        test('changing the number or address keeps a blocked account\'s notice', () async {
          _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.accountBlocked, status: 403);
          await flow().verify('123456');
          flow().changeContact();
          expect(state().blocked, isTrue);
          expect(state().error, contains('bloklangan'));
        });

        test('an ended code is not reopened: asking again for the same number or address sends a new one', () async {
          _ScriptedFlow.check = (_, _) async => throw _http(x.channel.expiredCode);
          await flow().verify('123456');
          flow().changeContact();
          _ScriptedFlow.sent.clear();
          expect(await flow().request(x.typed), CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, [x.sent]);
          expect(state().codeEnded, isFalse);
        });
      });

      test('asked again after the countdown and refused (429): the code sent before can still be typed', () async {
        await flow().request(x.typed);
        flow().changeContact();
        now = now.add(const Duration(seconds: 61));
        _ScriptedFlow.send = (_) async =>
            throw _http(ApiErrorCode.rateLimited, status: 429, retryAfter: const Duration(seconds: 42));
        expect(await flow().request(x.typed), isNot(CodeRequestOutcome.refused));
        expect(state().step, ContactCodeStep.enterCode);
        expect(state().contact, x.sent);
        expect(state().error, 'Juda ko‘p urinish. 42 soniyadan so‘ng qayta urinib ko‘ring.');
        expect(flow().resendWait(), const Duration(seconds: 42));
        // An ended code cannot: the refusal stays on the first step.
        _ScriptedFlow.check = (_, _) async => throw _http(x.channel.expiredCode);
        await flow().verify('123456');
        now = now.add(const Duration(seconds: 43));
        expect(await flow().request(x.typed), CodeRequestOutcome.refused);
        expect(state().step, ContactCodeStep.enterContact);
      });

      group('a contact only the server knows', () {
        test('asked for without one; the answer names it; not asked again while it counts down', () async {
          _ScriptedFlow.send = (_) async => ContactCodeSent(contact: x.sent, resendAfter: const Duration(seconds: 60));
          expect(await flow().askShared(), CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, ['']);
          expect(state().step, ContactCodeStep.enterCode);
          expect(state().contact, x.sent);
          expect(await flow().askShared(), CodeRequestOutcome.sent);
          expect(_ScriptedFlow.sent, hasLength(1), reason: 'the code sent still counts down');
          now = now.add(const Duration(seconds: 60));
          await flow().askShared();
          expect(_ScriptedFlow.sent, ['', x.sent]);
        });

        test('no answer: the code step without it; the next answer names it', () async {
          _ScriptedFlow.send = (_) async => throw const ApiUnreachableFailure(mayHaveArrived: true);
          expect(await flow().askShared(), CodeRequestOutcome.mayArrive);
          expect(state().contact, isEmpty);
          expect(state().step, ContactCodeStep.enterCode);
          now = now.add(const Duration(seconds: 60));
          _ScriptedFlow.send = (_) async => ContactCodeSent(contact: x.sent, resendAfter: const Duration(seconds: 60));
          await flow().resend();
          expect(state().contact, x.sent);
        });
      });

      test('a failure the feature deals with is not told here, on sending and on checking', () async {
        await flow().request(x.typed);
        _ScriptedFlow.taken = (f) => f is ApiHttpFailure && f.code == ApiErrorCode.featureDisabled;
        _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.featureDisabled, status: 503);
        await flow().verify('123456');
        expect(state().busy, isFalse);
        expect(state().error, isNull);
        expect(state().switchedOff, isFalse);
        now = now.add(const Duration(seconds: 60));
        _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.featureDisabled, status: 503);
        await flow().resend();
        expect(state().busy, isFalse);
        expect(state().error, isNull);
        expect(state().switchedOff, isFalse);
      });

      if (x.channel == ContactChannel.phone) {
        group('SMS_UNAVAILABLE', () {
          test(
            'SMS_UNAVAILABLE: the code step opens all the same (a late SMS still works), a new code in 60 s',
            () async {
              _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
              expect(await flow().request(x.typed), CodeRequestOutcome.mayArrive);
              expect(state().step, ContactCodeStep.enterCode);
              expect(state().contact, x.sent);
              expect(state().note, _smsLate);
              expect(state().error, isNull);
              expect(state().sendUncertain, isTrue);
              expect(flow().resendWait(), const Duration(seconds: 60));
            },
          );

          test('after SMS_UNAVAILABLE a code sent on resend clears the note and the uncertainty', () async {
            _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
            await flow().request(x.typed);
            now = now.add(const Duration(seconds: 60));
            _ScriptedFlow.send = (p) async => ContactCodeSent(contact: p, resendAfter: const Duration(seconds: 60));
            await flow().resend();
            expect(state().sendUncertain, isFalse);
            expect(state().note, isNull);
            expect(state().error, isNull);
          });

          test('the same number again after SMS_UNAVAILABLE keeps the late-SMS note', () async {
            _ScriptedFlow.send = (_) async => throw _http(ApiErrorCode.smsUnavailable, status: 503);
            await flow().request(x.typed);
            flow().changeContact();
            expect(await flow().request(x.typed), CodeRequestOutcome.sent);
            expect(_ScriptedFlow.sent, hasLength(1));
            expect(state().note, _smsLate);
            expect(state().sendUncertain, isTrue);
          });
        });
      }
    });
  }
}
