//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_balance_parts.g.dart';

/// WardrobeStatsBalanceParts
///
/// Properties:
/// * [baseColors]
/// * [keyKinds]
/// * [seasons]
/// * [topsAndBottoms]
@BuiltValue()
abstract class WardrobeStatsBalanceParts implements Built<WardrobeStatsBalanceParts, WardrobeStatsBalancePartsBuilder> {
  @BuiltValueField(wireName: r'baseColors')
  int get baseColors;

  @BuiltValueField(wireName: r'keyKinds')
  int get keyKinds;

  @BuiltValueField(wireName: r'seasons')
  int get seasons;

  @BuiltValueField(wireName: r'topsAndBottoms')
  int get topsAndBottoms;

  WardrobeStatsBalanceParts._();

  factory WardrobeStatsBalanceParts([void updates(WardrobeStatsBalancePartsBuilder b)]) = _$WardrobeStatsBalanceParts;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsBalancePartsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsBalanceParts> get serializer => _$WardrobeStatsBalancePartsSerializer();
}

class _$WardrobeStatsBalancePartsSerializer implements PrimitiveSerializer<WardrobeStatsBalanceParts> {
  @override
  final Iterable<Type> types = const [WardrobeStatsBalanceParts, _$WardrobeStatsBalanceParts];

  @override
  final String wireName = r'WardrobeStatsBalanceParts';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsBalanceParts object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'baseColors';
    yield serializers.serialize(object.baseColors, specifiedType: const FullType(int));
    yield r'keyKinds';
    yield serializers.serialize(object.keyKinds, specifiedType: const FullType(int));
    yield r'seasons';
    yield serializers.serialize(object.seasons, specifiedType: const FullType(int));
    yield r'topsAndBottoms';
    yield serializers.serialize(object.topsAndBottoms, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsBalanceParts object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsBalancePartsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'baseColors':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.baseColors = valueDes;
          break;
        case r'keyKinds':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.keyKinds = valueDes;
          break;
        case r'seasons':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.seasons = valueDes;
          break;
        case r'topsAndBottoms':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.topsAndBottoms = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsBalanceParts deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsBalancePartsBuilder();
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
