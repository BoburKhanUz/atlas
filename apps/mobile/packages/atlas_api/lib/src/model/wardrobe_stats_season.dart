//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/wardrobe_stats_kind.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_season.g.dart';

/// WardrobeStatsSeason
///
/// Properties:
/// * [current] - The season of today's Tashkent date
/// * [fittingItems]
/// * [missing] - The key kinds the items fitting the current season lack
@BuiltValue()
abstract class WardrobeStatsSeason implements Built<WardrobeStatsSeason, WardrobeStatsSeasonBuilder> {
  /// The season of today's Tashkent date
  @BuiltValueField(wireName: r'current')
  WardrobeStatsSeasonCurrentEnum get current;
  // enum currentEnum {  spring,  summer,  autumn,  winter,  };

  @BuiltValueField(wireName: r'fittingItems')
  int get fittingItems;

  /// The key kinds the items fitting the current season lack
  @BuiltValueField(wireName: r'missing')
  BuiltList<WardrobeStatsKind> get missing;

  WardrobeStatsSeason._();

  factory WardrobeStatsSeason([void updates(WardrobeStatsSeasonBuilder b)]) = _$WardrobeStatsSeason;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsSeasonBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsSeason> get serializer => _$WardrobeStatsSeasonSerializer();
}

class _$WardrobeStatsSeasonSerializer implements PrimitiveSerializer<WardrobeStatsSeason> {
  @override
  final Iterable<Type> types = const [WardrobeStatsSeason, _$WardrobeStatsSeason];

  @override
  final String wireName = r'WardrobeStatsSeason';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsSeason object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'current';
    yield serializers.serialize(object.current, specifiedType: const FullType(WardrobeStatsSeasonCurrentEnum));
    yield r'fittingItems';
    yield serializers.serialize(object.fittingItems, specifiedType: const FullType(int));
    yield r'missing';
    yield serializers.serialize(
      object.missing,
      specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsKind)]),
    );
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsSeason object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsSeasonBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'current':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeStatsSeasonCurrentEnum),
          ) as WardrobeStatsSeasonCurrentEnum;
          result.current = valueDes;
          break;
        case r'fittingItems':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.fittingItems = valueDes;
          break;
        case r'missing':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsKind)]),
          ) as BuiltList<WardrobeStatsKind>;
          result.missing.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsSeason deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsSeasonBuilder();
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

class WardrobeStatsSeasonCurrentEnum extends EnumClass {
  /// The season of today's Tashkent date
  @BuiltValueEnumConst(wireName: r'spring')
  static const WardrobeStatsSeasonCurrentEnum spring = _$wardrobeStatsSeasonCurrentEnum_spring;

  /// The season of today's Tashkent date
  @BuiltValueEnumConst(wireName: r'summer')
  static const WardrobeStatsSeasonCurrentEnum summer = _$wardrobeStatsSeasonCurrentEnum_summer;

  /// The season of today's Tashkent date
  @BuiltValueEnumConst(wireName: r'autumn')
  static const WardrobeStatsSeasonCurrentEnum autumn = _$wardrobeStatsSeasonCurrentEnum_autumn;

  /// The season of today's Tashkent date
  @BuiltValueEnumConst(wireName: r'winter')
  static const WardrobeStatsSeasonCurrentEnum winter = _$wardrobeStatsSeasonCurrentEnum_winter;

  /// The season of today's Tashkent date
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeStatsSeasonCurrentEnum unknownDefaultOpenApi =
      _$wardrobeStatsSeasonCurrentEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeStatsSeasonCurrentEnum> get serializer => _$wardrobeStatsSeasonCurrentEnumSerializer;

  const WardrobeStatsSeasonCurrentEnum._(String name) : super(name);

  static BuiltSet<WardrobeStatsSeasonCurrentEnum> get values => _$wardrobeStatsSeasonCurrentEnumValues;
  static WardrobeStatsSeasonCurrentEnum valueOf(String name) => _$wardrobeStatsSeasonCurrentEnumValueOf(name);
}
