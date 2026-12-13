//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/stylist_user_message.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_message_response.g.dart';

/// StylistMessageResponse
///
/// Properties:
/// * [conversationId]
/// * [message]
@BuiltValue()
abstract class StylistMessageResponse implements Built<StylistMessageResponse, StylistMessageResponseBuilder> {
  @BuiltValueField(wireName: r'conversationId')
  String get conversationId;

  @BuiltValueField(wireName: r'message')
  StylistUserMessage get message;

  StylistMessageResponse._();

  factory StylistMessageResponse([void updates(StylistMessageResponseBuilder b)]) = _$StylistMessageResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistMessageResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistMessageResponse> get serializer => _$StylistMessageResponseSerializer();
}

class _$StylistMessageResponseSerializer implements PrimitiveSerializer<StylistMessageResponse> {
  @override
  final Iterable<Type> types = const [StylistMessageResponse, _$StylistMessageResponse];

  @override
  final String wireName = r'StylistMessageResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistMessageResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'conversationId';
    yield serializers.serialize(object.conversationId, specifiedType: const FullType(String));
    yield r'message';
    yield serializers.serialize(object.message, specifiedType: const FullType(StylistUserMessage));
  }

  @override
  Object serialize(
    Serializers serializers,
    StylistMessageResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistMessageResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'conversationId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.conversationId = valueDes;
          break;
        case r'message':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(StylistUserMessage)) as StylistUserMessage;
          result.message.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistMessageResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StylistMessageResponseBuilder();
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
