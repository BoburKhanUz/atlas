//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/payme_response_error_message.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payme_response_error.g.dart';

/// PaymeResponseError
///
/// Properties:
/// * [code]
/// * [message]
/// * [data]
@BuiltValue()
abstract class PaymeResponseError implements Built<PaymeResponseError, PaymeResponseErrorBuilder> {
  @BuiltValueField(wireName: r'code')
  int get code;

  @BuiltValueField(wireName: r'message')
  PaymeResponseErrorMessage get message;

  @BuiltValueField(wireName: r'data')
  String? get data;

  PaymeResponseError._();

  factory PaymeResponseError([void updates(PaymeResponseErrorBuilder b)]) = _$PaymeResponseError;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymeResponseErrorBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymeResponseError> get serializer => _$PaymeResponseErrorSerializer();
}

class _$PaymeResponseErrorSerializer implements PrimitiveSerializer<PaymeResponseError> {
  @override
  final Iterable<Type> types = const [PaymeResponseError, _$PaymeResponseError];

  @override
  final String wireName = r'PaymeResponseError';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymeResponseError object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(int));
    yield r'message';
    yield serializers.serialize(object.message, specifiedType: const FullType(PaymeResponseErrorMessage));
    if (object.data != null) {
      yield r'data';
      yield serializers.serialize(object.data, specifiedType: const FullType(String));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PaymeResponseError object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymeResponseErrorBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'code':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.code = valueDes;
          break;
        case r'message':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(PaymeResponseErrorMessage),
          ) as PaymeResponseErrorMessage;
          result.message.replace(valueDes);
          break;
        case r'data':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.data = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymeResponseError deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymeResponseErrorBuilder();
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
