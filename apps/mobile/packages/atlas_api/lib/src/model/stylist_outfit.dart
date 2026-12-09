//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_outfit.g.dart';

/// Whether a stylist answer's items can be saved as an outfit (G2)
///
/// Properties:
/// * [canSave] - The items make one outfit (the saved-outfit rules) and no saved outfit was made of this answer
/// * [savedOutfitId]
@BuiltValue()
abstract class StylistOutfit implements Built<StylistOutfit, StylistOutfitBuilder> {
  /// The items make one outfit (the saved-outfit rules) and no saved outfit was made of this answer
  @BuiltValueField(wireName: r'canSave')
  bool get canSave;

  @BuiltValueField(wireName: r'savedOutfitId')
  String? get savedOutfitId;

  StylistOutfit._();

  factory StylistOutfit([void updates(StylistOutfitBuilder b)]) = _$StylistOutfit;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistOutfitBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistOutfit> get serializer => _$StylistOutfitSerializer();
}

class _$StylistOutfitSerializer implements PrimitiveSerializer<StylistOutfit> {
  @override
  final Iterable<Type> types = const [StylistOutfit, _$StylistOutfit];

  @override
  final String wireName = r'StylistOutfit';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistOutfit object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'canSave';
    yield serializers.serialize(object.canSave, specifiedType: const FullType(bool));
    yield r'savedOutfitId';
    yield object.savedOutfitId == null
        ? null
        : serializers.serialize(object.savedOutfitId, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(Serializers serializers, StylistOutfit object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistOutfitBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'canSave':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.canSave = valueDes;
          break;
        case r'savedOutfitId':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.savedOutfitId = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistOutfit deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = StylistOutfitBuilder();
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
