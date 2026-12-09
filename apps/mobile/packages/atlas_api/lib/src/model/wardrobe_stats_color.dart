//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'wardrobe_stats_color.g.dart';

/// WardrobeStatsColor
///
/// Properties:
/// * [color] - A catalogue colour id
/// * [items]
@BuiltValue()
abstract class WardrobeStatsColor implements Built<WardrobeStatsColor, WardrobeStatsColorBuilder> {
  /// A catalogue colour id
  @BuiltValueField(wireName: r'color')
  String get color;

  @BuiltValueField(wireName: r'items')
  int get items;

  WardrobeStatsColor._();

  factory WardrobeStatsColor([void updates(WardrobeStatsColorBuilder b)]) = _$WardrobeStatsColor;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(WardrobeStatsColorBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<WardrobeStatsColor> get serializer => _$WardrobeStatsColorSerializer();
}

class _$WardrobeStatsColorSerializer implements PrimitiveSerializer<WardrobeStatsColor> {
  @override
  final Iterable<Type> types = const [WardrobeStatsColor, _$WardrobeStatsColor];

  @override
  final String wireName = r'WardrobeStatsColor';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    WardrobeStatsColor object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'color';
    yield serializers.serialize(object.color, specifiedType: const FullType(String));
    yield r'items';
    yield serializers.serialize(object.items, specifiedType: const FullType(int));
  }

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsColor object, {
    FullType specifiedType = FullType.unspecified,
  }) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required WardrobeStatsColorBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'color':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(String)) as String;
          result.color = valueDes;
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
  WardrobeStatsColor deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = WardrobeStatsColorBuilder();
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
