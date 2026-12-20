//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_shoes.dart';
import 'package:atlas_api/src/model/size_bottoms.dart';
import 'package:atlas_api/src/model/size_tops.dart';
import 'package:atlas_api/src/model/size_jeans.dart';
import 'package:atlas_api/src/model/size_kids.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_set.g.dart';

/// Sizes worked out from the measurements (docs/plan/BA1.md, Size rules); each is null when its measurement is missing or the body does not use it. Approximate: shops differ by up to one size.
///
/// Properties:
/// * [tops]
/// * [bottoms]
/// * [jeans]
/// * [shoes]
/// * [kids]
@BuiltValue()
abstract class SizeSet implements Built<SizeSet, SizeSetBuilder> {
  @BuiltValueField(wireName: r'tops')
  SizeTops? get tops;

  @BuiltValueField(wireName: r'bottoms')
  SizeBottoms? get bottoms;

  @BuiltValueField(wireName: r'jeans')
  SizeJeans? get jeans;

  @BuiltValueField(wireName: r'shoes')
  SizeShoes? get shoes;

  @BuiltValueField(wireName: r'kids')
  SizeKids? get kids;

  SizeSet._();

  factory SizeSet([void updates(SizeSetBuilder b)]) = _$SizeSet;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizeSetBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizeSet> get serializer => _$SizeSetSerializer();
}

class _$SizeSetSerializer implements PrimitiveSerializer<SizeSet> {
  @override
  final Iterable<Type> types = const [SizeSet, _$SizeSet];

  @override
  final String wireName = r'SizeSet';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizeSet object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'tops';
    yield object.tops == null
        ? null
        : serializers.serialize(object.tops, specifiedType: const FullType.nullable(SizeTops));
    yield r'bottoms';
    yield object.bottoms == null
        ? null
        : serializers.serialize(object.bottoms, specifiedType: const FullType.nullable(SizeBottoms));
    yield r'jeans';
    yield object.jeans == null
        ? null
        : serializers.serialize(object.jeans, specifiedType: const FullType.nullable(SizeJeans));
    yield r'shoes';
    yield object.shoes == null
        ? null
        : serializers.serialize(object.shoes, specifiedType: const FullType.nullable(SizeShoes));
    yield r'kids';
    yield object.kids == null
        ? null
        : serializers.serialize(object.kids, specifiedType: const FullType.nullable(SizeKids));
  }

  @override
  Object serialize(Serializers serializers, SizeSet object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizeSetBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'tops':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizeTops)) as SizeTops?;
          if (valueDes == null) continue;
          result.tops.replace(valueDes);
          break;
        case r'bottoms':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizeBottoms)) as SizeBottoms?;
          if (valueDes == null) continue;
          result.bottoms.replace(valueDes);
          break;
        case r'jeans':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizeJeans)) as SizeJeans?;
          if (valueDes == null) continue;
          result.jeans.replace(valueDes);
          break;
        case r'shoes':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizeShoes)) as SizeShoes?;
          if (valueDes == null) continue;
          result.shoes.replace(valueDes);
          break;
        case r'kids':
          final valueDes =
              serializers.deserialize(value, specifiedType: const FullType.nullable(SizeKids)) as SizeKids?;
          if (valueDes == null) continue;
          result.kids.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizeSet deserialize(Serializers serializers, Object serialized, {FullType specifiedType = FullType.unspecified}) {
    final result = SizeSetBuilder();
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
