//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/wardrobe_stats_balance_parts.dart';
import 'package:atlas_api/src/model/wardrobe_stats_tip.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_balance.g.dart';

/// WardrobeStatsBalance
///
/// Properties:
/// * [level] - excellent 80+, good 60+, fair 40+, low below
/// * [parts]
/// * [score]
/// * [tips] - At most three, the most important first
@BuiltValue()
abstract class WardrobeStatsBalance implements Built<WardrobeStatsBalance, WardrobeStatsBalanceBuilder> {
  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueField(wireName: r'level')
  WardrobeStatsBalanceLevelEnum get level;
  // enum levelEnum {  excellent,  good,  fair,  low,  };

  @BuiltValueField(wireName: r'parts')
  WardrobeStatsBalanceParts get parts;

  @BuiltValueField(wireName: r'score')
  int get score;

  /// At most three, the most important first
  @BuiltValueField(wireName: r'tips')
  BuiltList<WardrobeStatsTip> get tips;

  WardrobeStatsBalance._();

  factory WardrobeStatsBalance([void updates(WardrobeStatsBalanceBuilder b)]) = _$WardrobeStatsBalance;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsBalanceBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsBalance> get serializer => _$WardrobeStatsBalanceSerializer();
}

class _$WardrobeStatsBalanceSerializer implements PrimitiveSerializer<WardrobeStatsBalance> {
  @override
  final Iterable<Type> types = const [WardrobeStatsBalance, _$WardrobeStatsBalance];

  @override
  final String wireName = r'WardrobeStatsBalance';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsBalance object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'level';
    yield serializers.serialize(object.level, specifiedType: const FullType(WardrobeStatsBalanceLevelEnum));
    yield r'parts';
    yield serializers.serialize(object.parts, specifiedType: const FullType(WardrobeStatsBalanceParts));
    yield r'score';
    yield serializers.serialize(object.score, specifiedType: const FullType(int));
    yield r'tips';
    yield serializers.serialize(object.tips, specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsTip)]));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsBalance object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsBalanceBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'level':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeStatsBalanceLevelEnum),
          ) as WardrobeStatsBalanceLevelEnum;
          result.level = valueDes;
          break;
        case r'parts':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(WardrobeStatsBalanceParts),
          ) as WardrobeStatsBalanceParts;
          result.parts.replace(valueDes);
          break;
        case r'score':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.score = valueDes;
          break;
        case r'tips':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsTip)]),
          ) as BuiltList<WardrobeStatsTip>;
          result.tips.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsBalance deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsBalanceBuilder();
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

class WardrobeStatsBalanceLevelEnum extends EnumClass {
  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueEnumConst(wireName: r'excellent')
  static const WardrobeStatsBalanceLevelEnum excellent = _$wardrobeStatsBalanceLevelEnum_excellent;

  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueEnumConst(wireName: r'good')
  static const WardrobeStatsBalanceLevelEnum good = _$wardrobeStatsBalanceLevelEnum_good;

  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueEnumConst(wireName: r'fair')
  static const WardrobeStatsBalanceLevelEnum fair = _$wardrobeStatsBalanceLevelEnum_fair;

  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueEnumConst(wireName: r'low')
  static const WardrobeStatsBalanceLevelEnum low = _$wardrobeStatsBalanceLevelEnum_low;

  /// excellent 80+, good 60+, fair 40+, low below
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const WardrobeStatsBalanceLevelEnum unknownDefaultOpenApi =
      _$wardrobeStatsBalanceLevelEnum_unknownDefaultOpenApi;

  static Serializer<WardrobeStatsBalanceLevelEnum> get serializer => _$wardrobeStatsBalanceLevelEnumSerializer;

  const WardrobeStatsBalanceLevelEnum._(String name) : super(name);

  static BuiltSet<WardrobeStatsBalanceLevelEnum> get values => _$wardrobeStatsBalanceLevelEnumValues;
  static WardrobeStatsBalanceLevelEnum valueOf(String name) => _$wardrobeStatsBalanceLevelEnumValueOf(name);
}
