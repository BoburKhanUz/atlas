//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/restore_purchase.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'restore_purchases_request.g.dart';

/// RestorePurchasesRequest
///
/// Properties:
/// * [platform]
/// * [purchases]
@BuiltValue()
abstract class RestorePurchasesRequest implements Built<RestorePurchasesRequest, RestorePurchasesRequestBuilder> {
  @BuiltValueField(wireName: r'platform')
  RestorePurchasesRequestPlatformEnum get platform;
  // enum platformEnum {  android,  ios,  };

  @BuiltValueField(wireName: r'purchases')
  BuiltList<RestorePurchase> get purchases;

  RestorePurchasesRequest._();

  factory RestorePurchasesRequest([void updates(RestorePurchasesRequestBuilder b)]) = _$RestorePurchasesRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RestorePurchasesRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RestorePurchasesRequest> get serializer => _$RestorePurchasesRequestSerializer();
}

class _$RestorePurchasesRequestSerializer implements PrimitiveSerializer<RestorePurchasesRequest> {
  @override
  final Iterable<Type> types = const [RestorePurchasesRequest, _$RestorePurchasesRequest];

  @override
  final String wireName = r'RestorePurchasesRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RestorePurchasesRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'platform';
    yield serializers.serialize(object.platform, specifiedType: const FullType(RestorePurchasesRequestPlatformEnum));
    yield r'purchases';
    yield serializers.serialize(
      object.purchases,
      specifiedType: const FullType(BuiltList, [FullType(RestorePurchase)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    RestorePurchasesRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RestorePurchasesRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'platform':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(RestorePurchasesRequestPlatformEnum),
          ) as RestorePurchasesRequestPlatformEnum;
          result.platform = valueDes;
          break;
        case r'purchases':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(RestorePurchase)]),
          ) as BuiltList<RestorePurchase>;
          result.purchases.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RestorePurchasesRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RestorePurchasesRequestBuilder();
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

class RestorePurchasesRequestPlatformEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'android')
  static const RestorePurchasesRequestPlatformEnum android = _$restorePurchasesRequestPlatformEnum_android;
  @BuiltValueEnumConst(wireName: r'ios')
  static const RestorePurchasesRequestPlatformEnum ios = _$restorePurchasesRequestPlatformEnum_ios;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const RestorePurchasesRequestPlatformEnum unknownDefaultOpenApi =
      _$restorePurchasesRequestPlatformEnum_unknownDefaultOpenApi;

  static Serializer<RestorePurchasesRequestPlatformEnum> get serializer =>
      _$restorePurchasesRequestPlatformEnumSerializer;

  const RestorePurchasesRequestPlatformEnum._(String name) : super(name);

  static BuiltSet<RestorePurchasesRequestPlatformEnum> get values => _$restorePurchasesRequestPlatformEnumValues;
  static RestorePurchasesRequestPlatformEnum valueOf(String name) => _$restorePurchasesRequestPlatformEnumValueOf(name);
}
