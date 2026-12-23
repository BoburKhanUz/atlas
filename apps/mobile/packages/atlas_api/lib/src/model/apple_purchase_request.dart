//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'apple_purchase_request.g.dart';

/// ApplePurchaseRequest
///
/// Properties:
/// * [signedTransaction] - StoreKit 2's jwsRepresentation of the transaction.
@BuiltValue()
abstract class ApplePurchaseRequest implements Built<ApplePurchaseRequest, ApplePurchaseRequestBuilder> {
  /// StoreKit 2's jwsRepresentation of the transaction.
  @BuiltValueField(wireName: r'signedTransaction')
  String get signedTransaction;

  ApplePurchaseRequest._();

  factory ApplePurchaseRequest([void updates(ApplePurchaseRequestBuilder b)]) = _$ApplePurchaseRequest;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ApplePurchaseRequestBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ApplePurchaseRequest> get serializer => _$ApplePurchaseRequestSerializer();
}

class _$ApplePurchaseRequestSerializer implements PrimitiveSerializer<ApplePurchaseRequest> {
  @override
  final Iterable<Type> types = const [ApplePurchaseRequest, _$ApplePurchaseRequest];

  @override
  final String wireName = r'ApplePurchaseRequest';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ApplePurchaseRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'signedTransaction';
    yield serializers.serialize(object.signedTransaction, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    ApplePurchaseRequest object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ApplePurchaseRequestBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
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
  ApplePurchaseRequest deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ApplePurchaseRequestBuilder();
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
