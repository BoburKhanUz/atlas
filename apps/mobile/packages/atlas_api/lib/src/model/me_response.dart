//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/me_user.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'me_response.g.dart';

/// MeResponse
///
/// Properties:
/// * [consentRequired] - The user must pass the consent step (POST /api/v1/legal/consent) before using the app: the legal texts changed, or the account has no birth date or one of someone under 18 (`ageStatus`)
/// * [ageStatus] - What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
/// * [user]
@BuiltValue()
abstract class MeResponse implements Built<MeResponse, MeResponseBuilder> {
  /// The user must pass the consent step (POST /api/v1/legal/consent) before using the app: the legal texts changed, or the account has no birth date or one of someone under 18 (`ageStatus`)
  @BuiltValueField(wireName: r'consentRequired')
  bool get consentRequired;

  /// What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
  @BuiltValueField(wireName: r'ageStatus')
  MeResponseAgeStatusEnum? get ageStatus;
  // enum ageStatusEnum {  ok,  missing,  under_age,  };

  @BuiltValueField(wireName: r'user')
  MeUser get user;

  MeResponse._();

  factory MeResponse([void updates(MeResponseBuilder b)]) = _$MeResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(MeResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<MeResponse> get serializer => _$MeResponseSerializer();
}

class _$MeResponseSerializer implements PrimitiveSerializer<MeResponse> {
  @override
  final Iterable<Type> types = const [MeResponse, _$MeResponse];

  @override
  final String wireName = r'MeResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    MeResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'consentRequired';
    yield serializers.serialize(object.consentRequired, specifiedType: const FullType(bool));
    if (object.ageStatus != null) {
      yield r'ageStatus';
      yield serializers.serialize(object.ageStatus, specifiedType: const FullType(MeResponseAgeStatusEnum));
    }
    yield r'user';
    yield serializers.serialize(object.user, specifiedType: const FullType(MeUser));
  }

  @override
  Object serialize(Serializers serializers, MeResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required MeResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'consentRequired':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.consentRequired = valueDes;
          break;
        case r'ageStatus':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(MeResponseAgeStatusEnum),
          ) as MeResponseAgeStatusEnum;
          result.ageStatus = valueDes;
          break;
        case r'user':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(MeUser)) as MeUser;
          result.user.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  MeResponse deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = MeResponseBuilder();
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

class MeResponseAgeStatusEnum extends EnumClass {
  /// What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
  @BuiltValueEnumConst(wireName: r'ok')
  static const MeResponseAgeStatusEnum ok = _$meResponseAgeStatusEnum_ok;

  /// What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
  @BuiltValueEnumConst(wireName: r'missing')
  static const MeResponseAgeStatusEnum missing = _$meResponseAgeStatusEnum_missing;

  /// What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
  @BuiltValueEnumConst(wireName: r'under_age')
  static const MeResponseAgeStatusEnum underAge = _$meResponseAgeStatusEnum_underAge;

  /// What the account's birth date says (18 and older only, owner decision 2026-12-28). ok: an adult's. missing: none is stored; POST /api/v1/legal/consent takes it. under_age: of someone under 18; the account cannot be used, only signed out of or deleted. Sent by every server since 2026-12-28; absent from an older one.
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const MeResponseAgeStatusEnum unknownDefaultOpenApi = _$meResponseAgeStatusEnum_unknownDefaultOpenApi;

  static Serializer<MeResponseAgeStatusEnum> get serializer => _$meResponseAgeStatusEnumSerializer;

  const MeResponseAgeStatusEnum._(String name) : super(name);

  static BuiltSet<MeResponseAgeStatusEnum> get values => _$meResponseAgeStatusEnumValues;
  static MeResponseAgeStatusEnum valueOf(String name) => _$meResponseAgeStatusEnumValueOf(name);
}
