//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'google_purchase_request.g.dart';

/// GooglePurchaseRequest
///
/// Properties:
/// * [productId] - The subscription's product id (storeProducts.googlePlaySubscriptionId).
/// * [purchaseToken]
@BuiltValue()
abstract class GooglePurchaseRequest implements Built<GooglePurchaseRequest, GooglePurchaseRequestBuilder> {
  /// The subscription's product id (storeProducts.googlePlaySubscriptionId).
  @BuiltValueField(wireName: r'productId')
  String get productId;

  @BuiltValueField(wireName: r'purchaseToken')
  String get purchaseToken;

  GooglePurchaseRequest._();

  factory GooglePurchaseRequest([void updates(GooglePurchaseRequestBuilder b)]) = _$GooglePurchaseRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(GooglePurchaseRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<GooglePurchaseRequest> get serializer => _$GooglePurchaseRequestSerializer();
}

class _$GooglePurchaseRequestSerializer implements PrimitiveSerializer<GooglePurchaseRequest> {
  @override
  final Iterable<Type> types = const [GooglePurchaseRequest, _$GooglePurchaseRequest];

  @override
  final String wireName = r'GooglePurchaseRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    GooglePurchaseRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'productId';
    yield serializers.serialize(object.productId, specifiedType: const FullType(String));
    yield r'purchaseToken';
    yield serializers.serialize(object.purchaseToken, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    GooglePurchaseRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required GooglePurchaseRequestBuilder result,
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
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  GooglePurchaseRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = GooglePurchaseRequestBuilder();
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
