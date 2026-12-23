//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/payment_order.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payment_order_response.g.dart';

/// PaymentOrderResponse
///
/// Properties:
/// * [order]
@BuiltValue()
abstract class PaymentOrderResponse implements Built<PaymentOrderResponse, PaymentOrderResponseBuilder> {
  @BuiltValueField(wireName: r'order')
  PaymentOrder get order;

  PaymentOrderResponse._();

  factory PaymentOrderResponse([void updates(PaymentOrderResponseBuilder b)]) = _$PaymentOrderResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymentOrderResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymentOrderResponse> get serializer => _$PaymentOrderResponseSerializer();
}

class _$PaymentOrderResponseSerializer implements PrimitiveSerializer<PaymentOrderResponse> {
  @override
  final Iterable<Type> types = const [PaymentOrderResponse, _$PaymentOrderResponse];

  @override
  final String wireName = r'PaymentOrderResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymentOrderResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'order';
    yield serializers.serialize(object.order, specifiedType: const FullType(PaymentOrder));
  }

  @override
  Object serialize(
    Serializers serializers,
    PaymentOrderResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymentOrderResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'order':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(PaymentOrder)) as PaymentOrder;
          result.order.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymentOrderResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymentOrderResponseBuilder();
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
