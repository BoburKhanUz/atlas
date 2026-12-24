//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/purchase_check.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'purchase_check_response.g.dart';

/// PurchaseCheckResponse
///
/// Properties:
/// * [check]
@BuiltValue()
abstract class PurchaseCheckResponse implements Built<PurchaseCheckResponse, PurchaseCheckResponseBuilder> {
  @BuiltValueField(wireName: r'check')
  PurchaseCheck get check;

  PurchaseCheckResponse._();

  factory PurchaseCheckResponse([void updates(PurchaseCheckResponseBuilder b)]) = _$PurchaseCheckResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PurchaseCheckResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PurchaseCheckResponse> get serializer => _$PurchaseCheckResponseSerializer();
}

class _$PurchaseCheckResponseSerializer implements PrimitiveSerializer<PurchaseCheckResponse> {
  @override
  final Iterable<Type> types = const [PurchaseCheckResponse, _$PurchaseCheckResponse];

  @override
  final String wireName = r'PurchaseCheckResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PurchaseCheckResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'check';
    yield serializers.serialize(object.check, specifiedType: const FullType(PurchaseCheck));
  }

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PurchaseCheckResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'check':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(PurchaseCheck)) as PurchaseCheck;
          result.check.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PurchaseCheckResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PurchaseCheckResponseBuilder();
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
