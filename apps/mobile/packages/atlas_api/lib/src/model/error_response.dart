//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/error_response_details_inner.dart';
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'error_response.g.dart';

/// Every error response. Clients branch on `code`, never on `error`. The texts (`error`, `details[].message`) are in the request's language (Accept-Language: uz, en or ru; Uzbek otherwise); `code`, `path` and the status are the same in every language.
///
/// Properties:
/// * [code]
/// * [details]
/// * [error] - User-facing message in the request's language (uz, en or ru; Uzbek by default)
/// * [requestId]
@BuiltValue()
abstract class ErrorResponse implements Built<ErrorResponse, ErrorResponseBuilder> {
  @BuiltValueField(wireName: r'code')
  ErrorResponseCodeEnum get code;
  // enum codeEnum {  BAD_REQUEST,  VALIDATION_ERROR,  UNAUTHORIZED,  FORBIDDEN,  NOT_FOUND,  CONFLICT,  PAYLOAD_TOO_LARGE,  UNSUPPORTED_MEDIA_TYPE,  INVALID_IMAGE,  UNSUPPORTED_IMAGE_FORMAT,  IMAGE_DIMENSIONS,  IDEMPOTENCY_KEY_MISMATCH,  IDEMPOTENCY_IN_PROGRESS,  RATE_LIMITED,  INTERNAL,  INVALID_TOKEN,  SESSION_EXPIRED,  SESSION_REVOKED,  REFRESH_REUSED,  SESSION_RACE,  CLIENT_MISMATCH,  SESSION_BUSY,  NOT_A_GARMENT,  AI_QUOTA_EXCEEDED,  AI_UNAVAILABLE,  PHOTO_QUALITY_TOO_LOW,  SKIN_NOT_VISIBLE,  ANALYSIS_UNAVAILABLE,  RESET_TOKEN_INVALID,  PASSWORD_RESET_UNAVAILABLE,  CONSENT_REQUIRED,  APP_UPDATE_REQUIRED,  ACCOUNT_BLOCKED,  MAINTENANCE,  FEATURE_DISABLED,  PHONE_CODE_INVALID,  PHONE_CODE_EXPIRED,  PHONE_IN_USE,  SMS_UNAVAILABLE,  EMAIL_CODE_INVALID,  EMAIL_CODE_EXPIRED,  PREMIUM_REQUIRED,  WARDROBE_LIMIT_REACHED,  TRIAL_ALREADY_USED,  SUBSCRIPTION_ACTIVE,  PURCHASE_INVALID,  PURCHASE_IN_USE,  PAYMENT_UNAVAILABLE,  WARDROBE_TOO_SMALL,  AI_CONSENT_REQUIRED,  TELEGRAM_UNAVAILABLE,  TELEGRAM_SIGN_IN_EXPIRED,  TELEGRAM_PROOF_REQUIRED,  TELEGRAM_NOT_LINKED,  TELEGRAM_LINK_EXPIRED,  TELEGRAM_ALREADY_LINKED,  TELEGRAM_IN_USE,  TELEGRAM_LAST_SIGN_IN,  METHOD_PROOF_REQUIRED,  };

  @BuiltValueField(wireName: r'details')
  BuiltList<ErrorResponseDetailsInner>? get details;

  /// User-facing message in the request's language (uz, en or ru; Uzbek by default)
  @BuiltValueField(wireName: r'error')
  String get error;

  @BuiltValueField(wireName: r'requestId')
  String? get requestId;

  ErrorResponse._();

  factory ErrorResponse([void updates(ErrorResponseBuilder b)]) = _$ErrorResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ErrorResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ErrorResponse> get serializer => _$ErrorResponseSerializer();
}

class _$ErrorResponseSerializer implements PrimitiveSerializer<ErrorResponse> {
  @override
  final Iterable<Type> types = const [ErrorResponse, _$ErrorResponse];

  @override
  final String wireName = r'ErrorResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ErrorResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(ErrorResponseCodeEnum));
    if (object.details != null) {
      yield r'details';
      yield serializers.serialize(
        object.details,
        specifiedType: const FullType(BuiltList, [FullType(ErrorResponseDetailsInner)]),
      );
    }
    yield r'error';
    yield serializers.serialize(object.error, specifiedType: const FullType(String));
    if (object.requestId != null) {
      yield r'requestId';
      yield serializers.serialize(object.requestId, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(Serializers serializers, ErrorResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ErrorResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'code':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(ErrorResponseCodeEnum),
          ) as ErrorResponseCodeEnum;
          result.code = valueDes;
          break;
        case r'details':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(ErrorResponseDetailsInner)]),
          ) as BuiltList<ErrorResponseDetailsInner>;
          result.details.replace(valueDes);
          break;
        case r'error':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.error = valueDes;
          break;
        case r'requestId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.requestId = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ErrorResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ErrorResponseBuilder();
    final serializedList = (serialized as Iterable<Object?>).toList();
    final unhandled = <Object?>[];
    _deserializeProperties(
      serializers,
      serialized,
      specifiedType: specifiedType,
      serializedList: serializedList,
      unhandled: unhandled,
      result: result,
    );
    return result.build();
  }
}

class ErrorResponseCodeEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'BAD_REQUEST')
  static const ErrorResponseCodeEnum BAD_REQUEST = _$errorResponseCodeEnum_BAD_REQUEST;
  @BuiltValueEnumConst(wireName: r'VALIDATION_ERROR')
  static const ErrorResponseCodeEnum VALIDATION_ERROR = _$errorResponseCodeEnum_VALIDATION_ERROR;
  @BuiltValueEnumConst(wireName: r'UNAUTHORIZED')
  static const ErrorResponseCodeEnum UNAUTHORIZED = _$errorResponseCodeEnum_UNAUTHORIZED;
  @BuiltValueEnumConst(wireName: r'FORBIDDEN')
  static const ErrorResponseCodeEnum FORBIDDEN = _$errorResponseCodeEnum_FORBIDDEN;
  @BuiltValueEnumConst(wireName: r'NOT_FOUND')
  static const ErrorResponseCodeEnum NOT_FOUND = _$errorResponseCodeEnum_NOT_FOUND;
  @BuiltValueEnumConst(wireName: r'CONFLICT')
  static const ErrorResponseCodeEnum CONFLICT = _$errorResponseCodeEnum_CONFLICT;
  @BuiltValueEnumConst(wireName: r'PAYLOAD_TOO_LARGE')
  static const ErrorResponseCodeEnum PAYLOAD_TOO_LARGE = _$errorResponseCodeEnum_PAYLOAD_TOO_LARGE;
  @BuiltValueEnumConst(wireName: r'UNSUPPORTED_MEDIA_TYPE')
  static const ErrorResponseCodeEnum UNSUPPORTED_MEDIA_TYPE = _$errorResponseCodeEnum_UNSUPPORTED_MEDIA_TYPE;
  @BuiltValueEnumConst(wireName: r'INVALID_IMAGE')
  static const ErrorResponseCodeEnum INVALID_IMAGE = _$errorResponseCodeEnum_INVALID_IMAGE;
  @BuiltValueEnumConst(wireName: r'UNSUPPORTED_IMAGE_FORMAT')
  static const ErrorResponseCodeEnum UNSUPPORTED_IMAGE_FORMAT = _$errorResponseCodeEnum_UNSUPPORTED_IMAGE_FORMAT;
  @BuiltValueEnumConst(wireName: r'IMAGE_DIMENSIONS')
  static const ErrorResponseCodeEnum IMAGE_DIMENSIONS = _$errorResponseCodeEnum_IMAGE_DIMENSIONS;
  @BuiltValueEnumConst(wireName: r'IDEMPOTENCY_KEY_MISMATCH')
  static const ErrorResponseCodeEnum IDEMPOTENCY_KEY_MISMATCH = _$errorResponseCodeEnum_IDEMPOTENCY_KEY_MISMATCH;
  @BuiltValueEnumConst(wireName: r'IDEMPOTENCY_IN_PROGRESS')
  static const ErrorResponseCodeEnum IDEMPOTENCY_IN_PROGRESS = _$errorResponseCodeEnum_IDEMPOTENCY_IN_PROGRESS;
  @BuiltValueEnumConst(wireName: r'RATE_LIMITED')
  static const ErrorResponseCodeEnum RATE_LIMITED = _$errorResponseCodeEnum_RATE_LIMITED;
  @BuiltValueEnumConst(wireName: r'INTERNAL')
  static const ErrorResponseCodeEnum INTERNAL = _$errorResponseCodeEnum_INTERNAL;
  @BuiltValueEnumConst(wireName: r'INVALID_TOKEN')
  static const ErrorResponseCodeEnum INVALID_TOKEN = _$errorResponseCodeEnum_INVALID_TOKEN;
  @BuiltValueEnumConst(wireName: r'SESSION_EXPIRED')
  static const ErrorResponseCodeEnum SESSION_EXPIRED = _$errorResponseCodeEnum_SESSION_EXPIRED;
  @BuiltValueEnumConst(wireName: r'SESSION_REVOKED')
  static const ErrorResponseCodeEnum SESSION_REVOKED = _$errorResponseCodeEnum_SESSION_REVOKED;
  @BuiltValueEnumConst(wireName: r'REFRESH_REUSED')
  static const ErrorResponseCodeEnum REFRESH_REUSED = _$errorResponseCodeEnum_REFRESH_REUSED;
  @BuiltValueEnumConst(wireName: r'SESSION_RACE')
  static const ErrorResponseCodeEnum SESSION_RACE = _$errorResponseCodeEnum_SESSION_RACE;
  @BuiltValueEnumConst(wireName: r'CLIENT_MISMATCH')
  static const ErrorResponseCodeEnum CLIENT_MISMATCH = _$errorResponseCodeEnum_CLIENT_MISMATCH;
  @BuiltValueEnumConst(wireName: r'SESSION_BUSY')
  static const ErrorResponseCodeEnum SESSION_BUSY = _$errorResponseCodeEnum_SESSION_BUSY;
  @BuiltValueEnumConst(wireName: r'NOT_A_GARMENT')
  static const ErrorResponseCodeEnum NOT_A_GARMENT = _$errorResponseCodeEnum_NOT_A_GARMENT;
  @BuiltValueEnumConst(wireName: r'AI_QUOTA_EXCEEDED')
  static const ErrorResponseCodeEnum AI_QUOTA_EXCEEDED = _$errorResponseCodeEnum_AI_QUOTA_EXCEEDED;
  @BuiltValueEnumConst(wireName: r'AI_UNAVAILABLE')
  static const ErrorResponseCodeEnum AI_UNAVAILABLE = _$errorResponseCodeEnum_AI_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'PHOTO_QUALITY_TOO_LOW')
  static const ErrorResponseCodeEnum PHOTO_QUALITY_TOO_LOW = _$errorResponseCodeEnum_PHOTO_QUALITY_TOO_LOW;
  @BuiltValueEnumConst(wireName: r'SKIN_NOT_VISIBLE')
  static const ErrorResponseCodeEnum SKIN_NOT_VISIBLE = _$errorResponseCodeEnum_SKIN_NOT_VISIBLE;
  @BuiltValueEnumConst(wireName: r'ANALYSIS_UNAVAILABLE')
  static const ErrorResponseCodeEnum ANALYSIS_UNAVAILABLE = _$errorResponseCodeEnum_ANALYSIS_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'RESET_TOKEN_INVALID')
  static const ErrorResponseCodeEnum RESET_TOKEN_INVALID = _$errorResponseCodeEnum_RESET_TOKEN_INVALID;
  @BuiltValueEnumConst(wireName: r'PASSWORD_RESET_UNAVAILABLE')
  static const ErrorResponseCodeEnum PASSWORD_RESET_UNAVAILABLE = _$errorResponseCodeEnum_PASSWORD_RESET_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'CONSENT_REQUIRED')
  static const ErrorResponseCodeEnum CONSENT_REQUIRED = _$errorResponseCodeEnum_CONSENT_REQUIRED;
  @BuiltValueEnumConst(wireName: r'APP_UPDATE_REQUIRED')
  static const ErrorResponseCodeEnum APP_UPDATE_REQUIRED = _$errorResponseCodeEnum_APP_UPDATE_REQUIRED;
  @BuiltValueEnumConst(wireName: r'ACCOUNT_BLOCKED')
  static const ErrorResponseCodeEnum ACCOUNT_BLOCKED = _$errorResponseCodeEnum_ACCOUNT_BLOCKED;
  @BuiltValueEnumConst(wireName: r'MAINTENANCE')
  static const ErrorResponseCodeEnum MAINTENANCE = _$errorResponseCodeEnum_MAINTENANCE;
  @BuiltValueEnumConst(wireName: r'FEATURE_DISABLED')
  static const ErrorResponseCodeEnum FEATURE_DISABLED = _$errorResponseCodeEnum_FEATURE_DISABLED;
  @BuiltValueEnumConst(wireName: r'PHONE_CODE_INVALID')
  static const ErrorResponseCodeEnum PHONE_CODE_INVALID = _$errorResponseCodeEnum_PHONE_CODE_INVALID;
  @BuiltValueEnumConst(wireName: r'PHONE_CODE_EXPIRED')
  static const ErrorResponseCodeEnum PHONE_CODE_EXPIRED = _$errorResponseCodeEnum_PHONE_CODE_EXPIRED;
  @BuiltValueEnumConst(wireName: r'PHONE_IN_USE')
  static const ErrorResponseCodeEnum PHONE_IN_USE = _$errorResponseCodeEnum_PHONE_IN_USE;
  @BuiltValueEnumConst(wireName: r'SMS_UNAVAILABLE')
  static const ErrorResponseCodeEnum SMS_UNAVAILABLE = _$errorResponseCodeEnum_SMS_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'EMAIL_CODE_INVALID')
  static const ErrorResponseCodeEnum EMAIL_CODE_INVALID = _$errorResponseCodeEnum_EMAIL_CODE_INVALID;
  @BuiltValueEnumConst(wireName: r'EMAIL_CODE_EXPIRED')
  static const ErrorResponseCodeEnum EMAIL_CODE_EXPIRED = _$errorResponseCodeEnum_EMAIL_CODE_EXPIRED;
  @BuiltValueEnumConst(wireName: r'PREMIUM_REQUIRED')
  static const ErrorResponseCodeEnum PREMIUM_REQUIRED = _$errorResponseCodeEnum_PREMIUM_REQUIRED;
  @BuiltValueEnumConst(wireName: r'WARDROBE_LIMIT_REACHED')
  static const ErrorResponseCodeEnum WARDROBE_LIMIT_REACHED = _$errorResponseCodeEnum_WARDROBE_LIMIT_REACHED;
  @BuiltValueEnumConst(wireName: r'TRIAL_ALREADY_USED')
  static const ErrorResponseCodeEnum TRIAL_ALREADY_USED = _$errorResponseCodeEnum_TRIAL_ALREADY_USED;
  @BuiltValueEnumConst(wireName: r'SUBSCRIPTION_ACTIVE')
  static const ErrorResponseCodeEnum SUBSCRIPTION_ACTIVE = _$errorResponseCodeEnum_SUBSCRIPTION_ACTIVE;
  @BuiltValueEnumConst(wireName: r'PURCHASE_INVALID')
  static const ErrorResponseCodeEnum PURCHASE_INVALID = _$errorResponseCodeEnum_PURCHASE_INVALID;
  @BuiltValueEnumConst(wireName: r'PURCHASE_IN_USE')
  static const ErrorResponseCodeEnum PURCHASE_IN_USE = _$errorResponseCodeEnum_PURCHASE_IN_USE;
  @BuiltValueEnumConst(wireName: r'PAYMENT_UNAVAILABLE')
  static const ErrorResponseCodeEnum PAYMENT_UNAVAILABLE = _$errorResponseCodeEnum_PAYMENT_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'WARDROBE_TOO_SMALL')
  static const ErrorResponseCodeEnum WARDROBE_TOO_SMALL = _$errorResponseCodeEnum_WARDROBE_TOO_SMALL;
  @BuiltValueEnumConst(wireName: r'AI_CONSENT_REQUIRED')
  static const ErrorResponseCodeEnum AI_CONSENT_REQUIRED = _$errorResponseCodeEnum_AI_CONSENT_REQUIRED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_UNAVAILABLE')
  static const ErrorResponseCodeEnum TELEGRAM_UNAVAILABLE = _$errorResponseCodeEnum_TELEGRAM_UNAVAILABLE;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_SIGN_IN_EXPIRED')
  static const ErrorResponseCodeEnum TELEGRAM_SIGN_IN_EXPIRED = _$errorResponseCodeEnum_TELEGRAM_SIGN_IN_EXPIRED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_PROOF_REQUIRED')
  static const ErrorResponseCodeEnum TELEGRAM_PROOF_REQUIRED = _$errorResponseCodeEnum_TELEGRAM_PROOF_REQUIRED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_NOT_LINKED')
  static const ErrorResponseCodeEnum TELEGRAM_NOT_LINKED = _$errorResponseCodeEnum_TELEGRAM_NOT_LINKED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_LINK_EXPIRED')
  static const ErrorResponseCodeEnum TELEGRAM_LINK_EXPIRED = _$errorResponseCodeEnum_TELEGRAM_LINK_EXPIRED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_ALREADY_LINKED')
  static const ErrorResponseCodeEnum TELEGRAM_ALREADY_LINKED = _$errorResponseCodeEnum_TELEGRAM_ALREADY_LINKED;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_IN_USE')
  static const ErrorResponseCodeEnum TELEGRAM_IN_USE = _$errorResponseCodeEnum_TELEGRAM_IN_USE;
  @BuiltValueEnumConst(wireName: r'TELEGRAM_LAST_SIGN_IN')
  static const ErrorResponseCodeEnum TELEGRAM_LAST_SIGN_IN = _$errorResponseCodeEnum_TELEGRAM_LAST_SIGN_IN;
  @BuiltValueEnumConst(wireName: r'METHOD_PROOF_REQUIRED')
  static const ErrorResponseCodeEnum METHOD_PROOF_REQUIRED = _$errorResponseCodeEnum_METHOD_PROOF_REQUIRED;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const ErrorResponseCodeEnum unknownDefaultOpenApi = _$errorResponseCodeEnum_unknownDefaultOpenApi;

  static Serializer<ErrorResponseCodeEnum> get serializer => _$errorResponseCodeEnumSerializer;

  const ErrorResponseCodeEnum._(String name) : super(name);

  static BuiltSet<ErrorResponseCodeEnum> get values => _$errorResponseCodeEnumValues;
  static ErrorResponseCodeEnum valueOf(String name) => _$errorResponseCodeEnumValueOf(name);
}
