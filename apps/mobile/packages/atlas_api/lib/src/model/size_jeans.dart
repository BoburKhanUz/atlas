//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_jeans.g.dart';

/// Jeans, in inches
///
/// Properties:
/// * [w] - Waist, inches
/// * [l]
@BuiltValue()
abstract class SizeJeans implements Built<SizeJeans, SizeJeansBuilder> {
  /// Waist, inches
  @BuiltValueField(wireName: r'w')
  int get w;

  @BuiltValueField(wireName: r'l')
  int? get l;

  SizeJeans._();

  factory SizeJeans([void updates(SizeJeansBuilder b)]) = _$SizeJeans;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeJeansBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeJeans> get serializer => _$SizeJeansSerializer();
}

class _$SizeJeansSerializer implements PrimitiveSerializer<SizeJeans> {
  @override
  final Iterable<Type> types = const [SizeJeans, _$SizeJeans];

  @override
  final String wireName = r'SizeJeans';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeJeans object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'w';
    yield serializers.serialize(object.w, specifiedType: const FullType(int));
    yield r'l';
    yield object.l == null ? null : serializers.serialize(object.l, specifiedType: const FullType.nullable(int));
  }

  @override
  Object serialize(Serializers serializers, SizeJeans object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeJeansBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'w':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.w = valueDes;
          break;
        case r'l':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.l = valueDes;
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizeJeans deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeJeansBuilder();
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
