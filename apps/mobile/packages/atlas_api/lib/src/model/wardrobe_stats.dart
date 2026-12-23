//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/wardrobe_stats_balance.dart';
import 'package:built_collection/built_collection.dart';
import 'package:atlas_api/src/model/wardrobe_stats_category.dart';
import 'package:atlas_api/src/model/wardrobe_stats_color.dart';
import 'package:atlas_api/src/model/wardrobe_stats_season.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats.g.dart';

/// WardrobeStats
///
/// Properties:
/// * [balance]
/// * [balanceMinItems] - The fewest items that get a balance score
/// * [categories] - Every catalogue category, in catalogue order
/// * [colors] - The main colours present (each item's first colour), the most frequent first; an item without a catalogue colour is in none
/// * [itemCount]
/// * [savedOutfitCount]
/// * [season]
/// * [balanceLocked] - The balance and its tips are Premium-only for the caller (B11); balance is then null. Always sent by this server; optional so that a client generated before B11 still reads the answer (missing reads as false).
@BuiltValue()
abstract class WardrobeStats implements Built<WardrobeStats, WardrobeStatsBuilder> {
  @BuiltValueField(wireName: r'balance')
  WardrobeStatsBalance? get balance;

  /// The fewest items that get a balance score
  @BuiltValueField(wireName: r'balanceMinItems')
  int get balanceMinItems;

  /// Every catalogue category, in catalogue order
  @BuiltValueField(wireName: r'categories')
  BuiltList<WardrobeStatsCategory> get categories;

  /// The main colours present (each item's first colour), the most frequent first; an item without a catalogue colour is in none
  @BuiltValueField(wireName: r'colors')
  BuiltList<WardrobeStatsColor> get colors;

  @BuiltValueField(wireName: r'itemCount')
  int get itemCount;

  @BuiltValueField(wireName: r'savedOutfitCount')
  int get savedOutfitCount;

  @BuiltValueField(wireName: r'season')
  WardrobeStatsSeason get season;

  /// The balance and its tips are Premium-only for the caller (B11); balance is then null. Always sent by this server; optional so that a client generated before B11 still reads the answer (missing reads as false).
  @BuiltValueField(wireName: r'balanceLocked')
  bool? get balanceLocked;

  WardrobeStats._();

  factory WardrobeStats([void updates(WardrobeStatsBuilder b)]) = _$WardrobeStats;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStats> get serializer => _$WardrobeStatsSerializer();
}

class _$WardrobeStatsSerializer implements PrimitiveSerializer<WardrobeStats> {
  @override
  final Iterable<Type> types = const [WardrobeStats, _$WardrobeStats];

  @override
  final String wireName = r'WardrobeStats';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStats object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'balance';
    yield object.balance == null
        ? null
        : serializers.serialize(object.balance, specifiedType: const FullType.nullable(WardrobeStatsBalance));
    yield r'balanceMinItems';
    yield serializers.serialize(object.balanceMinItems, specifiedType: const FullType(int));
    yield r'categories';
    yield serializers.serialize(
      object.categories,
      specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsCategory)]),
    );
    yield r'colors';
    yield serializers.serialize(
      object.colors,
      specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsColor)]),
    );
    yield r'itemCount';
    yield serializers.serialize(object.itemCount, specifiedType: const FullType(int));
    yield r'savedOutfitCount';
    yield serializers.serialize(object.savedOutfitCount, specifiedType: const FullType(int));
    yield r'season';
    yield serializers.serialize(object.season, specifiedType: const FullType(WardrobeStatsSeason));
    if (object.balanceLocked != null) {
      yield r'balanceLocked';
      yield serializers.serialize(object.balanceLocked, specifiedType: const FullType(bool));
    }
  }

  @override
  Object serialize(Serializers serializers, WardrobeStats object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'balance':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType.nullable(WardrobeStatsBalance),
          ) as WardrobeStatsBalance?;
          if (valueDes == null) continue;
          result.balance.replace(valueDes);
          break;
        case r'balanceMinItems':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.balanceMinItems = valueDes;
          break;
        case r'categories':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsCategory)]),
          ) as BuiltList<WardrobeStatsCategory>;
          result.categories.replace(valueDes);
          break;
        case r'colors':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(BuiltList, [FullType(WardrobeStatsColor)]),
          ) as BuiltList<WardrobeStatsColor>;
          result.colors.replace(valueDes);
          break;
        case r'itemCount':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.itemCount = valueDes;
          break;
        case r'savedOutfitCount':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.savedOutfitCount = valueDes;
          break;
        case r'season':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(WardrobeStatsSeason)) as WardrobeStatsSeason;
          result.season.replace(valueDes);
          break;
        case r'balanceLocked':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.balanceLocked = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStats deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsBuilder();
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
