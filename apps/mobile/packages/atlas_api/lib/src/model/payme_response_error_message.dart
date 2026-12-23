//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'payme_response_error_message.g.dart';

/// PaymeResponseErrorMessage
///
/// Properties:
/// * [ru]
/// * [uz]
/// * [en]
@BuiltValue()
abstract class PaymeResponseErrorMessage implements Built<PaymeResponseErrorMessage, PaymeResponseErrorMessageBuilder> {
  @BuiltValueField(wireName: r'ru')
  String get ru;

  @BuiltValueField(wireName: r'uz')
  String get uz;

  @BuiltValueField(wireName: r'en')
  String get en;

  PaymeResponseErrorMessage._();

  factory PaymeResponseErrorMessage([void updates(PaymeResponseErrorMessageBuilder b)]) = _$PaymeResponseErrorMessage;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PaymeResponseErrorMessageBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PaymeResponseErrorMessage> get serializer => _$PaymeResponseErrorMessageSerializer();
}

class _$PaymeResponseErrorMessageSerializer implements PrimitiveSerializer<PaymeResponseErrorMessage> {
  @override
  final Iterable<Type> types = const [PaymeResponseErrorMessage, _$PaymeResponseErrorMessage];

  @override
  final String wireName = r'PaymeResponseErrorMessage';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PaymeResponseErrorMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'ru';
    yield serializers.serialize(object.ru, specifiedType: const FullType(String));
    yield r'uz';
    yield serializers.serialize(object.uz, specifiedType: const FullType(String));
    yield r'en';
    yield serializers.serialize(object.en, specifiedType: const FullType(String));
  }

  @override
  Object serialize(
    Serializers serializers,
    PaymeResponseErrorMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PaymeResponseErrorMessageBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'ru':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.ru = valueDes;
          break;
        case r'uz':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.uz = valueDes;
          break;
        case r'en':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.en = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PaymeResponseErrorMessage deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PaymeResponseErrorMessageBuilder();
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
