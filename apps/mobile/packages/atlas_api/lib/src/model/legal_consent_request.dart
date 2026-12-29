//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/date.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'legal_consent_request.g.dart';

/// LegalConsentRequest
///
/// Properties:
/// * [acceptedLegalVersion] - The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
/// * [ageConfirmed] - The consent box (owner decision 2026-12-28): the user accepts the terms of use and the privacy policy and is 18 or older. When sent it must be a boolean. The request must carry `ageConfirmed: true` or, from an app released before, `guardianConsent: true`; otherwise VALIDATION_ERROR on field `ageConfirmed`.
/// * [guardianConsent] - Deprecated: the consent box of the apps released from 2026-12-03 to 2026-12-28, which also covered a guardian's agreement for someone under 18. It opens nothing for a minor any more: the birth date decides. When sent it must be true.
/// * [aiProcessingConsent] - Whether the user also agrees that their data is processed by the AI service (consent `ai_processing`, docs/plan/A1-adults-and-consents.md). Optional and never a condition: false or absent gives no consent and withdraws none.
/// * [crossBorderConsent] - Whether the user also agrees that the data the AI service needs is transferred abroad (consent `cross_border`). Optional and never a condition: false or absent gives no consent and withdraws none.
/// * [birthDate] - The birth date, YYYY-MM-DD, of an account that has none (`ageStatus` is `missing` in GET /api/v1/auth/me): required then. An account that has one keeps it: the same date is accepted (a repeated request), another is refused on field `birthDate`, and so is any request of an account whose date is of someone under 18. Judged as at registration: a real calendar date from 1900-01-01 to today in Tashkent (UTC+5); refused on field `birthDate`: \"Tug‘ilgan sana noto‘g‘ri.\" A real date of someone under 18 that day in Tashkent (the age goes up on the month and day of birth; 29 February counts as 1 March in a year without one) is refused on field `birthDate`: \"Lookly’dan 18 yoshdan boshlab foydalanish mumkin.\" Never sent to an AI provider.
@BuiltValue()
abstract class LegalConsentRequest implements Built<LegalConsentRequest, LegalConsentRequestBuilder> {
  /// The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
  @BuiltValueField(wireName: r'acceptedLegalVersion')
  String get acceptedLegalVersion;

  /// The consent box (owner decision 2026-12-28): the user accepts the terms of use and the privacy policy and is 18 or older. When sent it must be a boolean. The request must carry `ageConfirmed: true` or, from an app released before, `guardianConsent: true`; otherwise VALIDATION_ERROR on field `ageConfirmed`.
  @BuiltValueField(wireName: r'ageConfirmed')
  bool? get ageConfirmed;

  /// Deprecated: the consent box of the apps released from 2026-12-03 to 2026-12-28, which also covered a guardian's agreement for someone under 18. It opens nothing for a minor any more: the birth date decides. When sent it must be true.
  @Deprecated('guardianConsent has been deprecated')
  @BuiltValueField(wireName: r'guardianConsent')
  bool? get guardianConsent;

  /// Whether the user also agrees that their data is processed by the AI service (consent `ai_processing`, docs/plan/A1-adults-and-consents.md). Optional and never a condition: false or absent gives no consent and withdraws none.
  @BuiltValueField(wireName: r'aiProcessingConsent')
  bool? get aiProcessingConsent;

  /// Whether the user also agrees that the data the AI service needs is transferred abroad (consent `cross_border`). Optional and never a condition: false or absent gives no consent and withdraws none.
  @BuiltValueField(wireName: r'crossBorderConsent')
  bool? get crossBorderConsent;

  /// The birth date, YYYY-MM-DD, of an account that has none (`ageStatus` is `missing` in GET /api/v1/auth/me): required then. An account that has one keeps it: the same date is accepted (a repeated request), another is refused on field `birthDate`, and so is any request of an account whose date is of someone under 18. Judged as at registration: a real calendar date from 1900-01-01 to today in Tashkent (UTC+5); refused on field `birthDate`: \"Tug‘ilgan sana noto‘g‘ri.\" A real date of someone under 18 that day in Tashkent (the age goes up on the month and day of birth; 29 February counts as 1 March in a year without one) is refused on field `birthDate`: \"Lookly’dan 18 yoshdan boshlab foydalanish mumkin.\" Never sent to an AI provider.
  @BuiltValueField(wireName: r'birthDate')
  Date? get birthDate;

  LegalConsentRequest._();

  factory LegalConsentRequest([void updates(LegalConsentRequestBuilder b)]) = _$LegalConsentRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(LegalConsentRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<LegalConsentRequest> get serializer => _$LegalConsentRequestSerializer();
}

class _$LegalConsentRequestSerializer implements PrimitiveSerializer<LegalConsentRequest> {
  @override
  final Iterable<Type> types = const [LegalConsentRequest, _$LegalConsentRequest];

  @override
  final String wireName = r'LegalConsentRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    LegalConsentRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'acceptedLegalVersion';
    yield serializers.serialize(object.acceptedLegalVersion, specifiedType: const FullType(String));
    if (object.ageConfirmed != null) {
      yield r'ageConfirmed';
      yield serializers.serialize(object.ageConfirmed, specifiedType: const FullType(bool));
    }
    if (object.guardianConsent != null) {
      yield r'guardianConsent';
      yield serializers.serialize(object.guardianConsent, specifiedType: const FullType(bool));
    }
    if (object.aiProcessingConsent != null) {
      yield r'aiProcessingConsent';
      yield serializers.serialize(object.aiProcessingConsent, specifiedType: const FullType(bool));
    }
    if (object.crossBorderConsent != null) {
      yield r'crossBorderConsent';
      yield serializers.serialize(object.crossBorderConsent, specifiedType: const FullType(bool));
    }
    if (object.birthDate != null) {
      yield r'birthDate';
      yield serializers.serialize(object.birthDate, specifiedType: const FullType(Date));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    LegalConsentRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required LegalConsentRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'acceptedLegalVersion':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.acceptedLegalVersion = valueDes;
          break;
        case r'ageConfirmed':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.ageConfirmed = valueDes;
          break;
        case r'guardianConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.guardianConsent = valueDes;
          break;
        case r'aiProcessingConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.aiProcessingConsent = valueDes;
          break;
        case r'crossBorderConsent':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.crossBorderConsent = valueDes;
          break;
        case r'birthDate':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(Date)) as Date;
          result.birthDate = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  LegalConsentRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = LegalConsentRequestBuilder();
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
