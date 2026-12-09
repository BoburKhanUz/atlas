//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/wardrobe_stats.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_response.g.dart';

/// WardrobeStatsResponse
///
/// Properties:
/// * [stats]
@BuiltValue()
abstract class WardrobeStatsResponse implements Built<WardrobeStatsResponse, WardrobeStatsResponseBuilder> {
  @BuiltValueField(wireName: r'stats')
  WardrobeStats get stats;

  WardrobeStatsResponse._();

  factory WardrobeStatsResponse([void updates(WardrobeStatsResponseBuilder b)]) = _$WardrobeStatsResponse;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsResponseBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsResponse> get serializer => _$WardrobeStatsResponseSerializer();
}

class _$WardrobeStatsResponseSerializer implements PrimitiveSerializer<WardrobeStatsResponse> {
  @override
  final Iterable<Type> types = const [WardrobeStatsResponse, _$WardrobeStatsResponse];

  @override
  final String wireName = r'WardrobeStatsResponse';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'stats';
    yield serializers.serialize(object.stats, specifiedType: const FullType(WardrobeStats));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsResponse object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsResponseBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'stats':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType(WardrobeStats)) as WardrobeStats;
          result.stats.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  WardrobeStatsResponse deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsResponseBuilder();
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
