// Real-backend integration: the password reset by an e-mailed code, as the
// app does it (B9), and crash reports, those of earlier Android runs
// included.
// Skipped unless ATLAS_IT_BASE_URL is set (a local, disposable backend only —
// see backend_session_test.dart). The reset round trip also needs
// ATLAS_IT_MAIL_OUTBOX: the backend's MAIL_OUTBOX_DIR with MAIL_TRANSPORT=outbox.
import 'dart:convert';
import 'dart:io';

import 'package:atlas_api/atlas_api.dart'
    show ClientErrorReport, ClientErrorReportKindEnum, ClientErrorReportPlatformEnum;
import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/logging/android_crashes.dart';
import 'package:atlas_mobile/core/logging/crash_reporter.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/auth/data/email_code_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_session_test.dart' show Device, waitForAccessExpiry;

final _base = Platform.environment['ATLAS_IT_BASE_URL'];
final _outbox = Platform.environment['ATLAS_IT_MAIL_OUTBOX'];
const _password = 'it-password-123';
const _newPassword = 'it-new-password-456';

class _Records implements AndroidCrashRecords {
  _Records(this.crashes);
  final List<AndroidCrash> crashes;
  final acknowledged = <String>[];

  @override
  Future<List<AndroidCrash>> pending() async => crashes;

  @override
  Future<void> acknowledge(Iterable<String> ids) async => acknowledged.addAll(ids);
}

String _email(String label) => 'mobile-$label-${DateTime.now().microsecondsSinceEpoch}@test.local';

/// The newest six-digit code e-mailed to [email] (the backend's job makes
/// and mails it in the background; it is never stored, so the mail is the
/// only place to read it).
Future<String> _codeFor(String email) async {
  for (var i = 0; i < 100; i++) {
    final mails = [
      for (final f in Directory(_outbox!).listSync().whereType<File>())
        if (jsonDecode(f.readAsStringSync())
            case {'to': final String to, 'text': final String text, 'createdAt': final String at} when to == email)
          (at, text),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (mails.isNotEmpty) return RegExp(r'\b\d{6}\b').firstMatch(mails.last.$2)![0]!;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  throw StateError('no code e-mail for $email');
}

void main() {
  group('real backend: password reset and crash reports', skip: _base == null ? 'set ATLAS_IT_BASE_URL to run' : null, () {
    test(
      'reset code: the same answer for an account and an unknown address; a second ask within a minute is RATE_LIMITED',
      () async {
        final d = Device();
        await d.session.restore();
        final email = _email('reset');
        await d.register(email: email, password: _password);
        final repo = EmailCodeRepository(d.client);
        final known = await repo.requestPasswordResetCode(email);
        final unknown = await repo.requestPasswordResetCode(_email('nobody'));
        expect(known.resendAfter, unknown.resendAfter);
        expect(known.email, email.toLowerCase());
        await expectLater(
          repo.requestPasswordResetCode(email),
          throwsA(isA<ApiHttpFailure>().having((f) => f.code, 'code', ApiErrorCode.rateLimited)),
        );
      },
    );

    test(
      'round trip: code asked for in the app, a wrong code refused, the new password set, the phone signed out, sign-in with the new one',
      skip: _outbox == null ? 'set ATLAS_IT_MAIL_OUTBOX to the backend MAIL_OUTBOX_DIR' : null,
      () async {
        final d = Device();
        await d.session.restore();
        final email = _email('roundtrip');
        await d.register(email: email, password: _password);
        final repo = EmailCodeRepository(d.client);
        await repo.requestPasswordResetCode(email);
        final code = await _codeFor(email);
        final wrong = code == '000000' ? '111111' : '000000';

        await expectLater(
          repo.resetPassword(email: email, code: wrong, password: _newPassword),
          throwsA(isA<ApiHttpFailure>().having((f) => f.code, 'code', ApiErrorCode.emailCodeInvalid)),
        );
        await repo.resetPassword(email: email, code: code, password: _newPassword);
        await expectLater(
          repo.resetPassword(email: email, code: code, password: 'it-third-password-789'),
          throwsA(isA<ApiHttpFailure>().having((f) => f.code, 'code', ApiErrorCode.emailCodeExpired)),
        );

        await waitForAccessExpiry();
        expect(await d.me(), isA<SessionEndedFailure>());
        expect(d.session.state, const SessionExpired(SignedOutReason.revoked));
        expect(d.kv.values, isEmpty);

        final fresh = Device();
        await fresh.session.restore();
        await expectLater(fresh.session.login(email: email, password: _password), throwsA(isA<ApiHttpFailure>()));
        await fresh.session.login(email: email, password: _newPassword);
        expect(fresh.session.state, isA<Authenticated>());
      },
    );

    test('a crash report reaches the server log endpoint', () async {
      final send = httpErrorReportSender(
        AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: _base!),
      );
      Object? failure;
      final sent = <ClientErrorReport>[];
      final reporter = CrashReporter(
        send: (reports) async {
          try {
            await send(reports);
            sent.addAll(reports);
          } on Object catch (e) {
            failure = e;
            rethrow;
          }
        },
        appVersion: '0.1.0+1',
        platform: ClientErrorReportPlatformEnum.android,
        osVersion: 'it',
      )..currentRoute = () => '/wardrobe';
      reporter.record(
        StateError('mobile integration test report'),
        StackTrace.current,
        kind: ClientErrorReportKindEnum.dart,
      );
      await reporter.flush();
      expect(failure, isNull);
      expect(sent, hasLength(1));
    });

    test('Android crashes of earlier runs: a full batch of the largest records is taken and acknowledged', () async {
      final send = httpErrorReportSender(
        AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: _base!),
      );
      Object? failure;
      final reporter = CrashReporter(
        send: (reports) async {
          try {
            await send(reports);
          } on Object catch (e) {
            failure = e;
            rethrow;
          }
        },
        appVersion: '0.1.0+1',
        platform: ClientErrorReportPlatformEnum.android,
        osVersion: 'it',
      );
      const kinds = [
        ClientErrorReportKindEnum.androidJava,
        ClientErrorReportKindEnum.androidNative,
        ClientErrorReportKindEnum.androidAnr,
      ];
      final records = _Records([
        for (var i = 0; i < CrashReporter.maxBatch; i++)
          AndroidCrash(
            id: 'exit-$i',
            kind: kinds[i % kinds.length],
            occurredAt: DateTime.utc(2026, 10, 17, 9, i),
            errorType: 'mobile integration test ${kinds[i % kinds.length].name}',
            message: 'word ' * 200, // 1000 characters, the limit
            stack: List.filled(100, '#00 pc 000000000004ca1c  libc.so (abort+168)').join('\n'), // cut to 4000
          ),
      ]);
      await reporter.reportAndroidCrashes(records);
      expect(failure, isNull);
      expect(records.acknowledged, [for (var i = 0; i < CrashReporter.maxBatch; i++) 'exit-$i']);
    });
  });
}
