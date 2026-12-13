//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/stylist_reply_state.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_user_message.g.dart';

/// StylistUserMessage
///
/// Properties:
/// * [id]
/// * [content]
/// * [createdAt] - ISO 8601, UTC
/// * [replyState]
@BuiltValue()
abstract class StylistUserMessage implements Built<StylistUserMessage, StylistUserMessageBuilder> {
  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'content')
  String get content;

  /// ISO 8601, UTC
  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'replyState')
  StylistReplyState get replyState;
  // enum replyStateEnum {  answering,  answered,  failed,  };

  StylistUserMessage._();

  factory StylistUserMessage([void updates(StylistUserMessageBuilder b)]) = _$StylistUserMessage;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistUserMessageBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistUserMessage> get serializer => _$StylistUserMessageSerializer();
}

class _$StylistUserMessageSerializer implements PrimitiveSerializer<StylistUserMessage> {
  @override
  final Iterable<Type> types = const [StylistUserMessage, _$StylistUserMessage];

  @override
  final String wireName = r'StylistUserMessage';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistUserMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'content';
    yield serializers.serialize(object.content, specifiedType: const FullType(String));
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'replyState';
    yield serializers.serialize(object.replyState, specifiedType: const FullType(StylistReplyState));
  }

  @override
  Object serialize(
    Serializers serializers,
    StylistUserMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistUserMessageBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'content':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.content = valueDes;
          break;
        case r'createdAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'replyState':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(StylistReplyState)) as StylistReplyState;
          result.replyState = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistUserMessage deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StylistUserMessageBuilder();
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
