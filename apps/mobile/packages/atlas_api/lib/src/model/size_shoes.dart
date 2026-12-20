//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_shoes.g.dart';

/// Shoes, by the foot length
///
/// Properties:
/// * [eu] - EU size in half sizes
/// * [footCm]
/// * [between] - The measurement is within reach of the next size: buy the larger one
@BuiltValue()
abstract class SizeShoes implements Built<SizeShoes, SizeShoesBuilder> {
  /// EU size in half sizes
  @BuiltValueField(wireName: r'eu')
  num get eu;

  @BuiltValueField(wireName: r'footCm')
  num get footCm;

  /// The measurement is within reach of the next size: buy the larger one
  @BuiltValueField(wireName: r'between')
  bool get between;

  SizeShoes._();

  factory SizeShoes([void updates(SizeShoesBuilder b)]) = _$SizeShoes;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeShoesBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeShoes> get serializer => _$SizeShoesSerializer();
}

class _$SizeShoesSerializer implements PrimitiveSerializer<SizeShoes> {
  @override
  final Iterable<Type> types = const [SizeShoes, _$SizeShoes];

  @override
  final String wireName = r'SizeShoes';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeShoes object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'eu';
    yield serializers.serialize(object.eu, specifiedType: const FullType(num));
    yield r'footCm';
    yield serializers.serialize(object.footCm, specifiedType: const FullType(num));
    yield r'between';
    yield serializers.serialize(object.between, specifiedType: const FullType(bool));
  }

  @override
  Object serialize(Serializers serializers, SizeShoes object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeShoesBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'eu':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(num)) as num;
          result.eu = valueDes;
          break;
        case r'footCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(num)) as num;
          result.footCm = valueDes;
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
  SizeShoes deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeShoesBuilder();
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
