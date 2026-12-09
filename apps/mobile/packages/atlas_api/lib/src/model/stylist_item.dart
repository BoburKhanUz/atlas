//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/image_object.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'stylist_item.g.dart';

/// A wardrobe item a stylist answer names (G2), as an outfit item shows it
///
/// Properties:
/// * [category]
/// * [colors]
/// * [id]
/// * [image]
/// * [subcategory]
@BuiltValue()
abstract class StylistItem implements Built<StylistItem, StylistItemBuilder> {
  @BuiltValueField(wireName: r'category')
  String get category;

  @BuiltValueField(wireName: r'colors')
  BuiltList<String> get colors;

  @BuiltValueField(wireName: r'id')
  String get id;

  @BuiltValueField(wireName: r'image')
  ImageObject? get image;

  @BuiltValueField(wireName: r'subcategory')
  String? get subcategory;

  StylistItem._();

  factory StylistItem([void updates(StylistItemBuilder b)]) = _$StylistItem;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(StylistItemBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<StylistItem> get serializer => _$StylistItemSerializer();
}

class _$StylistItemSerializer implements PrimitiveSerializer<StylistItem> {
  @override
  final Iterable<Type> types = const [StylistItem, _$StylistItem];

  @override
  final String wireName = r'StylistItem';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    StylistItem object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'category';
    yield serializers.serialize(object.category, specifiedType: const FullType(String));
    yield r'colors';
    yield serializers.serialize(object.colors, specifiedType: const FullType(BuiltList, [FullType(String)]));
    yield r'id';
    yield serializers.serialize(object.id, specifiedType: const FullType(String));
    yield r'image';
    yield object.image == null
        ? null
        : serializers.serialize(object.image, specifiedType: const FullType.nullable(ImageObject));
    yield r'subcategory';
    yield object.subcategory == null
        ? null
        : serializers.serialize(object.subcategory, specifiedType: const FullType.nullable(String));
  }

  @override
  Object serialize(Serializers serializers, StylistItem object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required StylistItemBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'category':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.category = valueDes;
          break;
        case r'colors':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(String)]),
          ) as BuiltList<String>;
          result.colors.replace(valueDes);
          break;
        case r'id':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.id = valueDes;
          break;
        case r'image':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(ImageObject)) as ImageObject?;
          if (valueDes == null) continue;
          result.image.replace(valueDes);
          break;
        case r'subcategory':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(String)) as String?;
          if (valueDes == null) continue;
          result.subcategory = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  StylistItem deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = StylistItemBuilder();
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
