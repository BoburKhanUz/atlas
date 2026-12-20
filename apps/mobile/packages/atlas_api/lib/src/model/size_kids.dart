//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_kids.g.dart';

/// Children's clothes, by the height
///
/// Properties:
/// * [height] - Children's clothing size: the height it fits, cm
/// * [between] - The measurement is within reach of the next size: buy the larger one
@BuiltValue()
abstract class SizeKids implements Built<SizeKids, SizeKidsBuilder> {
  /// Children's clothing size: the height it fits, cm
  @BuiltValueField(wireName: r'height')
  int get height;

  /// The measurement is within reach of the next size: buy the larger one
  @BuiltValueField(wireName: r'between')
  bool get between;

  SizeKids._();

  factory SizeKids([void updates(SizeKidsBuilder b)]) = _$SizeKids;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeKidsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeKids> get serializer => _$SizeKidsSerializer();
}

class _$SizeKidsSerializer implements PrimitiveSerializer<SizeKids> {
  @override
  final Iterable<Type> types = const [SizeKids, _$SizeKids];

  @override
  final String wireName = r'SizeKids';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeKids object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'height';
    yield serializers.serialize(object.height, specifiedType: const FullType(int));
    yield r'between';
    yield serializers.serialize(object.between, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(Serializers serializers, SizeKids object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeKidsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'height':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.height = valueDes;
          break;
        case r'between':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(bool)) as bool;
          result.between = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizeKids deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeKidsBuilder();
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
