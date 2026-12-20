//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_bottoms.g.dart';

/// Trousers and skirts: women's by the hips, men's by the waist
///
/// Properties:
/// * [ru]
/// * [between] - The measurement is within reach of the next size: buy the larger one
@BuiltValue()
abstract class SizeBottoms implements Built<SizeBottoms, SizeBottomsBuilder> {
  @BuiltValueField(wireName: r'ru')
  int get ru;

  /// The measurement is within reach of the next size: buy the larger one
  @BuiltValueField(wireName: r'between')
  bool get between;

  SizeBottoms._();

  factory SizeBottoms([void updates(SizeBottomsBuilder b)]) = _$SizeBottoms;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeBottomsBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeBottoms> get serializer => _$SizeBottomsSerializer();
}

class _$SizeBottomsSerializer implements PrimitiveSerializer<SizeBottoms> {
  @override
  final Iterable<Type> types = const [SizeBottoms, _$SizeBottoms];

  @override
  final String wireName = r'SizeBottoms';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeBottoms object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'ru';
    yield serializers.serialize(object.ru, specifiedType: const FullType(int));
    yield r'between';
    yield serializers.serialize(object.between, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(Serializers serializers, SizeBottoms object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeBottomsBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'ru':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(int)) as int;
          result.ru = valueDes;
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
  SizeBottoms deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeBottomsBuilder();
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
