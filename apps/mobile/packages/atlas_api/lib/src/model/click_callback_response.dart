//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'click_callback_response.g.dart';

/// Always HTTP 200. error: 0 success, -1 sign check failed, -2 incorrect amount, -3 action not found, -4 already paid, -5 order not found, -6 transaction not found, -7 failed to update the order, -8 error in the request, -9 transaction cancelled.
///
/// Properties:
/// * [clickTransId]
/// * [merchantTransId]
/// * [merchantPrepareId]
/// * [merchantConfirmId]
/// * [error]
/// * [errorNote]
@BuiltValue()
abstract class ClickCallbackResponse implements Built<ClickCallbackResponse, ClickCallbackResponseBuilder> {
  @BuiltValueField(wireName: r'click_trans_id')
  int get clickTransId;

  @BuiltValueField(wireName: r'merchant_trans_id')
  String get merchantTransId;

  @BuiltValueField(wireName: r'merchant_prepare_id')
  int? get merchantPrepareId;

  @BuiltValueField(wireName: r'merchant_confirm_id')
  int? get merchantConfirmId;

  @BuiltValueField(wireName: r'error')
  int get error;

  @BuiltValueField(wireName: r'error_note')
  String get errorNote;

  ClickCallbackResponse._();

  factory ClickCallbackResponse([void updates(ClickCallbackResponseBuilder b)]) = _$ClickCallbackResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(ClickCallbackResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<ClickCallbackResponse> get serializer => _$ClickCallbackResponseSerializer();
}

class _$ClickCallbackResponseSerializer implements PrimitiveSerializer<ClickCallbackResponse> {
  @override
  final Iterable<Type> types = const [ClickCallbackResponse, _$ClickCallbackResponse];

  @override
  final String wireName = r'ClickCallbackResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    ClickCallbackResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'click_trans_id';
    yield serializers.serialize(object.clickTransId, specifiedType: const FullType(int));
    yield r'merchant_trans_id';
    yield serializers.serialize(object.merchantTransId, specifiedType: const FullType(String));
    if (object.merchantPrepareId != null) {
      yield r'merchant_prepare_id';
      yield serializers.serialize(object.merchantPrepareId, specifiedType: const FullType(int));
    }
    if (object.merchantConfirmId != null) {
      yield r'merchant_confirm_id';
      yield serializers.serialize(object.merchantConfirmId, specifiedType: const FullType(int));
    }
    yield r'error';
    yield serializers.serialize(object.error, specifiedType: const FullType(int));
    yield r'error_note';
    yield serializers.serialize(object.errorNote, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    ClickCallbackResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required ClickCallbackResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'click_trans_id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.clickTransId = valueDes;
          break;
        case r'merchant_trans_id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.merchantTransId = valueDes;
          break;
        case r'merchant_prepare_id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.merchantPrepareId = valueDes;
          break;
        case r'merchant_confirm_id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.merchantConfirmId = valueDes;
          break;
        case r'error':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.error = valueDes;
          break;
        case r'error_note':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.errorNote = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  ClickCallbackResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = ClickCallbackResponseBuilder();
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
