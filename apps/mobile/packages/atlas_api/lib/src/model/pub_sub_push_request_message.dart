//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/json_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'pub_sub_push_request_message.g.dart';

/// PubSubPushRequestMessage
///
/// Properties:
/// * [data]
/// * [messageId]
/// * [publishTime]
/// * [attributes]
@BuiltValue()
abstract class PubSubPushRequestMessage implements Built<PubSubPushRequestMessage, PubSubPushRequestMessageBuilder> {
  @BuiltValueField(wireName: r'data')
  String get data;

  @BuiltValueField(wireName: r'messageId')
  String? get messageId;

  @BuiltValueField(wireName: r'publishTime')
  String? get publishTime;

  @BuiltValueField(wireName: r'attributes')
  JsonObject? get attributes;

  PubSubPushRequestMessage._();

  factory PubSubPushRequestMessage([void updates(PubSubPushRequestMessageBuilder b)]) = _$PubSubPushRequestMessage;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(PubSubPushRequestMessageBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<PubSubPushRequestMessage> get serializer => _$PubSubPushRequestMessageSerializer();
}

class _$PubSubPushRequestMessageSerializer implements PrimitiveSerializer<PubSubPushRequestMessage> {
  @override
  final Iterable<Type> types = const [PubSubPushRequestMessage, _$PubSubPushRequestMessage];

  @override
  final String wireName = r'PubSubPushRequestMessage';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    PubSubPushRequestMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'data';
    yield serializers.serialize(object.data, specifiedType: const FullType(String));
    if (object.messageId != null) {
      yield r'messageId';
      yield serializers.serialize(object.messageId, specifiedType: const FullType(String));
    }
    if (object.publishTime != null) {
      yield r'publishTime';
      yield serializers.serialize(object.publishTime, specifiedType: const FullType(String));
    }
    if (object.attributes != null) {
      yield r'attributes';
      yield serializers.serialize(object.attributes, specifiedType: const FullType(JsonObject));
    }
  }

  @override
  Object serialize(
    Serializers serializers,
    PubSubPushRequestMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required PubSubPushRequestMessageBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'data':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.data = valueDes;
          break;
        case r'messageId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.messageId = valueDes;
          break;
        case r'publishTime':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.publishTime = valueDes;
          break;
        case r'attributes':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(JsonObject)) as JsonObject;
          result.attributes = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  PubSubPushRequestMessage deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = PubSubPushRequestMessageBuilder();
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
