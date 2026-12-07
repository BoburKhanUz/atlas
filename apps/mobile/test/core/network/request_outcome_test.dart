import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/network/request_outcome.dart';
import 'package:atlas_mobile/core/session/signed_out_reason.dart';
import 'package:flutter_test/flutter_test.dart';

ApiHttpFailure http(int status, ApiErrorCode code) => ApiHttpFailure(statusCode: status, code: code);

void main() {
  group('definitelyNoEffect', () {
    test('a refusal below 500 changed nothing', () {
      expect(definitelyNoEffect(http(400, ApiErrorCode.validationError)), isTrue);
      expect(definitelyNoEffect(http(404, ApiErrorCode.notFound)), isTrue);
      expect(definitelyNoEffect(http(429, ApiErrorCode.rateLimited)), isTrue);
      expect(definitelyNoEffect(http(499, ApiErrorCode.unknown)), isTrue);
    });

    test('a 5xx, a timeout or a lost connection may have been carried out', () {
      expect(definitelyNoEffect(http(500, ApiErrorCode.internal)), isFalse);
      expect(definitelyNoEffect(http(503, ApiErrorCode.aiUnavailable)), isFalse);
      expect(definitelyNoEffect(const TimeoutFailure('receive')), isFalse);
      expect(definitelyNoEffect(const ApiUnreachableFailure()), isFalse);
      expect(definitelyNoEffect(const NoNetworkFailure()), isFalse);
      expect(definitelyNoEffect(const UnexpectedResponseFailure(statusCode: 200, reason: 'body')), isFalse);
      expect(definitelyNoEffect(const UnexpectedErrorFailure('StateError')), isFalse);
    });

    test('a request that never left changed nothing', () {
      expect(definitelyNoEffect(const SessionEndedFailure(SignedOutReason.expired)), isTrue);
      expect(definitelyNoEffect(const InsecureConnectionFailure()), isTrue);
      expect(definitelyNoEffect(const SecureStorageFailure('read')), isTrue);
    });

    test('a feature can name 5xx codes that store nothing', () {
      expect(
        definitelyNoEffect(http(503, ApiErrorCode.aiUnavailable), alsoDefinite: {ApiErrorCode.aiUnavailable}),
        isTrue,
      );
      expect(definitelyNoEffect(http(500, ApiErrorCode.internal), alsoDefinite: {ApiErrorCode.aiUnavailable}), isFalse);
    });

    test('a feature can name codes that are never definite, even below 500', () {
      final inProgress = http(409, ApiErrorCode.idempotencyInProgress);
      expect(definitelyNoEffect(inProgress), isTrue);
      expect(definitelyNoEffect(inProgress, neverDefinite: {ApiErrorCode.idempotencyInProgress}), isFalse);
      // "Never" wins over "also".
      expect(
        definitelyNoEffect(
          inProgress,
          alsoDefinite: {ApiErrorCode.idempotencyInProgress},
          neverDefinite: {ApiErrorCode.idempotencyInProgress},
        ),
        isFalse,
      );
    });
  });
}
