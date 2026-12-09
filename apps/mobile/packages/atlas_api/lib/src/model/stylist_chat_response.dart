//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/stylist_outfit.dart';
import 'package:atlas_api/src/model/stylist_chat_response_context_summary.dart';
import 'package:built_value/json_object.dart';
import 'package:atlas_api/src/model/stylist_item.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_chat_response.g.dart';

/// StylistChatResponse
///
/// Properties:
/// * [assistantMessage] - The stylist answer; wardrobe items are named in plain words (no internal references or ids)
/// * [contextSummary]
/// * [conversationId]
/// * [items] - The wardrobe items the answer names, in the order it first names them; items deleted since are left out (empty for the user's messages)
/// * [messageId] - The answer's id (POST /api/v1/stylist/messages/{id}/outfit)
/// * [outfit]
@BuiltValue()
abstract class StylistChatResponse implements Built<StylistChatResponse, StylistChatResponseBuilder> {
  /// The stylist answer; wardrobe items are named in plain words (no internal references or ids)
  @BuiltValueField(wireName: r'assistantMessage')
  String get assistantMessage;

  @BuiltValueField(wireName: r'contextSummary')
  StylistChatResponseContextSummary get contextSummary;

  @BuiltValueField(wireName: r'conversationId')
  String get conversationId;

  /// The wardrobe items the answer names, in the order it first names them; items deleted since are left out (empty for the user's messages)
  @BuiltValueField(wireName: r'items')
  BuiltList<StylistItem> get items;

  /// The answer's id (POST /api/v1/stylist/messages/{id}/outfit)
  @BuiltValueField(wireName: r'messageId')
  String get messageId;

  @BuiltValueField(wireName: r'outfit')
  StylistOutfit get outfit;

  StylistChatResponse._();

  factory StylistChatResponse([void updates(StylistChatResponseBuilder b)]) = _$StylistChatResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistChatResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistChatResponse> get serializer => _$StylistChatResponseSerializer();
}

class _$StylistChatResponseSerializer implements PrimitiveSerializer<StylistChatResponse> {
  @override
  final Iterable<Type> types = const [StylistChatResponse, _$StylistChatResponse];

  @override
  final String wireName = r'StylistChatResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistChatResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'assistantMessage';
    yield serializers.serialize(object.assistantMessage, specifiedType: const FullType(String));
    yield r'contextSummary';
    yield serializers.serialize(
      object.contextSummary,
      specifiedType: const FullType(StylistChatResponseContextSummary),
    );
    yield r'conversationId';
    yield serializers.serialize(object.conversationId, specifiedType: const FullType(String));
    yield r'items';
    yield serializers.serialize(object.items, specifiedType: const FullType(BuiltList, [FullType(StylistItem)]));
    yield r'messageId';
    yield serializers.serialize(object.messageId, specifiedType: const FullType(String));
    yield r'outfit';
    yield serializers.serialize(object.outfit, specifiedType: const FullType(StylistOutfit));
  }

  @override
  Object serialize(
    Serializers serializers,
    StylistChatResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistChatResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'assistantMessage':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.assistantMessage = valueDes;
          break;
        case r'contextSummary':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(StylistChatResponseContextSummary),
          ) as StylistChatResponseContextSummary;
          result.contextSummary.replace(valueDes);
          break;
        case r'conversationId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.conversationId = valueDes;
          break;
        case r'items':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(StylistItem)]),
          ) as BuiltList<StylistItem>;
          result.items.replace(valueDes);
          break;
        case r'messageId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.messageId = valueDes;
          break;
        case r'outfit':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(StylistOutfit)) as StylistOutfit;
          result.outfit.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistChatResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StylistChatResponseBuilder();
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
