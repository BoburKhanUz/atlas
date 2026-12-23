//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/payment_order.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'checkout_response.g.dart';

/// CheckoutResponse
///
/// Properties:
/// * [order]
/// * [paymentUrl] - Click's or Payme's checkout page; the website sends the browser there.
@BuiltValue()
abstract class CheckoutResponse implements Built<CheckoutResponse, CheckoutResponseBuilder> {
  @BuiltValueField(wireName: r'order')
  PaymentOrder get order;

  /// Click's or Payme's checkout page; the website sends the browser there.
  @BuiltValueField(wireName: r'paymentUrl')
  String get paymentUrl;

  CheckoutResponse._();

  factory CheckoutResponse([void updates(CheckoutResponseBuilder b)]) = _$CheckoutResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(CheckoutResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<CheckoutResponse> get serializer => _$CheckoutResponseSerializer();
}

class _$CheckoutResponseSerializer implements PrimitiveSerializer<CheckoutResponse> {
  @override
  final Iterable<Type> types = const [CheckoutResponse, _$CheckoutResponse];

  @override
  final String wireName = r'CheckoutResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    CheckoutResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'order';
    yield serializers.serialize(object.order, specifiedType: const FullType(PaymentOrder));
    yield r'paymentUrl';
    yield serializers.serialize(object.paymentUrl, specifiedType: const FullType(String));
  }

  @override
  Object serialize(Serializers serializers, CheckoutResponse object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required CheckoutResponseBuilder result,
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
        case r'paymentUrl':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.paymentUrl = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  CheckoutResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = CheckoutResponseBuilder();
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
