//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/wardrobe_stats_kind.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_tip.g.dart';

/// WardrobeStatsTip
///
/// Properties:
/// * [code] - add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
/// * [kinds]
@BuiltValue()
abstract class WardrobeStatsTip implements Built<WardrobeStatsTip, WardrobeStatsTipBuilder> {
  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueField(wireName: r'code')
  WardrobeStatsTipCodeEnum get code;
  // enum codeEnum {  add_kind,  season_gap,  few_base_colors,  many_base_colors,  many_tops,  many_bottoms,  };

  @BuiltValueField(wireName: r'kinds')
  BuiltList<WardrobeStatsKind> get kinds;

  WardrobeStatsTip._();

  factory WardrobeStatsTip([void updates(WardrobeStatsTipBuilder b)]) = _$WardrobeStatsTip;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsTipBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsTip> get serializer => _$WardrobeStatsTipSerializer();
}

class _$WardrobeStatsTipSerializer implements PrimitiveSerializer<WardrobeStatsTip> {
  @override
  final Iterable<Type> types = const [WardrobeStatsTip, _$WardrobeStatsTip];

  @override
  final String wireName = r'WardrobeStatsTip';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsTip object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'code';
    yield serializers.serialize(object.code, specifiedType: const FullType(WardrobeStatsTipCodeEnum));
    yield r'kinds';
    yield serializers.serialize(object.kinds, specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsKind)]));
  }

  @override
  Object serialize(Serializers serializers, WardrobeStatsTip object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsTipBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'code':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeStatsTipCodeEnum),
          ) as WardrobeStatsTipCodeEnum;
          result.code = valueDes;
          break;
        case r'kinds':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsKind)]),
          ) as BuiltList<WardrobeStatsKind>;
          result.kinds.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsTip deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsTipBuilder();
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

class WardrobeStatsTipCodeEnum extends EnumClass {
  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'add_kind')
  static const WardrobeStatsTipCodeEnum addKind = _$wardrobeStatsTipCodeEnum_addKind;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'season_gap')
  static const WardrobeStatsTipCodeEnum seasonGap = _$wardrobeStatsTipCodeEnum_seasonGap;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'few_base_colors')
  static const WardrobeStatsTipCodeEnum fewBaseColors = _$wardrobeStatsTipCodeEnum_fewBaseColors;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'many_base_colors')
  static const WardrobeStatsTipCodeEnum manyBaseColors = _$wardrobeStatsTipCodeEnum_manyBaseColors;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'many_tops')
  static const WardrobeStatsTipCodeEnum manyTops = _$wardrobeStatsTipCodeEnum_manyTops;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'many_bottoms')
  static const WardrobeStatsTipCodeEnum manyBottoms = _$wardrobeStatsTipCodeEnum_manyBottoms;

  /// add_kind: kinds holds the one kind the wardrobe lacks; season_gap: kinds holds what the current season lacks and has no add_kind tip of its own (no season_gap when none is left); the others have no kinds
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeStatsTipCodeEnum unknownDefaultOpenApi = _$wardrobeStatsTipCodeEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeStatsTipCodeEnum> get serializer => _$wardrobeStatsTipCodeEnumSerializer;

  const WardrobeStatsTipCodeEnum._(String name) : super(name);

  static BuiltSet<WardrobeStatsTipCodeEnum> get values => _$wardrobeStatsTipCodeEnumValues;
  static WardrobeStatsTipCodeEnum valueOf(String name) => _$wardrobeStatsTipCodeEnumValueOf(name);
}
