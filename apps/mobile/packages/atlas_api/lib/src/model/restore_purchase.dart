//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'restore_purchase.g.dart';

/// One purchase: productId and purchaseToken on Android, signedTransaction on iOS.
///
/// Properties:
/// * [productId]
/// * [purchaseToken]
/// * [signedTransaction]
@BuiltValue()
abstract class RestorePurchase implements Built<RestorePurchase, RestorePurchaseBuilder> {
  @BuiltValueField(wireName: r'productId')
  String? get productId;

  @BuiltValueField(wireName: r'purchaseToken')
  String? get purchaseToken;

  @BuiltValueField(wireName: r'signedTransaction')
  String? get signedTransaction;

  RestorePurchase._();

  factory RestorePurchase([void updates(RestorePurchaseBuilder b)]) = _$RestorePurchase;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(RestorePurchaseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<RestorePurchase> get serializer => _$RestorePurchaseSerializer();
}

class _$RestorePurchaseSerializer implements PrimitiveSerializer<RestorePurchase> {
  @override
  final Iterable<Type> types = const [RestorePurchase, _$RestorePurchase];

  @override
  final String wireName = r'RestorePurchase';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    RestorePurchase object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    if (object.productId != null) {
      yield r'productId';
      yield serializers.serialize(object.productId, specifiedType: const FullType(String));
    }
    if (object.purchaseToken != null) {
      yield r'purchaseToken';
      yield serializers.serialize(object.purchaseToken, specifiedType: const FullType(String));
    }
    if (object.signedTransaction != null) {
      yield r'signedTransaction';
      yield serializers.serialize(object.signedTransaction, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(Serializers serializers, RestorePurchase object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required RestorePurchaseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'productId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.productId = valueDes;
          break;
        case r'purchaseToken':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.purchaseToken = valueDes;
          break;
        case r'signedTransaction':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.signedTransaction = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  RestorePurchase deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = RestorePurchaseBuilder();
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
