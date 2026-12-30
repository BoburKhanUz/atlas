import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/network/error_mapper.dart';
import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';

/// (code, status the backend uses, kind, retryable)
const _contract = <(String, int, ApiErrorKind, bool)>[
  ('BAD_REQUEST', 400, ApiErrorKind.invalidRequest, false),
  ('VALIDATION_ERROR', 400, ApiErrorKind.invalidRequest, false),
  ('UNAUTHORIZED', 401, ApiErrorKind.unauthorized, false),
  ('FORBIDDEN', 403, ApiErrorKind.forbidden, false),
  ('NOT_FOUND', 404, ApiErrorKind.notFound, false),
  ('CONFLICT', 409, ApiErrorKind.conflict, false),
  ('PAYLOAD_TOO_LARGE', 413, ApiErrorKind.invalidImage, false),
  ('UNSUPPORTED_MEDIA_TYPE', 415, ApiErrorKind.invalidImage, false),
  ('INVALID_IMAGE', 422, ApiErrorKind.invalidImage, false),
  ('UNSUPPORTED_IMAGE_FORMAT', 415, ApiErrorKind.invalidImage, false),
  ('IMAGE_DIMENSIONS', 422, ApiErrorKind.invalidImage, false),
  ('IDEMPOTENCY_KEY_MISMATCH', 409, ApiErrorKind.idempotencyMismatch, false),
  ('IDEMPOTENCY_IN_PROGRESS', 409, ApiErrorKind.inProgress, true),
  ('RATE_LIMITED', 429, ApiErrorKind.rateLimited, true),
  ('INTERNAL', 500, ApiErrorKind.server, true),
  ('INVALID_TOKEN', 401, ApiErrorKind.sessionTerminal, false),
  ('SESSION_EXPIRED', 401, ApiErrorKind.sessionTerminal, false),
  ('SESSION_REVOKED', 401, ApiErrorKind.sessionTerminal, false),
  ('REFRESH_REUSED', 401, ApiErrorKind.sessionTerminal, false),
  ('SESSION_RACE', 401, ApiErrorKind.sessionRace, true),
  ('CLIENT_MISMATCH', 401, ApiErrorKind.sessionTerminal, false),
  ('SESSION_BUSY', 503, ApiErrorKind.sessionBusy, true),
  ('NOT_A_GARMENT', 422, ApiErrorKind.invalidImage, false),
  ('AI_QUOTA_EXCEEDED', 429, ApiErrorKind.rateLimited, true),
  ('AI_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('PHOTO_QUALITY_TOO_LOW', 422, ApiErrorKind.invalidImage, false),
  ('SKIN_NOT_VISIBLE', 422, ApiErrorKind.invalidImage, false),
  ('ANALYSIS_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('RESET_TOKEN_INVALID', 400, ApiErrorKind.invalidRequest, false),
  ('PASSWORD_RESET_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('CONSENT_REQUIRED', 403, ApiErrorKind.consentRequired, false),
  ('APP_UPDATE_REQUIRED', 426, ApiErrorKind.updateRequired, false),
  ('ACCOUNT_BLOCKED', 403, ApiErrorKind.accountBlocked, false),
  ('MAINTENANCE', 503, ApiErrorKind.maintenance, true),
  ('FEATURE_DISABLED', 503, ApiErrorKind.featureDisabled, false),
  ('PHONE_CODE_INVALID', 400, ApiErrorKind.invalidRequest, false),
  ('PHONE_CODE_EXPIRED', 400, ApiErrorKind.invalidRequest, false),
  ('PHONE_IN_USE', 409, ApiErrorKind.conflict, false),
  ('SMS_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('EMAIL_CODE_INVALID', 400, ApiErrorKind.invalidRequest, false),
  ('EMAIL_CODE_EXPIRED', 400, ApiErrorKind.invalidRequest, false),
  ('PREMIUM_REQUIRED', 403, ApiErrorKind.premiumRequired, false),
  ('WARDROBE_LIMIT_REACHED', 403, ApiErrorKind.premiumRequired, false),
  ('TRIAL_ALREADY_USED', 409, ApiErrorKind.conflict, false),
  ('SUBSCRIPTION_ACTIVE', 409, ApiErrorKind.conflict, false),
  ('PURCHASE_INVALID', 422, ApiErrorKind.invalidRequest, false),
  ('PURCHASE_IN_USE', 409, ApiErrorKind.conflict, false),
  ('PAYMENT_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('WARDROBE_TOO_SMALL', 409, ApiErrorKind.conflict, false),
  ('TELEGRAM_UNAVAILABLE', 503, ApiErrorKind.server, true),
  ('AI_CONSENT_REQUIRED', 403, ApiErrorKind.aiConsentRequired, true),
  ('TELEGRAM_SIGN_IN_EXPIRED', 400, ApiErrorKind.invalidRequest, false),
  ('TELEGRAM_PROOF_REQUIRED', 409, ApiErrorKind.conflict, false),
  ('TELEGRAM_NOT_LINKED', 409, ApiErrorKind.conflict, false),
  ('TELEGRAM_LINK_EXPIRED', 400, ApiErrorKind.invalidRequest, false),
  ('TELEGRAM_ALREADY_LINKED', 409, ApiErrorKind.conflict, false),
  ('TELEGRAM_IN_USE', 409, ApiErrorKind.conflict, false),
  ('TELEGRAM_LAST_SIGN_IN', 409, ApiErrorKind.conflict, false),
  ('METHOD_PROOF_REQUIRED', 403, ApiErrorKind.forbidden, false),
];

Response<dynamic> _resp(int status, Object? data, {Map<String, List<String>> headers = const {}}) => Response<dynamic>(
  requestOptions: RequestOptions(path: '/x'),
  statusCode: status,
  data: data,
  headers: Headers.fromMap(headers),
);

void main() {
  test('the mapper knows exactly the contract codes', () {
    expect(
      ApiErrorCode.values.where((c) => c != ApiErrorCode.unknown).map((c) => c.wire).toSet(),
      _contract.map((c) => c.$1).toSet(),
    );
  });

  test('the list above is ErrorResponse.code of docs/api/openapi.json', () {
    final spec = jsonDecode(File('../../docs/api/openapi.json').readAsStringSync()) as Map<String, dynamic>;
    final schemas = (spec['components'] as Map<String, dynamic>)['schemas'] as Map<String, dynamic>;
    final code = ((schemas['ErrorResponse'] as Map<String, dynamic>)['properties'] as Map<String, dynamic>)['code'];
    expect(((code as Map<String, dynamic>)['enum'] as List<dynamic>).toSet(), _contract.map((c) => c.$1).toSet());
  });

  test('the SMS sign-in codes read in the server\'s own words (apps/api/internal/apierr)', () {
    for (final (code, status, text) in [
      ('PHONE_CODE_INVALID', 400, 'Kod noto‘g‘ri. Qayta urinib ko‘ring.'),
      ('PHONE_CODE_EXPIRED', 400, 'Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.'),
      ('PHONE_IN_USE', 409, 'Bu telefon raqami boshqa hisobga ulangan.'),
      ('SMS_UNAVAILABLE', 503, 'SMS yuborib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.'),
    ]) {
      final f = ApiErrorMapper.fromResponse(_resp(status, errorBody(code))) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.userMessage, text, reason: code);
    }
  });

  test('the Telegram sign-in\'s codes read in the server\'s own words (TG2)', () {
    for (final (code, status, text) in [
      ('TELEGRAM_SIGN_IN_EXPIRED', 400, 'Telegram orqali kirish vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.'),
      (
        'TELEGRAM_PROOF_REQUIRED',
        409,
        'Bu raqam bilan hisob bor. Telegramni unga ulash uchun raqamni bir marta SMS kod bilan tasdiqlang.',
      ),
      (
        'TELEGRAM_NOT_LINKED',
        409,
        'Bu raqam bilan hisob bor, lekin bu Telegram unga ulanmagan. Boshqa usul bilan kiring.',
      ),
    ]) {
      final f = ApiErrorMapper.fromResponse(_resp(status, errorBody(code))) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.userMessage, text, reason: code);
    }
  });

  test('linking Telegram in the profile: the codes read in the server\'s own words (TG3)', () {
    for (final (code, status, text) in [
      ('TELEGRAM_LINK_EXPIRED', 400, 'Telegramni ulash vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.'),
      ('TELEGRAM_ALREADY_LINKED', 409, 'Hisobingizga boshqa Telegram ulangan. Avval uni uzing.'),
      (
        'TELEGRAM_IN_USE',
        409,
        'Bu Telegram boshqa Lookly hisobiga ulangan. Uni o‘sha hisobda uzing yoki boshqa Telegramni ulang.',
      ),
      ('METHOD_PROOF_REQUIRED', 403, 'Kirish usullarini o‘zgartirishdan oldin bu siz ekaningizni tasdiqlang.'),
      (
        'TELEGRAM_LAST_SIGN_IN',
        409,
        'Telegramni uzsangiz, hisobingizga kira olmay qolasiz. '
            'Avval email ulang yoki raqamingizni SMS kod bilan tasdiqlang.',
      ),
    ]) {
      final f = ApiErrorMapper.fromResponse(_resp(status, errorBody(code))) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.userMessage, text, reason: code);
    }
  });

  test('the e-mail code\'s codes read like the SMS code\'s (B9)', () {
    for (final (code, text) in [
      ('EMAIL_CODE_INVALID', 'Kod noto‘g‘ri. Qayta urinib ko‘ring.'),
      ('EMAIL_CODE_EXPIRED', 'Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.'),
    ]) {
      final f = ApiErrorMapper.fromResponse(_resp(400, errorBody(code))) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.code.kind, ApiErrorKind.invalidRequest);
      expect(f.userMessage, text, reason: code);
    }
  });

  test('MAINTENANCE reads as the server says it: maintenance, with its Retry-After', () {
    final f = ApiErrorMapper.fromResponse(
      _resp(
        503,
        errorBody('MAINTENANCE'),
        headers: {
          'retry-after': ['300'],
        },
      ),
    );
    expect(f, isA<ApiHttpFailure>());
    f as ApiHttpFailure;
    expect(f.code, ApiErrorCode.maintenance);
    expect(f.retryAfter, const Duration(seconds: 300));
    expect(f.userMessage, 'Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.');
  });

  test('FEATURE_DISABLED: the section is switched off, not retried, in the contract\'s words', () {
    final f = ApiErrorMapper.fromResponse(_resp(503, errorBody('FEATURE_DISABLED'))) as ApiHttpFailure;
    expect(f.code, ApiErrorCode.featureDisabled);
    expect(f.retryable, isFalse);
    expect(f.retryAfter, isNull);
    expect(f.userMessage, 'Bu bo‘lim vaqtincha ishlamayapti.');
  });

  test('Premium (B11): "needs Premium", never retried, in the app\'s words (no button, no payment link)', () {
    for (final (code, details, text) in [
      ('PREMIUM_REQUIRED', null, 'Bu imkoniyat Premium obunada mavjud.'),
      (
        'WARDROBE_LIMIT_REACHED',
        [
          {'path': 'limit', 'message': '250'},
        ],
        'Bepul garderobga 250 tagacha kiyim qo‘shish mumkin, Premium’da bu cheklov yo‘q. '
            'Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.',
      ),
      // Without the limit (or with one that is not a number): no number.
      (
        'WARDROBE_LIMIT_REACHED',
        null,
        'Bepul garderob to‘ldi, Premium’da bu cheklov yo‘q. '
            'Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.',
      ),
      (
        'WARDROBE_LIMIT_REACHED',
        [
          {'path': 'limit', 'message': 'ko‘p'},
        ],
        'Bepul garderob to‘ldi, Premium’da bu cheklov yo‘q. '
            'Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.',
      ),
    ]) {
      final f = ApiErrorMapper.fromResponse(
        _resp(403, errorBody(code, error: 'Backend matni', details: details)),
      ) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.kind, ApiErrorKind.premiumRequired);
      expect(f.needsPremium, isTrue, reason: code);
      expect(f.retryable, isFalse, reason: code);
      expect(f.userMessage, text, reason: code);
    }
    for (final other in [const NoNetworkFailure(), ApiErrorMapper.fromResponse(_resp(403, errorBody('FORBIDDEN')))]) {
      expect(other.needsPremium, isFalse);
    }
  });

  test('the purchase codes (B11) read in the app\'s words', () {
    for (final (code, status, text) in [
      ('TRIAL_ALREADY_USED', 409, 'Bepul sinov muddatidan avval foydalangansiz.'),
      ('SUBSCRIPTION_ACTIVE', 409, 'Premium obunangiz allaqachon faol.'),
      ('PURCHASE_INVALID', 422, 'Xaridni tasdiqlab bo‘lmadi.'),
      ('PURCHASE_IN_USE', 409, 'Bu xarid boshqa Lookly hisobiga bog‘langan.'),
      ('PAYMENT_UNAVAILABLE', 503, 'To‘lov xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.'),
    ]) {
      final f = ApiErrorMapper.fromResponse(_resp(status, errorBody(code, error: 'Backend matni'))) as ApiHttpFailure;
      expect(f.code.wire, code);
      expect(f.userMessage, text, reason: code);
    }
  });

  group('every backend error code', () {
    for (final (code, status, kind, retryable) in _contract) {
      test('$code → $kind, retryable=$retryable, status/code/message/requestId preserved', () {
        final f = ApiErrorMapper.fromResponse(
          _resp(status, errorBody(code, error: 'Backend matni', requestId: 'r-$code')),
        );
        expect(f, isA<ApiHttpFailure>());
        f as ApiHttpFailure;
        expect(f.statusCode, status);
        expect(f.code.wire, code);
        expect(f.rawCode, code);
        expect(f.kind, kind);
        expect(f.retryable, retryable);
        expect(f.serverMessage, 'Backend matni');
        expect(f.requestId, 'r-$code');
        expect(f.userMessage, isNotEmpty);
        expect(f.userMessage, isNot(contains('Exception')));
      });
    }
  });

  test('terminal session codes are exactly the recovery-vector terminalCodes', () {
    expect(ApiErrorCode.values.where((c) => c.isTerminalSession).map((c) => c.wire).toSet(), {
      'INVALID_TOKEN',
      'SESSION_EXPIRED',
      'SESSION_REVOKED',
      'REFRESH_REUSED',
      'CLIENT_MISMATCH',
    });
  });

  group('Retry-After', () {
    test('delta-seconds on SESSION_BUSY', () {
      final f = ApiErrorMapper.fromResponse(
        _resp(
          503,
          errorBody('SESSION_BUSY'),
          headers: {
            'retry-after': ['1'],
          },
        ),
      ) as ApiHttpFailure;
      expect(f.retryAfter, const Duration(seconds: 1));
    });

    test('on IDEMPOTENCY_IN_PROGRESS', () {
      final f = ApiErrorMapper.fromResponse(
        _resp(
          409,
          errorBody('IDEMPOTENCY_IN_PROGRESS'),
          headers: {
            'retry-after': ['3'],
          },
        ),
      );
      expect(f.retryAfter, const Duration(seconds: 3));
    });

    test('HTTP-date form', () {
      final now = DateTime.utc(2026, 10, 5, 10);
      final date = HttpDate.format(now.add(const Duration(seconds: 30)));
      expect(ApiErrorMapper.parseRetryAfter(date, now: now), const Duration(seconds: 30));
      expect(
        ApiErrorMapper.parseRetryAfter(HttpDate.format(now.subtract(const Duration(minutes: 1))), now: now),
        Duration.zero,
      );
    });

    test('absent, negative or garbage → null', () {
      expect(ApiErrorMapper.parseRetryAfter(null), isNull);
      expect(ApiErrorMapper.parseRetryAfter('-5'), isNull);
      expect(ApiErrorMapper.parseRetryAfter('soon'), isNull);
    });
  });

  test('VALIDATION_ERROR details become field errors; the backend message is shown', () {
    final f = ApiErrorMapper.fromResponse(
      _resp(
        400,
        errorBody(
          'VALIDATION_ERROR',
          error: 'Parol kamida 8 belgi bo‘lishi kerak',
          details: [
            {'path': 'password', 'message': 'too short'},
            {'path': 7, 'message': 'ignored: path must be a string'},
          ],
        ),
      ),
    ) as ApiHttpFailure;
    expect(f.fieldErrors, [const FieldError('password', 'too short')]);
    expect(f.userMessage, 'Parol kamida 8 belgi bo‘lishi kerak');
  });

  test('technical backend text is never shown to users', () {
    final f = ApiErrorMapper.fromResponse(
      _resp(409, errorBody('CONFLICT', error: 'PrismaClientKnownRequestError: Unique constraint at User.email')),
    );
    expect(f.userMessage, UserMessages.generic);
  });

  test('image errors get specific guidance', () {
    String msg(String code) => ApiErrorMapper.fromResponse(_resp(422, errorBody(code))).userMessage;
    expect(msg('UNSUPPORTED_IMAGE_FORMAT'), contains('JPEG, PNG yoki WebP'));
    expect(msg('IMAGE_DIMENSIONS'), contains('256 px'));
    expect(msg('PAYLOAD_TOO_LARGE'), contains('8 MB'));
  });

  test('an unknown future code keeps the raw code and is not retryable unless 5xx', () {
    final f4 = ApiErrorMapper.fromResponse(_resp(418, errorBody('TEAPOT'))) as ApiHttpFailure;
    expect(f4.code, ApiErrorCode.unknown);
    expect(f4.rawCode, 'TEAPOT');
    expect(f4.retryable, isFalse);
    final f5 = ApiErrorMapper.fromResponse(_resp(502, errorBody('UPSTREAM'))) as ApiHttpFailure;
    expect(f5.retryable, isTrue);
  });

  group('responses that are not the contract', () {
    test('HTML from a proxy', () {
      final f = ApiErrorMapper.fromResponse(_resp(502, '<html>Bad gateway</html>'));
      expect(f, isA<UnexpectedResponseFailure>());
      expect(f.retryable, isTrue);
      expect(f.userMessage, UserMessages.unexpected);
    });

    test('JSON without code/error', () {
      expect(ApiErrorMapper.fromResponse(_resp(400, {'message': 'x'})), isA<UnexpectedResponseFailure>());
    });

    test('JSON error body delivered as a string or bytes', () {
      expect(
        ApiErrorMapper.fromResponse(_resp(404, '{"error":"Topilmadi","code":"NOT_FOUND"}')),
        isA<ApiHttpFailure>(),
      );
    });
  });

  group('transport errors', () {
    DioException ex(DioExceptionType t, [Object? error]) => DioException(
      requestOptions: RequestOptions(path: '/x'),
      type: t,
      error: error,
    );

    test('timeouts', () {
      for (final t in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final f = ApiErrorMapper.fromDio(ex(t), deviceHasNetwork: true);
        expect(f, isA<TimeoutFailure>(), reason: '$t');
        expect(f.retryable, isTrue);
      }
    });

    test('whether the request may have arrived: only when it was lost after it went out', () {
      const closed = HttpException('Connection closed before full header was received');
      const reset = SocketException('Connection reset by peer');
      const refused = SocketException('Connection refused');
      for (final (type, cause, arrived) in [
        (DioExceptionType.connectionTimeout, null, false),
        (DioExceptionType.sendTimeout, null, true),
        (DioExceptionType.receiveTimeout, null, true),
        (DioExceptionType.connectionError, refused, false), // Dio: while connecting
        (DioExceptionType.connectionError, closed, true),
        (DioExceptionType.unknown, reset, true), // Dio: while sending or waiting for the answer
        (DioExceptionType.unknown, closed, true),
        (DioExceptionType.badCertificate, null, false),
        (DioExceptionType.cancel, null, false),
      ]) {
        for (final online in [true, false]) {
          final f = ApiErrorMapper.fromDio(ex(type, cause), deviceHasNetwork: online);
          expect(f.mayHaveArrived, arrived, reason: '$type $cause online=$online');
          expect(f.unsent.mayHaveArrived, isFalse);
          expect(f.unsent.userMessage, f.userMessage);
          expect(f.unsent.runtimeType, f.runtimeType);
        }
      }
    });

    // Real sockets: what Dio's own adapter throws, which the table above rests on.
    for (final (what, answer, arrived) in [
      ('closed without an answer', (Socket s) => s.destroy(), true),
      (
        'closed in the middle of the header',
        (Socket s) => s
          ..write('HTTP/1.1 20')
          ..destroy(),
        true,
      ),
      (
        'reset',
        (Socket s) {
          // SO_LINGER 0: the close is sent as a reset.
          s.setRawOption(RawSocketOption(RawSocketOption.levelSocket, 13, Uint8List(8)..[0] = 1));
          s.destroy();
        },
        true,
      ),
      ('nobody listens', null, false),
    ]) {
      test('a real connection: $what', () async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = server.port;
        if (answer == null) {
          await server.close();
        } else {
          addTearDown(server.close);
          server.listen((s) => s.listen((_) => answer(s), onError: (_) {}));
        }
        final dio = Dio();
        addTearDown(dio.close);
        try {
          await dio.post<Object?>('http://127.0.0.1:$port/', data: {'a': 1});
          fail('answered');
        } on DioException catch (e) {
          final f = ApiErrorMapper.fromDio(e, deviceHasNetwork: true);
          expect(f, isA<ApiUnreachableFailure>());
          expect(f.mayHaveArrived, arrived, reason: '${e.type} ${e.error}');
        }
      }, testOn: 'linux');
    }

    test('a success whose JSON is cut off: the request was carried out, and nobody can read the answer', () async {
      final h = Harness([RawReply(200, '{"sent":', contentType: 'application/json')]);
      try {
        await h.dio.post<Object?>('/api/v1/auth/email/code', data: {'email': 'a@test.local'});
        fail('answered');
      } on DioException catch (e) {
        final f = ApiErrorMapper.fromDio(e, deviceHasNetwork: true);
        expect(f, isA<UnexpectedResponseFailure>());
        expect(f.mayHaveArrived, isTrue);
      }
    });

    test('an answer that is not the API\'s: a gateway that got none (502, 504) or a success nobody can read may have '
        'passed the request on; a refusal did not', () {
      for (final (status, arrived) in [(200, true), (502, true), (504, true), (503, false), (404, false)]) {
        final f = ApiErrorMapper.fromResponse(_resp(status, '<html>Bad Gateway</html>'));
        expect(f, isA<UnexpectedResponseFailure>());
        expect(f.mayHaveArrived, arrived, reason: '$status');
      }
      expect(
        ApiErrorMapper.fromResponse(_resp(502, '{"error":"x","code":"INTERNAL"}')).mayHaveArrived,
        isFalse,
        reason: 'the API\'s own answer says what happened',
      );
    });

    test('connection error with the device offline → NoNetworkFailure', () {
      expect(
        ApiErrorMapper.fromDio(
          ex(DioExceptionType.connectionError, const SocketException('x')),
          deviceHasNetwork: false,
        ),
        isA<NoNetworkFailure>(),
      );
    });

    test('connection error with the device online → ApiUnreachableFailure', () {
      expect(
        ApiErrorMapper.fromDio(
          ex(DioExceptionType.connectionError, const SocketException('refused')),
          deviceHasNetwork: true,
        ),
        isA<ApiUnreachableFailure>(),
      );
    });

    test('bad certificate / TLS handshake → insecure, never retryable', () {
      expect(
        ApiErrorMapper.fromDio(ex(DioExceptionType.badCertificate), deviceHasNetwork: true),
        isA<InsecureConnectionFailure>(),
      );
      final tls = ApiErrorMapper.fromDio(
        ex(DioExceptionType.connectionError, const HandshakeException('x')),
        deviceHasNetwork: true,
      );
      expect(tls, isA<InsecureConnectionFailure>());
      expect(tls.retryable, isFalse);
    });

    test('cancel → CancelledFailure', () {
      expect(ApiErrorMapper.fromDio(ex(DioExceptionType.cancel), deviceHasNetwork: true), isA<CancelledFailure>());
    });

    test('user messages never leak exception text', () {
      final f = ApiErrorMapper.fromDio(
        ex(DioExceptionType.connectionError, const SocketException('Failed host lookup: api.secret.internal')),
        deviceHasNetwork: true,
      );
      expect(f.userMessage, isNot(contains('api.secret.internal')));
      expect(f.describe(), isNot(contains('api.secret.internal')));
    });
  });
}
