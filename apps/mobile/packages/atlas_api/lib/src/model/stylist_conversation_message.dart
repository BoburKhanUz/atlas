//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/stylist_outfit.dart';
import 'package:atlas_api/src/model/stylist_item.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_conversation_message.g.dart';

/// StylistConversationMessage
///
/// Properties:
/// * [content]
/// * [createdAt] - ISO 8601, UTC
/// * [id]
/// * [items] - The wardrobe items the answer names, in the order it first names them; items deleted since are left out (empty for the user's messages)
/// * [outfit]
/// * [role]
/// * [replyState]
/// * [reported] - The caller reported this stylist answer (POST /api/v1/ai-reports), or an outfit saved from it; always false on the user's own messages.
@BuiltValue()
abstract class StylistConversationMessage
    implements Built<StylistConversationMessage, StylistConversationMessageBuilder> {
  @BuiltValueField(wireName: r'content')
  String get content;

  /// ISO 8601, UTC
  @BuiltValueField(wireName: r'createdAt')
  DateTime get createdAt;

  @BuiltValueField(wireName: r'id')
  String get id;

  /// The wardrobe items the answer names, in the order it first names them; items deleted since are left out (empty for the user's messages)
  @BuiltValueField(wireName: r'items')
  BuiltList<StylistItem> get items;

  @BuiltValueField(wireName: r'outfit')
  StylistOutfit get outfit;

  @BuiltValueField(wireName: r'role')
  String get role;

  @BuiltValueField(wireName: r'replyState')
  StylistConversationMessageReplyStateEnum? get replyState;
  // enum replyStateEnum {  answering,  answered,  failed,  };

  /// The caller reported this stylist answer (POST /api/v1/ai-reports), or an outfit saved from it; always false on the user's own messages.
  @BuiltValueField(wireName: r'reported')
  bool get reported;

  StylistConversationMessage._();

  factory StylistConversationMessage([void updates(StylistConversationMessageBuilder b)]) =
      _$StylistConversationMessage;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistConversationMessageBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistConversationMessage> get serializer => _$StylistConversationMessageSerializer();
}

class _$StylistConversationMessageSerializer implements PrimitiveSerializer<StylistConversationMessage> {
  @override
  final Iterable<Type> types = const [StylistConversationMessage, _$StylistConversationMessage];

  @override
  final String wireName = r'StylistConversationMessage';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistConversationMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'content';
    yield serializers.serialize(object.content, specifiedType: const FullType(String));
    yield r'createdAt';
    yield serializers.serialize(object.createdAt, specifiedType: const FullType(DateTime));
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'items';
    yield serializers.serialize(object.items, specifiedType: const FullType(BuiltList, [FullType(StylistItem)]));
    yield r'outfit';
    yield serializers.serialize(object.outfit, specifiedType: const FullType(StylistOutfit));
    yield r'role';
    yield serializers.serialize(object.role, specifiedType: const FullType(String));
    yield r'replyState';
    yield object.replyState == null
        ? null
        : serializers.serialize(
            object.replyState,
            specifiedType: const FullType.nullable(StylistConversationMessageReplyStateEnum),
          );
    yield r'reported';
    yield serializers.serialize(object.reported, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(
    Serializers serializers,
    StylistConversationMessage object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistConversationMessageBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'content':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.content = valueDes;
          break;
        case r'createdAt':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(DateTime)) as DateTime;
          result.createdAt = valueDes;
          break;
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'items':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(StylistItem)]),
          ) as BuiltList<StylistItem>;
          result.items.replace(valueDes);
          break;
        case r'outfit':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(StylistOutfit)) as StylistOutfit;
          result.outfit.replace(valueDes);
          break;
        case r'role':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.role = valueDes;
          break;
        case r'replyState':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(StylistConversationMessageReplyStateEnum),
          ) as StylistConversationMessageReplyStateEnum?;
          if (valueDes == null) continue;
          result.replyState = valueDes;
          break;
        case r'reported':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.reported = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistConversationMessage deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StylistConversationMessageBuilder();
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

class StylistConversationMessageReplyStateEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'answering')
  static const StylistConversationMessageReplyStateEnum answering =
      _$stylistConversationMessageReplyStateEnum_answering;
  @BuiltValueEnumConst(wireName: r'answered')
  static const StylistConversationMessageReplyStateEnum answered = _$stylistConversationMessageReplyStateEnum_answered;
  @BuiltValueEnumConst(wireName: r'failed')
  static const StylistConversationMessageReplyStateEnum failed = _$stylistConversationMessageReplyStateEnum_failed;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const StylistConversationMessageReplyStateEnum unknownDefaultOpenApi =
      _$stylistConversationMessageReplyStateEnum_unknownDefaultOpenApi;

  static Serializer<StylistConversationMessageReplyStateEnum> get serializer =>
      _$stylistConversationMessageReplyStateEnumSerializer;

  const StylistConversationMessageReplyStateEnum._(String name) : super(name);

  static BuiltSet<StylistConversationMessageReplyStateEnum> get values =>
      _$stylistConversationMessageReplyStateEnumValues;
  static StylistConversationMessageReplyStateEnum valueOf(String name) =>
      _$stylistConversationMessageReplyStateEnumValueOf(name);
}
