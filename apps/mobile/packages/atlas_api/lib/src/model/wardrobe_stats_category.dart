//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_category.g.dart';

/// WardrobeStatsCategory
///
/// Properties:
/// * [category]
/// * [items]
@BuiltValue()
abstract class WardrobeStatsCategory implements Built<WardrobeStatsCategory, WardrobeStatsCategoryBuilder> {
  @BuiltValueField(wireName: r'category')
  WardrobeStatsCategoryCategoryEnum get category;
  // enum categoryEnum {  outerwear,  shirt,  pants,  dress,  shoes,  bag,  accessory,  };

  @BuiltValueField(wireName: r'items')
  int get items;

  WardrobeStatsCategory._();

  factory WardrobeStatsCategory([void updates(WardrobeStatsCategoryBuilder b)]) = _$WardrobeStatsCategory;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsCategoryBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsCategory> get serializer => _$WardrobeStatsCategorySerializer();
}

class _$WardrobeStatsCategorySerializer implements PrimitiveSerializer<WardrobeStatsCategory> {
  @override
  final Iterable<Type> types = const [WardrobeStatsCategory, _$WardrobeStatsCategory];

  @override
  final String wireName = r'WardrobeStatsCategory';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsCategory object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'category';
    yield serializers.serialize(object.category, specifiedType: const FullType(WardrobeStatsCategoryCategoryEnum));
    yield r'items';
    yield serializers.serialize(object.items, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsCategory object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsCategoryBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'category':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeStatsCategoryCategoryEnum),
          ) as WardrobeStatsCategoryCategoryEnum;
          result.category = valueDes;
          break;
        case r'items':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.items = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsCategory deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsCategoryBuilder();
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

class WardrobeStatsCategoryCategoryEnum extends EnumClass {
  @BuiltValueEnumConst(wireName: r'outerwear')
  static const WardrobeStatsCategoryCategoryEnum outerwear = _$wardrobeStatsCategoryCategoryEnum_outerwear;
  @BuiltValueEnumConst(wireName: r'shirt')
  static const WardrobeStatsCategoryCategoryEnum shirt = _$wardrobeStatsCategoryCategoryEnum_shirt;
  @BuiltValueEnumConst(wireName: r'pants')
  static const WardrobeStatsCategoryCategoryEnum pants = _$wardrobeStatsCategoryCategoryEnum_pants;
  @BuiltValueEnumConst(wireName: r'dress')
  static const WardrobeStatsCategoryCategoryEnum dress = _$wardrobeStatsCategoryCategoryEnum_dress;
  @BuiltValueEnumConst(wireName: r'shoes')
  static const WardrobeStatsCategoryCategoryEnum shoes = _$wardrobeStatsCategoryCategoryEnum_shoes;
  @BuiltValueEnumConst(wireName: r'bag')
  static const WardrobeStatsCategoryCategoryEnum bag = _$wardrobeStatsCategoryCategoryEnum_bag;
  @BuiltValueEnumConst(wireName: r'accessory')
  static const WardrobeStatsCategoryCategoryEnum accessory = _$wardrobeStatsCategoryCategoryEnum_accessory;
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeStatsCategoryCategoryEnum unknownDefaultOpenApi =
      _$wardrobeStatsCategoryCategoryEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeStatsCategoryCategoryEnum> get serializer => _$wardrobeStatsCategoryCategoryEnumSerializer;

  const WardrobeStatsCategoryCategoryEnum._(String name) : super(name);

  static BuiltSet<WardrobeStatsCategoryCategoryEnum> get values => _$wardrobeStatsCategoryCategoryEnumValues;
  static WardrobeStatsCategoryCategoryEnum valueOf(String name) => _$wardrobeStatsCategoryCategoryEnumValueOf(name);
}
