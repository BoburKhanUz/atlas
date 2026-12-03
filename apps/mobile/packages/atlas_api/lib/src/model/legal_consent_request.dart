//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'legal_consent_request.g.dart';

/// LegalConsentRequest
///
/// Properties:
/// * [acceptedLegalVersion] - The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
/// * [ageConfirmed] - Deprecated: the former \"I am 18 or older\" box, still sent (true) by app versions released before 2026-12-03. When sent it must be a boolean. The request must carry `guardianConsent: true` or `ageConfirmed: true`; otherwise VALIDATION_ERROR on field `guardianConsent`.
/// * [guardianConsent] - The consent box (since 2026-12-03): the user accepts the terms of use and the privacy policy and, if under 18, a parent or guardian agrees. When sent it must be true. The request must carry `guardianConsent: true` or `ageConfirmed: true`; otherwise VALIDATION_ERROR on field `guardianConsent`.
@BuiltValue()
abstract class LegalConsentRequest implements Built<LegalConsentRequest, LegalConsentRequestBuilder> {
  /// The `version` from GET /api/v1/legal that the user accepted; it must be the current one.
  @BuiltValueField(wireName: r'acceptedLegalVersion')
  String get acceptedLegalVersion;

  /// Deprecated: the former \"I am 18 or older\" box, still sent (true) by app versions released before 2026-12-03. When sent it must be a boolean. The request must carry `guardianConsent: true` or `ageConfirmed: true`; otherwise VALIDATION_ERROR on field `guardianConsent`.
  @Deprecated('ageConfirmed has been deprecated')
  @BuiltValueField(wireName: r'ageConfirmed')
  bool? get ageConfirmed;

  /// The consent box (since 2026-12-03): the user accepts the terms of use and the privacy policy and, if under 18, a parent or guardian agrees. When sent it must be true. The request must carry `guardianConsent: true` or `ageConfirmed: true`; otherwise VALIDATION_ERROR on field `guardianConsent`.
  @BuiltValueField(wireName: r'guardianConsent')
  bool? get guardianConsent;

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
