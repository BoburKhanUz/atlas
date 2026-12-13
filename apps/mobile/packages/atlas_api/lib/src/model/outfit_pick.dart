//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'outfit_pick.g.dart';

/// OutfitPick
///
/// Properties:
/// * [state] - pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
/// * [tempId]
/// * [explanation]
@BuiltValue()
abstract class OutfitPick implements Built<OutfitPick, OutfitPickBuilder> {
  /// pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
  @BuiltValueField(wireName: r'state')
  OutfitPickStateEnum get state;
  // enum stateEnum {  pending,  done,  none,  };

  @BuiltValueField(wireName: r'tempId')
  String? get tempId;

  @BuiltValueField(wireName: r'explanation')
  String? get explanation;

  OutfitPick._();

  factory OutfitPick([void updates(OutfitPickBuilder b)]) = _$OutfitPick;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(OutfitPickBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<OutfitPick> get serializer => _$OutfitPickSerializer();
}

class _$OutfitPickSerializer implements PrimitiveSerializer<OutfitPick> {
  @override
  final Iterable<Type> types = const [OutfitPick, _$OutfitPick];

  @override
  final String wireName = r'OutfitPick';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    OutfitPick object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'state';
    yield serializers.serialize(object.state, specifiedType: const FullType(OutfitPickStateEnum));
    yield r'tempId';
    yield object.tempId == null
        ? null
        : serializers.serialize(object.tempId, specifiedType: const FullType.nullable(String));
    yield r'explanation';
    yield object.explanation == null
        ? null
        : serializers.serialize(object.explanation, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(Serializers serializers, OutfitPick object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required OutfitPickBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'state':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(OutfitPickStateEnum)) as OutfitPickStateEnum;
          result.state = valueDes;
          break;
        case r'tempId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.tempId = valueDes;
          break;
        case r'explanation':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.explanation = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  OutfitPick deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = OutfitPickBuilder();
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

class OutfitPickStateEnum extends EnumClass {
  /// pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
  @BuiltValueEnumConst(wireName: r'pending')
  static const OutfitPickStateEnum pending = _$outfitPickStateEnum_pending;

  /// pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
  @BuiltValueEnumConst(wireName: r'done')
  static const OutfitPickStateEnum done = _$outfitPickStateEnum_done;

  /// pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
  @BuiltValueEnumConst(wireName: r'none')
  static const OutfitPickStateEnum none = _$outfitPickStateEnum_none;

  /// pending: the stylist is choosing; done: tempId is its choice; none: no choice will come (the AI failed or was switched off)
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const OutfitPickStateEnum unknownDefaultOpenApi = _$outfitPickStateEnum_unknownDefaultOpenApi;

  static Serializer<OutfitPickStateEnum> get serializer => _$outfitPickStateEnumSerializer;

  const OutfitPickStateEnum._(String name) : super(name);

  static BuiltSet<OutfitPickStateEnum> get values => _$outfitPickStateEnumValues;
  static OutfitPickStateEnum valueOf(String name) => _$outfitPickStateEnumValueOf(name);
}
