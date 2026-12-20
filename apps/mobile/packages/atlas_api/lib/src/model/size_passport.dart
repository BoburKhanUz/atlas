//
// AUTO-GENERATED FILE, DO NOT MODIFY!
//

// ignore_for_file: unused_element
import 'package:atlas_api/src/model/size_set.dart';
import 'package:built_collection/built_collection.dart';
import 'package:built_value/built_value.dart';
import 'package:built_value/serializer.dart';

part 'size_passport.g.dart';

/// The user's own measurements with the sizes they give
///
/// Properties:
/// * [body] - Picks the size system: women's or men's sizes
/// * [heightCm]
/// * [chestCm]
/// * [waistCm]
/// * [hipsCm]
/// * [insideLegCm]
/// * [footCm]
/// * [sizes]
@BuiltValue()
abstract class SizePassport implements Built<SizePassport, SizePassportBuilder> {
  /// Picks the size system: women's or men's sizes
  @BuiltValueField(wireName: r'body')
  SizePassportBodyEnum get body;
  // enum bodyEnum {  woman,  man,  };

  @BuiltValueField(wireName: r'heightCm')
  int? get heightCm;

  @BuiltValueField(wireName: r'chestCm')
  int? get chestCm;

  @BuiltValueField(wireName: r'waistCm')
  int? get waistCm;

  @BuiltValueField(wireName: r'hipsCm')
  int? get hipsCm;

  @BuiltValueField(wireName: r'insideLegCm')
  int? get insideLegCm;

  @BuiltValueField(wireName: r'footCm')
  num? get footCm;

  @BuiltValueField(wireName: r'sizes')
  SizeSet get sizes;

  SizePassport._();

  factory SizePassport([void updates(SizePassportBuilder b)]) = _$SizePassport;

  @BuiltValueHook(initializeBuilder: true)
  static void _defaults(SizePassportBuilder b) => b;

  @BuiltValueSerializer(custom: true)
  static Serializer<SizePassport> get serializer => _$SizePassportSerializer();
}

class _$SizePassportSerializer implements PrimitiveSerializer<SizePassport> {
  @override
  final Iterable<Type> types = const [SizePassport, _$SizePassport];

  @override
  final String wireName = r'SizePassport';

  Iterable<Object?> _serializeProperties(
    Serializers serializers,
    SizePassport object, {
    FullType specifiedType = FullType.unspecified,
  }) sync* {
    yield r'body';
    yield serializers.serialize(object.body, specifiedType: const FullType(SizePassportBodyEnum));
    yield r'heightCm';
    yield object.heightCm == null
        ? null
        : serializers.serialize(object.heightCm, specifiedType: const FullType.nullable(int));
    yield r'chestCm';
    yield object.chestCm == null
        ? null
        : serializers.serialize(object.chestCm, specifiedType: const FullType.nullable(int));
    yield r'waistCm';
    yield object.waistCm == null
        ? null
        : serializers.serialize(object.waistCm, specifiedType: const FullType.nullable(int));
    yield r'hipsCm';
    yield object.hipsCm == null
        ? null
        : serializers.serialize(object.hipsCm, specifiedType: const FullType.nullable(int));
    yield r'insideLegCm';
    yield object.insideLegCm == null
        ? null
        : serializers.serialize(object.insideLegCm, specifiedType: const FullType.nullable(int));
    yield r'footCm';
    yield object.footCm == null
        ? null
        : serializers.serialize(object.footCm, specifiedType: const FullType.nullable(num));
    yield r'sizes';
    yield serializers.serialize(object.sizes, specifiedType: const FullType(SizeSet));
  }

  @override
  Object serialize(Serializers serializers, SizePassport object, {FullType specifiedType = FullType.unspecified}) {
    return _serializeProperties(serializers, object, specifiedType: specifiedType).toList();
  }

  void _deserializeProperties(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
    required List<Object?> serializedList,
    required SizePassportBuilder result,
    required List<Object?> unhandled,
  }) {
    for (var i = 0; i < serializedList.length; i += 2) {
      final key = serializedList[i] as String;
      final value = serializedList[i + 1];
      switch (key) {
        case r'body':
          final valueDes = serializers.deserialize(
            value,
            specifiedType: const FullType(SizePassportBodyEnum),
          ) as SizePassportBodyEnum;
          result.body = valueDes;
          break;
        case r'heightCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.heightCm = valueDes;
          break;
        case r'chestCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.chestCm = valueDes;
          break;
        case r'waistCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.waistCm = valueDes;
          break;
        case r'hipsCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.hipsCm = valueDes;
          break;
        case r'insideLegCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(int)) as int?;
          if (valueDes == null) continue;
          result.insideLegCm = valueDes;
          break;
        case r'footCm':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType.nullable(num)) as num?;
          if (valueDes == null) continue;
          result.footCm = valueDes;
          break;
        case r'sizes':
          final valueDes = serializers.deserialize(value, specifiedType: const FullType(SizeSet)) as SizeSet;
          result.sizes.replace(valueDes);
          break;
        default:
          unhandled.add(key);
          unhandled.add(value);
          break;
      }
    }
  }

  @override
  SizePassport deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) {
    final result = SizePassportBuilder();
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

class SizePassportBodyEnum extends EnumClass {
  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'woman')
  static const SizePassportBodyEnum woman = _$sizePassportBodyEnum_woman;

  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'man')
  static const SizePassportBodyEnum man = _$sizePassportBodyEnum_man;

  /// Picks the size system: women's or men's sizes
  @BuiltValueEnumConst(wireName: r'unknown_default_open_api', fallback: true)
  static const SizePassportBodyEnum unknownDefaultOpenApi = _$sizePassportBodyEnum_unknownDefaultOpenApi;

  static Serializer<SizePassportBodyEnum> get serializer => _$sizePassportBodyEnumSerializer;

  const SizePassportBodyEnum._(String name) : super(name);

  static BuiltSet<SizePassportBodyEnum> get values => _$sizePassportBodyEnumValues;
  static SizePassportBodyEnum valueOf(String name) => _$sizePassportBodyEnumValueOf(name);
}
