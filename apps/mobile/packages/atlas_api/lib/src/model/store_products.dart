//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/store_plan_ids.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'store_products.g.dart';

/// The store products the app sells Premium as (set up in the stores' consoles with these ids).
///
/// Properties:
/// * [googlePlaySubscriptionId]
/// * [googlePlayBasePlans]
/// * [appStoreProductIds]
@BuiltValue()
abstract class StoreProducts implements Built<StoreProducts, StoreProductsBuilder> {
  @BuiltValueField(wireName: r'googlePlaySubscriptionId')
  String get googlePlaySubscriptionId;

  @BuiltValueField(wireName: r'googlePlayBasePlans')
  StorePlanIds get googlePlayBasePlans;

  @BuiltValueField(wireName: r'appStoreProductIds')
  StorePlanIds get appStoreProductIds;

  StoreProducts._();

  factory StoreProducts([void updates(StoreProductsBuilder b)]) = _$StoreProducts;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StoreProductsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StoreProducts> get serializer => _$StoreProductsSerializer();
}

class _$StoreProductsSerializer implements PrimitiveSerializer<StoreProducts> {
  @override
  final Iterable<Type> types = const [StoreProducts, _$StoreProducts];

  @override
  final String wireName = r'StoreProducts';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StoreProducts object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'googlePlaySubscriptionId';
    yield serializers.serialize(object.googlePlaySubscriptionId, specifiedType: const FullType(String));
    yield r'googlePlayBasePlans';
    yield serializers.serialize(object.googlePlayBasePlans, specifiedType: const FullType(StorePlanIds));
    yield r'appStoreProductIds';
    yield serializers.serialize(object.appStoreProductIds, specifiedType: const FullType(StorePlanIds));
  }

  @override
  Object serialize(Serializers serializers, StoreProducts object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StoreProductsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'googlePlaySubscriptionId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.googlePlaySubscriptionId = valueDes;
          break;
        case r'googlePlayBasePlans':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(StorePlanIds)) as StorePlanIds;
          result.googlePlayBasePlans.replace(valueDes);
          break;
        case r'appStoreProductIds':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(StorePlanIds)) as StorePlanIds;
          result.appStoreProductIds.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StoreProducts deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StoreProductsBuilder();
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
